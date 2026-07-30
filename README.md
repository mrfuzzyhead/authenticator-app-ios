# Authenticator

Native SwiftUI authenticator app for iOS 26. The app is fully offline, stores TOTP secrets in Keychain only, and supports Google Authenticator migration imports plus encrypted JSON backups.

## Structure

- `Sources/FuzzyAuthCore`: testable models, security, TOTP, import/export, repositories.
- `Sources/FuzzyAuthApp`: SwiftUI app, design system, screens, reusable components.
- `Tests/FuzzyAuthCoreTests`: unit coverage for code generation, parsing, migration decoding, folder sorting, duplicate detection, and export round trips.

## Verification

Run core tests with:

```sh
swift test
```

Validate the installable iOS app bundle with:

```sh
xcodebuild -project FuzzyAuth.xcodeproj -scheme FuzzyAuth -destination 'generic/platform=iOS Simulator' build
```

Open [FuzzyAuth.xcodeproj](/Users/bradleysearle/Documents/Repos/fuzzyhead/fuzzy-auth/FuzzyAuth.xcodeproj) in Xcode 26 and run the `FuzzyAuth` app target on an iOS 26 simulator/device.

The iOS app privacy strings live in [ProjectSupport/FuzzyAuthApp-Info.plist](/Users/bradleysearle/Documents/Repos/fuzzyhead/fuzzy-auth/ProjectSupport/FuzzyAuthApp-Info.plist).
