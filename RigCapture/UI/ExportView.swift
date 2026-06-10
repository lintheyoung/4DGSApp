import SwiftUI
import UniformTypeIdentifiers

struct ExportView: View {
    let state: RecordingState
    @State private var exportableSession: ExportableSession?
    @State private var isPreparingExport = false
    @State private var isExporting = false
    @State private var exportErrorMessage: String?
    private let exportManager = FileExportManager()

    var body: some View {
        Section("Export") {
            if case .completed(let sessionURL) = state {
                Button {
                    prepareExport(sessionURL: sessionURL)
                } label: {
                    if isPreparingExport {
                        Label("Preparing ZIP", systemImage: "archivebox")
                    } else {
                        Label("Export Session ZIP", systemImage: "square.and.arrow.up")
                    }
                }
                .disabled(isPreparingExport)

                if let exportErrorMessage {
                    Text(exportErrorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                if isPreparingExport {
                    ProgressView()
                }

                Color.clear
                    .frame(height: 0)
                    .fileExporter(
                        isPresented: $isExporting,
                        item: exportableSession,
                        contentTypes: [.rigCaptureZipArchive],
                        defaultFilename: sessionURL.lastPathComponent,
                        onCompletion: { result in
                            if case .failure(let error) = result {
                                exportErrorMessage = error.localizedDescription
                            }
                        }
                    )
            } else {
                Text("Complete a recording to export the session.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func prepareExport(sessionURL: URL) {
        isPreparingExport = true
        exportErrorMessage = nil
        exportableSession = nil
        let exportManager = exportManager

        Task.detached(priority: .utility) {
            do {
                let exportableSession = try exportManager.prepareExportableSession(directoryURL: sessionURL)
                await MainActor.run {
                    self.exportableSession = exportableSession
                    self.isPreparingExport = false
                    self.isExporting = true
                }
            } catch {
                await MainActor.run {
                    self.isPreparingExport = false
                    self.exportErrorMessage = error.localizedDescription
                }
            }
        }
    }
}

#Preview {
    List {
        ExportView(state: .idle)
    }
}
