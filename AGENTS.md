# AGENTS.md — TTL Cam

Authoritative guide for any AI coding agent or developer working on **TTL Cam**.
Read this file and [MEMORY.md](./MEMORY.md) before making changes.

## 1. Product Vision & Non-Negotiables

**TTL Cam** is a fast, native iOS camera for **temporary technical photos** (serial numbers, error screens, meters, routers, receipts) that need to be pasted straight into chats or AI tools without cluttering the user's iOS Photos library.

Non-negotiable principles:
- **Zero clutter, instant camera**: App opens directly into the live camera viewfinder. Stay in the camera after shutter with a compact `"Copied"` toast.
- **Zero cloud, zero accounts**: All temporary photos live strictly inside app sandbox storage (`Application Support/TTLCamPhotos`) with `isExcludedFromBackup = true` on the directory and every file (photo, thumbnail, metadata). Never add cloud sync, analytics, or accounts.
- **No Photos read permission**: Never request full Photos library read access. Only `NSPhotoLibraryAddUsageDescription` (`PHPhotoLibrary.requestAuthorization(for: .addOnly)`) is allowed, and it must only be requested when the user explicitly taps "Save to Photos".
- **One-tap copy everywhere**:
  - Auto-copy JPEG to `UIPasteboard.general` immediately after capture (when enabled).
  - Prominent primary **Copy** capsule button in both Gallery multi-select and Photo Detail view — never bury Copy inside Share.
  - Keep **Universal Clipboard** enabled (do **not** set `UIPasteboard.OptionsKey.localOnly = true`) so photos taken on iPhone paste directly on Mac (`⌘V`).
- **Native iPhone Camera feel**: Real optical lens presets (`0.5×`, `1×`, `2×`, `3×`/`5×`), pinch-to-zoom, tap-to-focus + vertical exposure drag, long-press **AE/AF Lock** (`0.45s`), flash (Auto/On/Off), continuous flashlight (torch), front/back flip, and hardware volume button shutter.

## 2. Project Structure & Targets

- **Xcode project**: `TTLCam.xcodeproj` (Swift 6.0, iOS 18.0 deployment target, iPhone-only `TARGETED_DEVICE_FAMILY = 1`, Automatic Signing, Team `W8954KT34C`).
- **Targets**:
  1. `TTLCam` (`com.yannaev.ttlcam`) — Main SwiftUI + AVFoundation app.
  2. `TTLCamControls` (`com.yannaev.ttlcam.controls`) — WidgetKit `ControlWidget` extension for iOS 18+ Control Center and Lock Screen quick launch.
- **Directory layout**:
  - `TTLCam/App/` — `TTLCamApp.swift` (lifecycle, 60s expiry sweep, deep link/intent routing), `TTLCamAppShortcuts.swift` (`AppShortcutsProvider`).
  - `TTLCam/Models/` — `AppSettings.swift` (`TTLPreset`, `ImageQuality`, `UserDefaults`-backed `@Observable`), `TempPhoto.swift`.
  - `TTLCam/Services/` — `CameraController.swift` (AVFoundation + Simulator fallback), `PhotoStorageManager.swift` (sandbox storage, downscaling, thumbnails, TTL purge), `ClipboardService.swift`, `PhotosExporter.swift`.
  - `TTLCam/Views/` — `CameraScreen.swift`, `CameraPreviewView.swift`, `GalleryView.swift`, `PhotoDetailView.swift`, `SettingsView.swift`, `ActivityShareSheet.swift`.
  - `TTLCam/Resources/{en,ru}.lproj/` — `Localizable.strings` and `InfoPlist.strings`.
  - `TTLCam/Assets.xcassets/` — `AppIcon`, `AccentColor`, `LaunchBackground` (`#000000`).
  - `Shared/` — `OpenCameraIntent.swift` (compiled into **both** `TTLCam` and `TTLCamControls`).
  - `TTLCamControls/` — `TTLCamControlWidget.swift`, `Info.plist`.

## 3. Build, Verify & Device Install Commands

