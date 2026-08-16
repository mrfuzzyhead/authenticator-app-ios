# Security Review

Date: 2026-06-17

## Scope

Reviewed the greenfield Authenticator implementation in this repository:

- SwiftData models store folder and authenticator metadata.
- Keychain stores TOTP secrets using `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`.
- Face ID gates protected app actions where configured; iCloud restore requires the recovery password.
- Background re-authentication timeout is enforced from scene phase changes using the configured Settings timeout.
- TOTP generation supports SHA1 now and SHA256/SHA512 in the service architecture.
- Import supports standard `otpauth://totp` URLs and Google Authenticator `otpauth-migration://offline?data=...` protobuf payloads.
- Optional iCloud Backup produces password-protected encrypted snapshots in the user's private CloudKit database.
- Merge restore preserves local entries, skips exact duplicates, retains conflicting secrets, and saves restored secrets back into Keychain.

## Findings

### High

None found in the implemented core services.

### Medium

1. Face ID state is recorded in `AppStorage`. This does not store secrets, but a production app should pair it with a more explicit first-run security state and device capability checks.
2. QR scanning is wired through AVFoundation and the installable app target builds for iOS Simulator, but camera permission behavior still needs manual validation on a simulator/device with a camera source.

### Low

1. Clipboard clearing is best-effort and iOS may retain system-level clipboard history outside app control.
2. The app icon is present as a vector concept asset. Final iOS 26 icon modes should be verified in Xcode asset tooling.
3. UI tests use a DEBUG-only biometric bypass and in-memory SwiftData when launched with `--ui-testing`; production behavior still needs hardware Face ID validation.

## Positive Controls

- TOTP secrets are never modeled on `AuthItem`; only `secretKeyID` is stored in SwiftData.
- Keychain writes explicitly use `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`.
- Plaintext backup documents are only serialized in memory before AES-GCM encryption.
- The recovery password-derived key is stored only in the device Keychain; the password itself is not retained.
- Backup keys are derived using PBKDF2-HMAC-SHA256 with a random salt and an envelope-recorded iteration count.
- Unit tests cover RFC TOTP generation, QR parsing, Google migration decoding, duplicate detection, pin sorting, and encrypted backup round-trip.
- `xcodebuild -project FuzzyAuth.xcodeproj -scheme FuzzyAuth -destination 'generic/platform=iOS Simulator' build` succeeds and produces `FuzzyAuth.app`.
- The built app plist contains `net.fuzzyhead.authenticator`, `NSCameraUsageDescription`, and `NSFaceIDUsageDescription`.
- The app installs and launches on an iOS 26.5 simulator with `--ui-testing --reset-state`; first-launch visual output is captured at `fuzzyauth-simulator-first-launch.png`.
- The app icon is PNG-backed in the asset catalog and compiles into the app bundle.
- The Settings navigation flow passes through the Xcode iOS UI-test scheme after the iCloud Backup integration.

## Recommended Next Steps

1. Validate QR scanning, Face ID, clipboard clearing, and signed CloudKit backup/restore on an iOS 26 device.
2. Run a device build and manually inspect Keychain/SwiftData contents to confirm no secrets are persisted outside Keychain.
3. Profile the 600,000-iteration backup KDF on target devices before release.
