import SwiftUI

struct ContentView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("RigCapture")
                    .font(.title)
                    .fontWeight(.semibold)
                Text("Single-device capture MVP")
                    .foregroundStyle(.secondary)
            }
            .padding()
            .navigationTitle("RigCapture")
        }
    }
}

#Preview {
    ContentView()
}
