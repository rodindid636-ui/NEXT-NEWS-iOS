# NextNews-iOS (Swift 6 / SwiftUI, iPhone-Only)

## Requirements & Architecture
- **Platform**: iOS 17.0+, iPhone-only (`TARGETED_DEVICE_FAMILY = 1`)
- **Language**: Swift 6 with `SWIFT_STRICT_CONCURRENCY = complete`
- **Security**: Apple Keychain (`KeychainStore.swift`), Face ID / Passcode approval gate (`LAContext`), zero hardcoded API keys
- **News & AI (Rashid AI)**: Identifiable RSS/Atom fallback + backend `/api/*` proxy (`NEXTNEWS_BACKEND_URL` in `Info.plist`) using configured model `gemini-4-hydrogen` with automatic 503/429 exponential backoff retries
- **Social Publishing**: Official `ASWebAuthenticationSession` OAuth for TikTok & Facebook (`TIKTOK_CLIENT_KEY` / `FACEBOOK_APP_ID` in `Info.plist`) with mandatory explicit owner approval before posting
- **Notifications**: `UNUserNotificationCenter` daily wellness reminders + `BGAppRefreshTask`
- **Firebase (Optional)**: Activated only when `GoogleService-Info.plist` and Firebase iOS SDK (`FirebaseCore` / `FirebaseAILogic`) are added (`FirebaseIntegrationGuard.swift`)

## Building & Verifying on macOS with Xcode 16+
1. Open `NextNews-iOS/NextNews.xcodeproj` in Xcode on macOS (or run `xcodegen generate` inside `NextNews-iOS`).
2. Select an iPhone simulator (e.g., `iPhone 16`) and build/test:
   ```bash
   xcodebuild -project NextNews.xcodeproj -scheme NextNews -destination 'platform=iOS Simulator,name=iPhone 16' build
   ```
3. To enable TikTok/Facebook OAuth, add `TIKTOK_CLIENT_KEY` and `FACEBOOK_APP_ID` to `NextNews/Info.plist`.
4. To enable Firebase, drop your `GoogleService-Info.plist` into `NextNews/` and add `firebase-ios-sdk` via Swift Package Manager.
