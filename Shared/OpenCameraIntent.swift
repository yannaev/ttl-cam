import AppIntents
import Foundation

extension Notification.Name {
    static let ttlCamOpenCameraRequested = Notification.Name("com.ttlcam.openCameraRequested")
}

struct OpenCameraIntent: AppIntent {
    static let title: LocalizedStringResource = "TTL Cam"
    static let description = IntentDescription("Open TTL Cam straight to the temporary camera.")
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: .ttlCamOpenCameraRequested, object: nil)
        return .result()
    }
}
