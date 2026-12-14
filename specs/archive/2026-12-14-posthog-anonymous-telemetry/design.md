# Design: SubPulse Anonymous PostHog Telemetry

## 1. Configuration (`SubPulse/Models/AppConfig.swift`)
Add `AppConfig.Telemetry`:
```swift
enum Telemetry {
    static let appSlug = "subpulse"
    static let postHogHost = "https://us.i.posthog.com"
    static let postHogAPIKey = "phc_wuxeoVZSA3twTB3ddU3UYkeCtrNi8eLyspp3ybBCTduc"
}
```

## 2. Core Service (`SubPulse/Services/SubTelemetry.swift`)
- `SubTelemetry` enum:
  - `anonymousInstallID`: lazily generated `"anon-\(UUID().uuidString.lowercased())"` persisted in `UserDefaults.standard` under `"subpulse.telemetry.anonymousInstallID"`.
  - `releaseChannel`: `"debug"` (`#if DEBUG`), `"testflight"` (`sandboxReceipt`), else `"app_store"`.
  - `isSuppressedForTesting`: suppresses network calls when `XCTestConfigurationFilePath` is set or QA launch args are present.
  - `forbiddenPropertyKeys`: blocks `"name"`, `"service_name"`, `"title"`, `"amount"`, `"price"`, `"cost"`, `"notes"`, `"ocr_text"`, `"raw_text"`, `"email"`, `"phone"`, `"card"`, `"account"`, etc., plus basic email/currency-free sanitization.
  - `countBucket(_:)`: `"0"`, `"1-3"`, `"4-10"`, `"11-25"`, `"26+"` (matches SubPulse's 3-sub free limit).
  - `buildPayload(...)`: attaches `$process_person_profile: false`, `$geoip_disable: true`, `$ip: null`, `$lib: "subpulse-swift-http"`, `app: "subpulse"`, `channel`, `app_version`, `build_number`, `locale`, `os_version` (preventing GeoIP coarse-location enrichment and raw IP storage; pair with PostHog Project Settings → Privacy → Discard client IP data).
  - `resetAnonymousInstallID()`: removes `subpulse.telemetry.anonymousInstallID` when the user invokes **Delete All Local Data**.
  - `track(_:properties:)`: JSON-serializes payload and sends via `URLSession.shared.dataTask` wrapped in `UIApplication.shared.beginBackgroundTask` so `app_backgrounded` and final `screen_dwell` flush reliably.
- `SubDwellTracker` (`@MainActor final class`):
  - Tracks `sessionStartedAt` via `CACurrentMediaTime()` on `scenePhase` transitions (`.active` / `.background`; ignores transient `.inactive` such as StoreKit sheets so active dwell is not fragmented).
  - Tracks root tab switching (`overview`, `subscriptions`, `upcoming`, `settings`) and modal screens (`onboarding`, `paywall`, `smart_import`, `subscription_form`, `share_card`) via `.trackSubScreenDwell(_:properties:)`.
  - Clamps dwell to `[0.3s, 14400s]` rounded to 0.1s.

## 3. Instrumentation Points
- `SubPulseApp.swift`: observe `@Environment(\.scenePhase)` → call `SubDwellTracker.shared.onAppForegrounded()` / `onAppBackgrounded()`.
- `ContentView.swift`:
  - Track `selectedTab` changes via `SubDwellTracker.shared.switchRootTab(to:)`.
  - Pass explicit `paywallSource: String` into `PaywallView` (`"overview"`, `"subscriptions"`, `"settings"`, `"quota_gate"`).
- `OnboardingView.swift`:
  - `.trackSubScreenDwell("onboarding")`
  - Emit `onboarding_page_viewed` (`page`: 0/1/2), `onboarding_completed` (`imported_bucket`, `used_ocr`, `skipped`).
- `SubscriptionFormView.swift` / `SubscriptionListView.swift` / `SmartImportView.swift`:
  - Emit `subscription_added` (`source`, `is_trial`, `cycle`, `count_bucket`), `subscription_deleted`, `quota_limit_hit` (`source`), `ocr_scan_completed` (`candidates_bucket`).
- `PaywallView.swift` & `StoreManager.swift`:
  - `.trackSubScreenDwell("paywall", properties: ["source": source])`
  - Emit `paywall_opened` (`source`, `products_loaded`), `paywall_plan_selected` (`plan`), `purchase_started` (`plan`), `purchase_completed` (`plan`), `purchase_cancelled` (`plan`), `purchase_failed` (`plan`, `error_domain`, `error_code`), `restore_completed` (`restored_pro`).
- `OverviewView.swift` / `SettingsView.swift`:
  - Emit `share_card_opened`, `csv_exported` (`count_bucket`).

## 4. Privacy & Compliance Files
- `SubPulse/PrivacyInfo.xcprivacy`: add one `NSPrivacyCollectedDataTypes` dict:
  - `NSPrivacyCollectedDataType`: `NSPrivacyCollectedDataTypeProductInteraction`
  - `NSPrivacyCollectedDataTypeLinked`: `false`
  - `NSPrivacyCollectedDataTypeTracking`: `false`
  - `NSPrivacyCollectedDataTypePurposes`: `["NSPrivacyCollectedDataTypePurposeAnalytics"]`
- `docs/privacy.html`: update Sections 1 & 4 to clearly distinguish:
  - Subscription records remain 100% local on-device.
  - Anonymous, non-personal product interaction events (app screens, feature usage counts, StoreKit purchase funnel) are sent to PostHog with a random install UUID, zero PII, zero subscription names/prices, and zero cross-app tracking.

## 5. Edge Cases & Verification Plan
- **Offline / blocked network**: `URLSession` fails silently within 8s without affecting UI or throwing errors.
- **Transient `.inactive` during StoreKit purchase sheet**: `onAppForegrounded` no-ops when `sessionStartedAt != nil`, preserving accurate `paywall` dwell time.
- **Privacy leak guard**: verify no `SubscriptionItem.name`, `amount`, `notes`, or raw OCR text is ever passed to `SubTelemetry.track`; add lightweight Swift verification script / compile & unit check via `xcodebuild`.
- **Xcode project integration**: add `SubTelemetry.swift` to `SubPulse.xcodeproj/project.pbxproj` cleanly and run full `xcodebuild build` for iOS Simulator.
