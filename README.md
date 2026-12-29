# TTL Cam

A minimal, native iPhone camera for **temporary technical photos** (serial numbers, error screens, meters, routers, documents) that you want to copy and paste straight into chats or AI tools — without cluttering your Photos library or syncing to iCloud.

## Features

- **Opens straight into the camera**: Native iOS Camera ergonomics with zero modes or filters.
- **Real iPhone lenses**: Automatically detects physical lenses (`0.5×`, `1×`, `2×`, `3×`/`5×`) via virtual multi-camera, plus pinch-to-zoom.
- **Native focus, exposure & AE/AF Lock**: Tap to focus/expose, drag vertically to adjust brightness, long-press (`0.45s`) for `AE/AF LOCK`, continuous flashlight (torch) for dark spaces, flash (Auto/On/Off), and hardware volume button shutter.
- **Instant clipboard + Universal Clipboard**: Captured photos are copied immediately to `UIPasteboard` (ready for `⌘V` on your Mac too) with a compact `"Copied"` toast.
- **Automatic TTL deletion**: Configurable lifetime (`15 min`, `1 hour`, `24 hours`, `7 days`, `30 days`, `365 days`). Each photo keeps its own expiration timestamp and is automatically purged when expired.
- **Strictly local & private**: Stored inside app sandbox (`Application Support/TTLCamPhotos`) with `isExcludedFromBackup = true`. No accounts, no cloud sync, no Photos library read access.
- **Temporary gallery & one-tap Copy viewer**: Grid with remaining TTL countdowns, multi-select (Copy / Share / Delete), Delete All, zoomable fullscreen viewer with prominent **Copy** button, Share, Delete, and optional write-only **Save to Photos**.
- **Quick launch**: iOS 18+ Control Center & Lock Screen `ControlWidget` + `AppIntent` for Action Button and Shortcuts.
- **Localized**: English and Russian (automatic by iOS language).

## Requirements

- Xcode 16+ / Swift 6
- iOS 18.0+ (iPhone)

## Build & Run

1. Open `TTLCam.xcodeproj` in Xcode.
2. Select your Development Team in **Signing & Capabilities** for both `TTLCam` and `TTLCamControls` targets (and customize the Bundle ID if needed).
3. Select your iPhone (or an iOS Simulator — includes a built-in test viewfinder) and press **Run (`⌘R`)**.

Or build & install via CLI:

```bash
xcodebuild -project TTLCam.xcodeproj -scheme TTLCam -configuration Release \
  -destination 'id=<YOUR_IPHONE_UDID>' -allowProvisioningUpdates build

xcrun devicectl device install app --device <YOUR_IPHONE_UDID> \
  <BUILT_PRODUCTS_DIR>/TTLCam.app
```

## For AI Agents

See [AGENTS.md](./AGENTS.md) and [MEMORY.md](./MEMORY.md) for architecture details, engineering rules, and current project state.
