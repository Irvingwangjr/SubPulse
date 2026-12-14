# Tasks: SubPulse Anonymous PostHog Telemetry (v1.0.2)

- [x] 1. Add `AppConfig.Telemetry` constants (`appSlug = "subpulse"`, PostHog US host & project key) in `SubPulse/Models/AppConfig.swift`.
- [x] 2. Implement `SubPulse/Services/SubTelemetry.swift` (`SubTelemetry`, `SubDwellTracker`, `.trackSubScreenDwell`) and register the file in `SubPulse.xcodeproj/project.pbxproj`.
- [x] 3. Wire lifecycle & tab dwell tracking in `SubPulseApp.swift` and `ContentView.swift` (including explicit `paywallSource` tracking).
- [x] 4. Wire onboarding & core value funnel events in `OnboardingView.swift`, `SubscriptionListView.swift`, `SubscriptionFormView.swift`, `SmartImportView.swift`, `OverviewView.swift`, and `SettingsView.swift`.
- [x] 5. Wire monetization funnel events in `PaywallView.swift` and `StoreManager.swift` (`paywall_opened`, `paywall_plan_selected`, `purchase_started/completed/cancelled/failed`, `restore_completed`).
- [x] 6. Update `SubPulse/PrivacyInfo.xcprivacy` (`NSPrivacyCollectedDataTypeProductInteraction`, Analytics, unlinked, non-tracking) and `docs/privacy.html` (transparent anonymous PostHog disclosure).
- [x] 7. Verify privacy compliance (grep audit confirming zero PII / subscription names / amounts passed to telemetry) and run `xcodebuild` iOS Simulator build + payload sanity test.
- [x] 8. Sync `specs/baseline/subpulse-mvp.md`, archive this change proposal, bump `MARKETING_VERSION` to `1.0.2`, and open PR to `Irvingwangjr/SubPulse` (ASC App Privacy label to be updated before submitting `v1.0.2`).