### Verify compile (Simulator + Device, unsigned)
```bash
xcodebuild -project TTLCam.xcodeproj -scheme TTLCam -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath /tmp/ttlcam-dd CODE_SIGNING_ALLOWED=NO build
xcodebuild -project TTLCam.xcodeproj -scheme TTLCam -configuration Debug -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath /tmp/ttlcam-dd-device CODE_SIGNING_ALLOWED=NO build
```

### Signed Release build & install to connected iPhone
```bash
# Find device UDID
xcrun devicectl list devices

# Build signed Release (Automatic signing, Team W8954KT34C)
xcodebuild -project TTLCam.xcodeproj -scheme TTLCam -configuration Release -destination 'id=<DEVICE_UDID>' -derivedDataPath /tmp/ttlcam-dd-release -allowProvisioningUpdates build

# Install directly to iPhone
xcrun devicectl device install app --device <DEVICE_UDID> /tmp/ttlcam-dd-release/Build/Products/Release-iphoneos/TTLCam.app
```

**Important**: Always verify **both** `iphonesimulator` and `iphoneos` builds when touching `CameraController.swift`, because real AVFoundation camera code lives inside `#if !targetEnvironment(simulator)` blocks. Zero warnings is the target bar.

## 4. Engineering Rules & Known iOS Pitfalls

1. **Swift 6 + `@Observable` + AVFoundation**:
   - Private non-UI properties on `@MainActor @Observable` classes (like `AVCaptureDeviceInput`, `AVCapturePhotoOutput`, queues, observers) **must** be marked `@ObservationIgnored` (and `nonisolated(unsafe)` if touched on `sessionQueue`). Without `@ObservationIgnored`, `@Observable` turns them into computed accessors and triggers compiler warnings/concurrency issues.
2. **SwiftUI `.sheet` with `UIActivityViewController`**:
   - Always use `.sheet(item: $sharePayload)` with `SharePayload: Identifiable` — **never** `.sheet(isPresented:)` reading a separate `@State var urls` array, or iOS will render a blank black share sheet due to stale state capture.
3. **Photo Detail & Gallery UI Consistency**:
   - Keep `PhotoDetailView` in a `VStack(spacing: 0)` so the photo sits centered cleanly between the navigation bar and bottom action bar (no overlapping overlay).
   - Keep the bottom bar in `PhotoDetailView` visually consistent with `GalleryView` Select mode: full-width **Copy** capsule + circular icon-only buttons (`Save to Photos`, `Share`, `Delete`).
4. **Camera Focus & AE/AF Lock**:
   - Short tap = `.autoFocus` + `.autoExpose` + `isSubjectAreaChangeMonitoringEnabled = true` (auto-resets to continuous auto when phone moves to a new scene).
   - Long press (`0.45s`) = sets point, disables subject area monitoring, settles ~0.45s, then sets `.locked` on focus and exposure, with yellow `AE/AF LOCK` badge.
   - When adjusting `exposureTargetBias` while AE/AF Locked, temporarily switch exposure to `.continuousAutoExposure` during the vertical drag, apply bias, and re-lock on drag end (because `setExposureTargetBias` has no effect while `exposureMode == .locked`).
5. **Hardware Shutter**:
   - Use `AVCaptureEventInteraction` (`AVKit`, iOS 17.2+) attached to `CameraPreviewView`. Disable `captureInteraction.isEnabled` whenever Gallery or Settings sheets are open.
6. **Localization**:
   - Every user-facing string must be added to **both** `TTLCam/Resources/en.lproj/Localizable.strings` and `TTLCam/Resources/ru.lproj/Localizable.strings`.
7. **Adding New Files**:
   - This project uses an explicit `TTLCam.xcodeproj/project.pbxproj` (no SwiftPM/XcodeGen wrapper). Whenever adding or removing `.swift` files or resources, update `project.pbxproj` and verify with `xcodebuild`.

## 5. Project Workflow & Memory Discipline

- Before starting a new feature or fix, read [MEMORY.md](./MEMORY.md) to check current defaults, device details, and backlog items.
- After completing significant product or architecture changes, update [MEMORY.md](./MEMORY.md) (and this file if rules/commands changed) in the same commit.
- Keep commits small, focused, and clean (never commit `DerivedData`, `xcuserdata`, or temporary test photos).
