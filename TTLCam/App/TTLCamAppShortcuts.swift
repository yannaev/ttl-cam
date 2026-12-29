import AppIntents

struct TTLCamAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenCameraIntent(),
            phrases: [
                "Open \(.applicationName)",
                "Take temporary photo with \(.applicationName)",
                "Открыть \(.applicationName)"
            ],
            shortTitle: "TTL Cam",
            systemImageName: "camera.viewfinder"
        )
    }
}
