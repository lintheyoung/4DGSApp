import SwiftUI
import UniformTypeIdentifiers

struct ExportView: View {
    let state: RecordingState
    @State private var isExporting = false
    private let exportManager = FileExportManager()

    var body: some View {
        Section("Export") {
            if case .completed(let sessionURL) = state {
                Button {
                    isExporting = true
                } label: {
                    Label("Export Session", systemImage: "square.and.arrow.up")
                }
                .fileExporter(
                    isPresented: $isExporting,
                    item: Optional(exportManager.exportableSession(directoryURL: sessionURL)),
                    contentTypes: [UTType.folder],
                    defaultFilename: sessionURL.lastPathComponent,
                    onCompletion: { (_: Result<URL, Error>) in }
                )
            } else {
                Text("Complete a recording to export the session.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

#Preview {
    List {
        ExportView(state: .idle)
    }
}
