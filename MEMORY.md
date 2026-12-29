# Project Memory — TTL Cam

Living state of the project so any agent in a new conversation can pick up immediately.
Last updated: 2026-12-29

## Current Shipped State (v1.0 — App Store Ready)

- **Repository**: `git@github.com:yannaev/ttl-cam.git`
- **Bundle IDs**:
  - Main App: `com.yannaev.ttlcam`
  - ControlWidget Extension: `com.yannaev.ttlcam.controls`
- **Signing / Distribution**:
  - Paid Apple Developer account: **Alexandr Yannaev**, Team ID `W8954KT34C` (`Apple Development: Alexandr Yannaev (DTM5JLBDM5)`).
  - Provisioning profile valid through `2027-08-12`.
  - No Apple notarization needed (iOS direct device install via Xcode / `devicectl`).
- **App Store Preparation**:
  - `TTLCam/PrivacyInfo.xcprivacy` added and bundled (`NSPrivacyTracking = false`, `UserDefaults` reason `CA92.1`).
  - `ITSAppUsesNonExemptEncryption = false` set in `TTLCam/Info.plist`.
  - Bilingual Privacy Policy added in `PRIVACY.md`.
  - Ready-to-paste App Store Connect texts (EN + RU + App Review Notes) in `docs/app-store-metadata.md`.
  - Designer 6.9" App Store preview mockups (`1320×2868`, opaque PNG, 5 RU + 5 EN slides) in `docs/app-store-screenshots/{ru,en}/`.
  - Verified clean Release archive (`xcodebuild archive` with `-validate-for-store`, 0 warnings).
- **Owner's Primary Test Device**:
  - iPhone 14 Pro (`iPhone15,2`), UDID `00008120-001019200AE8201E`.
  - Release build tested and installed directly via `xcrun devicectl device install app`.

## Finalized Product Decisions

| Area | Decision |
| --- | --- |
| **Post-shutter flow** | Stay in camera + `"Copied"` toast + corner thumbnail update |
| **TTL presets** | `15 min`, **`1 hour` (default)**, `24 hours`, `7 days`, `30 days`, `365 days` |
| **TTL change rule** | Changing TTL in Settings applies **only to new photos** (each photo stores fixed `expiresAt`) |
| **Image quality & JPEG** | `2048 px` @ JPEG `0.85` (default), `1280 px` @ JPEG `0.82`, `Original` @ JPEG `0.92` |
| **Clipboard** | Auto-copy enabled by default; Universal Clipboard enabled (`localOnly` not set); optional `Expire clipboard with TTL` toggle (default OFF) |
| **Camera controls** | Real lenses (`0.5×`, `1×`, `2×`, `3×`/`5×`), pinch zoom, tap focus + vertical exposure drag, long-press `0.45s` AE/AF Lock, flash (Auto/On/Off), continuous flashlight (torch), front/back flip, volume button shutter |
| **Gallery** | 3-column grid with remaining TTL badges, multi-select (Copy / Share / Delete), Delete All with confirmation |
| **Photo Detail** | `VStack` centered zoomable pager + unified bottom bar matching Select mode: wide **Copy** capsule + icon-only **Save to Photos**, **Share**, **Delete** |
| **Quick launch** | iOS 18+ `ControlWidget` (Control Center + Lock Screen) + `AppIntent` / `AppShortcutsProvider` (Action Button + Shortcuts) |
| **Localization** | Russian + English (automatic by system locale) |

## Resolved Issues Log

1. **Swift 6 `@Observable` warnings**: Added `@ObservationIgnored` to private `AVFoundation` properties in `CameraController.swift` -> 0 warnings on both `iphonesimulator` and `iphoneos`.
2. **Blank black Share sheet in Gallery Select mode**: Replaced `.sheet(isPresented:)` with `.sheet(item: $sharePayload)` using `SharePayload` in both `GalleryView` and `PhotoDetailView`.
3. **Photo Detail overlap & downward shift**: Switched `PhotoDetailView` from `ZStack` overlay + `.ignoresSafeArea()` to clean `VStack(spacing: 0)` and unified the bottom action bar with Gallery Select mode.
4. **AE/AF Lock**: Added `UILongPressGestureRecognizer` (`0.45s`), lock settling, subject-area-change reset when unlocked, and temporary exposure unlock-relock during vertical bias adjustment.

## Open Questions & Potential Future Improvements

- User asked whether `Expire clipboard with TTL` toggle is really needed — consider removing it from `SettingsView` if user decides they prefer a cleaner Settings screen.
- Control Center & Lock Screen `ControlWidget` not yet field-tested by user on iPhone 14 Pro — verify after first test.
- Optional future ideas (only if requested):
  - Configurable JPEG compression percentage or HEIC option.
  - Quick Crop / Rotate before copying.
  - Unit tests target for `PhotoStorageManager` TTL expiration and `AppSettings` persistence.
