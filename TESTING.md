# Testing

## Core and Package Tests

Run:

```sh
swift test
```

Current coverage includes:

- RFC 6238 TOTP generation.
- Countdown state mapping.
- `otpauth://totp` parsing.
- Google Authenticator migration protobuf decoding.
- Duplicate import detection.
- Pinned item sorting.
- Encrypted backup round-trip.
- Backup password validation.

The SwiftPM run also compiles the UI test target. UI tests are skipped under SwiftPM because they require the Xcode iOS UI-test runner with a target application.

## iOS Simulator Build

Run:

```sh
xcodebuild -project FuzzyAuth.xcodeproj -scheme FuzzyAuth -destination 'generic/platform=iOS Simulator' build
```

This validates the installable `FuzzyAuth.app` target against the iOS simulator SDK.
The current build emits no app-code warnings; Xcode may print a harmless AppIntents metadata notice because the app does not link AppIntents.

The built app should include:

- `CFBundleIdentifier = net.fuzzyhead.authenticator`
- `NSCameraUsageDescription`
- `NSFaceIDUsageDescription`

## Simulator Install And Launch

An iOS 26.5 simulator install/launch has been validated with:

```sh
xcrun simctl install <device-id> ~/Library/Developer/Xcode/DerivedData/.../FuzzyAuth.app
xcrun simctl launch <device-id> net.fuzzyhead.authenticator --ui-testing --reset-state
xcrun simctl io <device-id> screenshot fuzzyauth-simulator-first-launch.png
```

The captured first-launch screenshot is [fuzzyauth-simulator-first-launch.png](/Users/bradleysearle/Documents/Repos/fuzzyhead/fuzzy-auth/fuzzyauth-simulator-first-launch.png).

## UI Tests

The UI tests live in `Tests/FuzzyAuthUITests/FuzzyAuthUITests.swift` and cover:

- First-launch Face ID gate.
- Add account flow.
- Import account flow.
- Pin, copy, and export flow.

Run them from the Xcode iOS UI-test scheme with:

```sh
xcodebuild test -project FuzzyAuth.xcodeproj -scheme FuzzyAuth -destination 'id=<iOS-26-simulator-device-id>'
```

Validated on 2026-06-17 against the iOS 26.5 `iPhone 17 Pro` simulator (`71EC0C2C-7306-46DD-9555-403716DC9144`): 4 tests, 0 failures.

The app includes debug-only launch arguments for UI tests:

- `--ui-testing`: bypasses biometric prompts in DEBUG builds only.
- `--reset-state`: resets the first-launch lock state for repeatable UI flows.

When `--ui-testing` is present in a DEBUG build, SwiftData uses an in-memory model container so each UI test launch starts with clean app data.
