# Authenticator App Design

## Product Shape

Authenticator is a first-party-feeling iOS 26 authenticator for personal offline use. The app starts locked, requires Face ID setup on first launch, and then opens into a folder-first dashboard.

## Navigation

1. Face ID Setup
   - Mandatory first-run gate.
   - Explains that secrets live in Keychain only and the app has no backend/cloud sync.
2. Dashboard
   - Quick Access: Pinned, All Items, Unfiled.
   - Folders: user-created folders.
   - Toolbar: Settings, Add, Import, Export.
3. Item List
   - Native list rows show issuer, account, code, countdown, and pin status.
   - Tap copies the code.
   - Long press supports pin/unpin, copy, and move to folder.
4. Add
   - Manual account entry with issuer, account, secret, folder, algorithm, digits, and period.
5. Import
   - QR scanner for `otpauth://totp` and Google migration payloads.
   - Paste/manual payload fallback.
   - Encrypted backup file restore with password.
   - Preview and import summary.
6. Export
   - Requires Face ID immediately before export.
   - Scope picker: all accounts, one folder, or pinned accounts.
   - Password-protected encrypted JSON backup.
7. Settings
   - Security timeout and lock-now action.
   - Folder management.
   - Privacy/about details.

## Design System

- Native `NavigationStack`, `List`, `Form`, `Section`, `ToolbarItem`, `Picker`, `ShareLink`, `ContentUnavailableView`, context menus, and swipe actions.
- SF Symbols for all actions.
- No custom tab bar or web-style dashboard.
- Rounded controls stay within native SwiftUI defaults; custom repeated surfaces use the shared `AppTheme.cornerRadius` value.
- OTP codes use monospaced digits.
- Countdown tint states:
  - Normal: 30-11 seconds.
  - Warning: 10-6 seconds.
  - Critical: 5-1 seconds.

## Accessibility

- Dynamic Type is preserved by using native text styles.
- VoiceOver labels are provided for codes and countdown state.
- Native controls provide built-in focus, contrast, and hit target behavior.
- Copy success uses sensory feedback where available.
