import AppIntents
import SwiftUI
import WidgetKit

struct OpenCameraControl: ControlWidget {
    static let kind: String = "com.yannaev.ttlcam.open-camera"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenCameraIntent()) {
                Label("TTL Cam", systemImage: "camera.viewfinder")
            }
        }
        .displayName("TTL Cam")
        .description("Quickly open the temporary camera.")
    }
}

@main
struct TTLCamControlsBundle: WidgetBundle {
    var body: some Widget {
        OpenCameraControl()
    }
}
