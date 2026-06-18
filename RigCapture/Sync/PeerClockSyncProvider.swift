import Combine
import Foundation
@preconcurrency import PeerClock

enum PeerClockSnapshotMapper {
    static func snapshot(
        localPeerID: String,
        coordinatorPeerID: String?,
        isCoordinator: Bool,
        offsetMs: Double?,
        rttMs: Double?,
        confidence: Double?,
        status: SyncClockStatus? = nil,
        nowNs: UInt64,
        peerCount: Int = 0
    ) -> SyncClockSnapshot {
        let mappedStatus = status ?? (coordinatorPeerID == nil ? .discovering : .synced)
        return SyncClockSnapshot(
            source: "peerclock",
            status: mappedStatus,
            localPeerID: localPeerID,
            coordinatorPeerID: coordinatorPeerID,
            isCoordinator: isCoordinator,
            offsetMs: offsetMs,
            rttMs: rttMs,
            confidence: confidence,
            capturedAtPeerClockNs: nowNs,
            peerCount: peerCount
        )
    }
}

final class PeerClockSyncProvider: ObservableObject, SyncClockProvider {
    @Published private(set) var latestSnapshot: SyncClockSnapshot
    @Published private(set) var latestPeers: [PeerClockPeerSummary] = []

    private let clock: PeerClock
    private let refreshInterval: Duration
    private let stateLock = NSLock()
    private var syncTask: Task<Void, Never>?
    private var peersTask: Task<Void, Never>?
    private var commandsTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    private var startErrorSnapshot: SyncClockSnapshot?
    private var isStarted = false
    private var latestPeerCount = 0
    private let recordingCommandStream: AsyncStream<(String, SynchronizedRecordingCommandPayload)>
    private let recordingCommandContinuation: AsyncStream<(String, SynchronizedRecordingCommandPayload)>.Continuation
    private let rigPresenceStream: AsyncStream<(String, RigPresencePayload)>
    private let rigPresenceContinuation: AsyncStream<(String, RigPresencePayload)>.Continuation

    init(
        topology: Topology = .mesh,
        refreshInterval: Duration = .milliseconds(250)
    ) {
        clock = PeerClock(topology: topology)
        self.refreshInterval = refreshInterval
        let stream = AsyncStream<(String, SynchronizedRecordingCommandPayload)>.makeStream()
        recordingCommandStream = stream.stream
        recordingCommandContinuation = stream.continuation
        let presenceStream = AsyncStream<(String, RigPresencePayload)>.makeStream()
        rigPresenceStream = presenceStream.stream
        rigPresenceContinuation = presenceStream.continuation
        latestSnapshot = SyncClockSnapshot(
            source: "peerclock",
            status: .discovering,
            localPeerID: nil,
            coordinatorPeerID: nil,
            isCoordinator: false,
            offsetMs: nil,
            rttMs: nil,
            confidence: nil,
            capturedAtPeerClockNs: 0,
            peerCount: 0
        )
    }

    var nowNs: UInt64 {
        clock.now
    }

    var recordingCommands: AsyncStream<(String, SynchronizedRecordingCommandPayload)> {
        recordingCommandStream
    }

    var rigPresenceUpdates: AsyncStream<(String, RigPresencePayload)> {
        rigPresenceStream
    }

    func snapshot() -> SyncClockSnapshot {
        stateLock.lock()
        let errorSnapshot = startErrorSnapshot
        stateLock.unlock()

        if let errorSnapshot {
            return errorSnapshot
        }

        return makeSnapshot()
    }

    func start() async {
        guard markStartedIfNeeded() else {
            publish(snapshot())
            return
        }

        do {
            try await clock.start()
        } catch {
            let errorSnapshot = PeerClockSnapshotMapper.snapshot(
                localPeerID: "\(clock.localPeerID)",
                coordinatorPeerID: nil,
                isCoordinator: false,
                offsetMs: nil,
                rttMs: nil,
                confidence: nil,
                status: .error,
                nowNs: clock.now,
                peerCount: 0
            )
            storeStartError(errorSnapshot)
            publish(errorSnapshot)
            return
        }

        publish(snapshot())
        startSyncObserver()
        startPeersObserver()
        startCommandsObserver()
        startRefreshLoop()
    }

    func stop() async {
        syncTask?.cancel()
        peersTask?.cancel()
        commandsTask?.cancel()
        refreshTask?.cancel()
        syncTask = nil
        peersTask = nil
        commandsTask = nil
        refreshTask = nil
        await clock.stop()

        markStopped()
        publishPeerSummaries([])
        publish(
            PeerClockSnapshotMapper.snapshot(
                localPeerID: "\(clock.localPeerID)",
                coordinatorPeerID: nil,
                isCoordinator: false,
                offsetMs: nil,
                rttMs: nil,
                confidence: nil,
                status: .discovering,
                nowNs: clock.now,
                peerCount: 0
            )
        )
    }

    func broadcastRecordingCommand(_ payload: SynchronizedRecordingCommandPayload) async throws {
        let encodedPayload = try SynchronizedRecordingCommandCodec.encode(payload)
        let command = Command(
            type: SynchronizedRecordingCommandCodec.commandType,
            payload: encodedPayload
        )
        try await clock.broadcast(command)
    }

    func broadcastRigPresence(_ payload: RigPresencePayload) async throws {
        let encodedPayload = try RigPresenceCommandCodec.encode(payload)
        let command = Command(
            type: RigPresenceCommandCodec.commandType,
            payload: encodedPayload
        )
        try await clock.broadcast(command)
    }

