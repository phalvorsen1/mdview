# MDView 1.0 validation record

Validated on macOS 26.6 with Xcode 26.6 on July 10, 2026.

- Debug build: passed.
- Unit, security, performance, and UI tests: 11 passed, 0 failed.
- Static analyzer: passed.
- Universal Release build: passed for `arm64` and `x86_64`.
- Unsigned archive: passed at `Build/MDView.xcarchive`.
- Installed local smoke test: passed opening `Samples/Showcase.md` from `/Applications/MDView.app` through Launch Services.
- Embedded Quick Look extension: registered as `com.phalvorsen.mdview.quicklook` 1.0.0.
- App Intents metadata: extracted successfully.
- App and extension entitlements: sandboxed; app has user-selected file, scoped bookmark, and outbound trusted-media access only.
- Privacy manifest: bundled and declares no collection or tracking.
- 100 KB render test: approximately 0.39 seconds average in the instrumented Debug test.
- User state restoration: reading settings, recent files, selected sidebar mode, collapsed panels, trusted hosts, and document/settings window frames are persisted locally with `UserDefaults` and native window frame autosave.

Distribution validation still requires selecting the developer team in Xcode,
creating a Developer ID/App Store distribution archive, uploading it to App
Store Connect, and running the signed TestFlight smoke test. The command-line
keychain currently reports no valid code-signing identity, so those account-bound
steps cannot be completed by the local unsigned validation pass.
