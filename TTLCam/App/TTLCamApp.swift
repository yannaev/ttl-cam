import Combine
import SwiftUI

@main
struct TTLCamApp: App {
    @Environment(\.scenePhase) private var scenePhase

    @State private var settings = AppSettings()
    @State private var storage = PhotoStorageManager()
    @State private var camera = CameraController()

    @State private var isShowingGallery = false
    @State private var isShowingSettings = false

    private let cleanupTimer = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    var body: some Scene {
        WindowGroup {
            CameraScreen(
                camera: camera,
                isShowingGallery: $isShowingGallery,
                isShowingSettings: $isShowingSettings
            )
            .environment(settings)
            .environment(storage)
            .onReceive(cleanupTimer) { now in
                storage.purgeExpired(now: now)
            }
            .onReceive(NotificationCenter.default.publisher(for: .ttlCamOpenCameraRequested)) { _ in
                isShowingGallery = false
                isShowingSettings = false
                camera.startSession()
            }
            .onOpenURL { _ in
                isShowingGallery = false
                isShowingSettings = false
                camera.startSession()
            }
            .onChange(of: scenePhase) { _, newPhase in
                switch newPhase {
                case .active:
                    storage.purgeExpired()
                    if camera.authorizationState == .authorized {
                        camera.startSession()
                    }
                case .background:
                    camera.stopSession()
                case .inactive:
                    break
                @unknown default:
                    break
                }
            }
        }
    }
}
