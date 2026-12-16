# Proposal: SubPulse Anonymous PostHog Telemetry (v1.0.2)

## Why
SubPulse 1.0 is now live on the App Store with real organic traffic and downloads, but currently has zero in-app analytics. We can only see delayed (24–48h) App Store Connect impressions/downloads and have zero visibility into:
- Where new users drop off during onboarding (`OnboardingView`),
- Whether users actually add subscriptions (manual vs. quick-preset vs. screenshot OCR import),
- How often users hit the 3-subscription free quota and open `PaywallView`,
- Which plan (`monthly` / `yearly` / `lifetime`) users select and whether StoreKit purchases succeed, cancel, or fail,
- Screen dwell time and retention across tabs (`overview`, `subscriptions`, `upcoming`, `settings`).

## What Changes
1. **Zero-SDK PostHog HTTP Telemetry (`SubTelemetry.swift`)**:
   - Mirror the proven privacy-first implementation used in LapPulse & Pact75 (`POST https://us.i.posthog.com/i/v0/e/`).
   - Shared PostHog US project (`phc_wuxeoVZSA3twTB3ddU3UYkeCtrNi8eLyspp3ybBCTduc`), distinguished by `app: "subpulse"` and `channel: "debug" | "testflight" | "app_store"`.
   - Strict personless mode (`$process_person_profile: false`), anonymous random `anon-<UUID>` install ID, `UIBackgroundTask` flush safety, automatic suppression during XCTest/QA launches, and forbidden-key sanitizer so zero subscription names, prices, notes, or PII ever leave the device.
   - Foreground/background session duration & monotonic screen dwell tracker (`SubDwellTracker`).
2. **Core Funnel & Engagement Events**:
   - Lifecycle & Navigation: `app_foregrounded`, `app_backgrounded`, `tab_switched`, `screen_viewed`, `screen_dwell`.
   - Onboarding Funnel: `onboarding_started`, `onboarding_page_viewed`, `onboarding_completed` (with coarse count bucket & whether OCR was used).
   - Core Value Actions: `subscription_added` (`source`: `manual` / `preset` / `ocr_import` / `onboarding_preset` / `onboarding_ocr`, `is_trial`, `cycle`, `count_bucket`), `subscription_deleted`, `ocr_scan_completed` (`candidates_bucket`), `csv_exported`, `share_card_opened`, `notification_permission_result`.
   - Monetization Funnel: `quota_limit_hit`, `paywall_opened` (`source`: `overview` / `subscriptions` / `settings` / `quota_gate` / `onboarding`), `paywall_plan_selected` (`plan`: `monthly` / `yearly` / `lifetime`), `purchase_started`, `purchase_completed`, `purchase_cancelled`, `purchase_failed` (`error_domain` / `error_code` only), `restore_completed` (`restored_pro`).
3. **Privacy & App Store Compliance Alignment**:
   - Update `SubPulse/PrivacyInfo.xcprivacy` to declare `NSPrivacyCollectedDataTypeProductInteraction` (`Analytics`, not linked to user, not used for tracking).
   - Update `docs/privacy.html` Section 4 to transparently disclose anonymous, non-personal product interaction analytics via PostHog (zero subscription content, zero PII, zero ad tracking).
   - Update App Store Connect **App Privacy** label (`产品交互 -> 用于分析、未关联身份、不用于追踪`) before submitting `v1.0.2`.

## Non-Goals
- **No Sentry SDK** in this change (keeps zero third-party SwiftPM dependencies and avoids extra binary size / DSN setup; App Store Connect crash logs remain available).
- **No user accounts, IDFA, ATT prompt, or cross-app tracking**.
- **No collection of subscription names, amounts, currencies-per-item, notes, or OCR text**.
- **No changes to SubPulse v1.0.1** (already `WAITING_FOR_REVIEW`); this targets `v1.0.2` via PR + CI Release after 1.0.1 approves or when ready.

## Impact & Risks
- **Privacy / App Review Risk**: Low if `PrivacyInfo.xcprivacy`, `docs/privacy.html`, and ASC App Privacy label are all updated in lockstep (exact pattern already verified on LapPulse).
- **Performance / Network Risk**: Negligible; fire-and-forget async `URLSession` POSTs with 8s timeout, zero blocking on main thread, silent failure offline.
- **Data Model Risk**: None (zero SwiftData schema changes; only one `UserDefaults` key `subpulse.telemetry.anonymousInstallID`).
