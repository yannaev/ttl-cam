---
description: Session workflow, verification, and memory maintenance rules for TTL Cam
---

# TTL Cam — Project Workflow Rules

1. **Start of session**: Read `AGENTS.md` and `MEMORY.md` before changing code so you preserve product invariants, signing settings, and known fixes.
2. **Dual-target verification**: After any Swift or Xcode project change, build for both `iphonesimulator` and `iphoneos` (unsigned or signed) and ensure 0 errors and 0 warnings.
3. **Localization parity**: Keep `TTLCam/Resources/en.lproj/Localizable.strings` and `TTLCam/Resources/ru.lproj/Localizable.strings` strictly in sync on every UI text change.
4. **Device deploys**: When installing to the user's iPhone, build `Release` configuration (`-allowProvisioningUpdates`) and install via `xcrun devicectl device install app`.
5. **Memory updates**: Whenever defaults, features, signing/device details, or known pitfalls change, update `MEMORY.md` (and `AGENTS.md` if rules changed) in the same commit.