    private func markStartedIfNeeded() -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }

        guard !isStarted else {
            return false
        }

        isStarted = true
        startErrorSnapshot = nil
        return true
    }

    private func storeStartError(_ snapshot: SyncClockSnapshot) {
        stateLock.lock()
        defer { stateLock.unlock() }

        isStarted = false
        startErrorSnapshot = snapshot
    }

    private func markStopped() {
        stateLock.lock()
        defer { stateLock.unlock() }

        isStarted = false
        startErrorSnapshot = nil
        latestPeerCount = 0
    }

    private func startSyncObserver() {
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            guard let self else { return }
            for await _ in self.clock.syncState {
                self.publish(self.snapshot())
            }
        }
    }

    private func startPeersObserver() {
        peersTask?.cancel()
        peersTask = Task { [weak self] in
            guard let self else { return }
            for await peers in self.clock.peers {
                self.storePeers(peers)
                self.publish(self.snapshot())
            }
        }
    }

    private func startCommandsObserver() {
        commandsTask?.cancel()
        commandsTask = Task { [weak self] in
            guard let self else { return }
            for await (sender, command) in self.clock.commands {
                do {
                    if let payload = try SynchronizedRecordingCommandCodec.decode(
                        type: command.type,
                        payload: command.payload
                    ) {
                        self.recordingCommandContinuation.yield(("\(sender)", payload))
                        continue
                    }

                    if let payload = try RigPresenceCommandCodec.decode(
                        type: command.type,
                        payload: command.payload
                    ) {
                        self.rigPresenceContinuation.yield(("\(sender)", payload))
                        continue
                    }
                } catch {
                    print("[RigCapture] ignored invalid sync command: \(error)")
                }
            }
        }
    }

    private func startRefreshLoop() {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                self.publish(self.snapshot())
                try? await Task.sleep(for: self.refreshInterval)
            }
        }
    }

    private func makeSnapshot() -> SyncClockSnapshot {
        let sync = clock.currentSync
        let coordinatorID = clock.coordinatorID
        let isCoordinator = coordinatorID == clock.localPeerID
        let peerCount = currentPeerCount()
        let status = mapStatus(from: sync, coordinatorID: coordinatorID, peerCount: peerCount)
        let quality = sync.quality
        let offsetMs = offsetMilliseconds(from: sync, isCoordinator: isCoordinator)
        let rttMs = quality.map { Double($0.roundTripDelayNs) / 1_000_000 }
        let confidence = quality?.confidence ?? (isCoordinator ? 1 : nil)

        return PeerClockSnapshotMapper.snapshot(
            localPeerID: "\(clock.localPeerID)",
            coordinatorPeerID: coordinatorID.map { "\($0)" },
            isCoordinator: isCoordinator,
            offsetMs: offsetMs,
            rttMs: rttMs,
            confidence: confidence,
            status: status,
            nowNs: clock.now,
            peerCount: peerCount
        )
    }

    private func mapStatus(
        from sync: SyncSnapshot,
        coordinatorID: PeerID?,
        peerCount: Int
    ) -> SyncClockStatus {
        guard peerCount > 0 else {
            return .discovering
        }

        guard coordinatorID != nil else {
            return .discovering
        }

        switch sync.state {
        case .idle, .discovering:
            return .discovering
        case .syncing:
            return .syncing
        case .synced:
            return sync.isSynchronized ? .synced : .syncing
        case .error:
            return .error
        }
    }

    private func offsetMilliseconds(
        from sync: SyncSnapshot,
        isCoordinator: Bool
    ) -> Double? {
        if isCoordinator {
            return 0
        }

        guard case let .synced(offset, _) = sync.state else {
            return nil
        }

        return offset * 1_000
    }

    private func storePeerCount(_ peerCount: Int) {
        stateLock.lock()
        defer { stateLock.unlock() }

        latestPeerCount = peerCount
    }

    private func storePeers(_ peers: [Peer]) {
        let coordinatorID = clock.coordinatorID
        let summaries = peers
            .map { peer in
                PeerClockPeerSummary(
                    id: "\(peer.id)",
                    displayName: peer.name,
                    connectionStateText: Self.connectionStateText(peer.status.connectionState),
                    isCoordinator: peer.id == coordinatorID,
                    roundTripMs: peer.status.syncQuality.map { Double($0.roundTripDelayNs) / 1_000_000 },
                    confidence: peer.status.syncQuality?.confidence
                )
            }
            .sorted { $0.id < $1.id }

        stateLock.lock()
        latestPeerCount = peers.count
        stateLock.unlock()

        publishPeerSummaries(summaries)
    }

    private func currentPeerCount() -> Int {
        stateLock.lock()
        defer { stateLock.unlock() }

        return latestPeerCount
    }

    private func publishPeerSummaries(_ peers: [PeerClockPeerSummary]) {
        Task { @MainActor [weak self] in
            self?.latestPeers = peers
        }
    }

    private func publish(_ snapshot: SyncClockSnapshot) {
        Task { @MainActor [weak self] in
            self?.latestSnapshot = snapshot
        }
    }

    private static func connectionStateText(_ state: ConnectionState) -> String {
        switch state {
        case .connected:
            return "connected"
        case .degraded:
            return "degraded"
        case .disconnected:
            return "disconnected"
        }
    }
}
