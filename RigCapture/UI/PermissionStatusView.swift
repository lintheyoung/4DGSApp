import SwiftUI

struct PermissionStatusView: View {
    let status: PermissionStatus

    var body: some View {
        Section {
            LabeledContent("Camera", value: status.camera.displayText)
            LabeledContent("Microphone", value: status.microphone.displayText)
            LabeledContent("Motion", value: status.motion.displayText)
        } header: {
            Text("Permissions")
        } footer: {
            Text("Camera and microphone show authorization state. Motion shows availability from the latest device scan.")
        }
    }
}

#Preview {
    List {
        PermissionStatusView(
            status: PermissionStatus(
                cameraAuthorizationStatus: .notDetermined,
                microphoneAuthorizationStatus: .authorized,
                motionAvailable: nil
            )
        )
    }
}
