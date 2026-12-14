import Foundation
import QuartzCore
import SwiftUI
import UIKit

/// Zero-SDK, privacy-first anonymous product analytics & screen dwell tracker backed by PostHog HTTP Capture API.
/// - Strictly personless (`$process_person_profile: false`), zero PII, zero IDFA, zero subscription names/prices/notes.
/// - Automatically suppressed during XCTest and `-SCREENSHOT_MODE` / QA simulator runs.
enum SubTelemetry {
    private static let installIDKey = "subpulse.telemetry.anonymousInstallID"

    /// Blocked keys to guarantee personal subscription details, financial amounts, OCR text, or PII are never transmitted.
    static let forbiddenPropertyKeys: Set<String> = [
        "name", "service_name", "subscription_name", "title",
        "amount", "price", "cost", "total_spend", "monthly_spend",
        "notes", "note", "ocr_text", "raw_text", "clipboard",
        "email", "phone", "card", "account", "nickname", "user_id"
    ]

    static var isSuppressedForTesting: Bool {
        let env = ProcessInfo.processInfo.environment
        if env["XCTestConfigurationFilePath"] != nil { return true }
        let args = ProcessInfo.processInfo.arguments
        return args.contains("-SCREENSHOT_MODE") || args.contains("-qaResetState") || args.contains("-qaScreen")
    }

    static var releaseChannel: String {
        #if DEBUG
        return "debug"
        #else
        if Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" {
            return "testflight"
        }
        return "app_store"
        #endif
    }

    static var anonymousInstallID: String {
        let defaults = UserDefaults.standard
        if let existing = defaults.string(forKey: installIDKey), !existing.isEmpty {
            return existing
        }
        let generated = "anon-\(UUID().uuidString.lowercased())"
        defaults.set(generated, forKey: installIDKey)
        return generated
    }

    /// Clears the local anonymous install identifier (called on Delete All Local Data).
    static func resetAnonymousInstallID() {
        UserDefaults.standard.removeObject(forKey: installIDKey)
    }

    static func planKey(for productID: String) -> String {
        switch productID {
        case AppConfig.ProductID.proMonthly: return "monthly"
        case AppConfig.ProductID.proYearly: return "yearly"
        case AppConfig.ProductID.proLifetime: return "lifetime"
        default: return "unknown"
        }
    }

    static func countBucket(_ count: Int) -> String {
        switch count {
        case ...0: return "0"
        case 1...3: return "1-3"
        case 4...10: return "4-10"
        case 11...25: return "11-25"
        default: return "26+"
        }
    }

    static func scrubSensitive(_ text: String) -> String {
        let emailPattern = #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#
        let scrubbed = text.replacingOccurrences(
            of: emailPattern,
            with: "[redacted]",
            options: [.regularExpression, .caseInsensitive]
        )
        return String(scrubbed.prefix(120))
    }

    static func sanitizeProperties(_ raw: [String: Any]) -> [String: Any] {
        var clean: [String: Any] = [:]
        for (key, value) in raw {
            if forbiddenPropertyKeys.contains(key.lowercased()) { continue }
            if let str = value as? String {
                clean[key] = scrubSensitive(str)
            } else if let d = value as? Double {
                if d.isFinite { clean[key] = d }
            } else if let f = value as? Float {
                if f.isFinite { clean[key] = f }
            } else if value is Int || value is Bool {
                clean[key] = value
            }
        }
        return clean
    }

    /// Pure payload builder enforcing personless mode and zero PII.
    static func buildPayload(
        event: String,
        properties: [String: Any] = [:],
        distinctID: String = anonymousInstallID,
        apiKey: String = AppConfig.Telemetry.postHogAPIKey
    ) -> [String: Any] {
        var props = sanitizeProperties(properties)
        props["$process_person_profile"] = false
        props["$geoip_disable"] = true
        props["$ip"] = NSNull()
        props["$lib"] = "subpulse-swift-http"
        props["app"] = AppConfig.Telemetry.appSlug
        props["channel"] = releaseChannel
        props["app_version"] = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.2"
        props["build_number"] = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        props["locale"] = Locale.current.identifier
        props["os_version"] = ProcessInfo.processInfo.operatingSystemVersionString
        return [
            "api_key": apiKey,
            "event": event,
            "distinct_id": distinctID,
            "properties": props
        ]
    }

    static func track(_ event: String, properties: [String: Any] = [:]) {
        guard !isSuppressedForTesting else { return }
        let key = AppConfig.Telemetry.postHogAPIKey
        guard !key.isEmpty, let url = URL(string: "\(AppConfig.Telemetry.postHogHost)/i/v0/e/") else {
            return
        }

        let payload = buildPayload(event: event, properties: properties, apiKey: key)
        guard JSONSerialization.isValidJSONObject(payload),
              let body = try? JSONSerialization.data(withJSONObject: payload) else { return }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.httpBody = body
        req.timeoutInterval = 8
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        Task { @MainActor in
            var bgTaskID: UIBackgroundTaskIdentifier = .invalid
            bgTaskID = UIApplication.shared.beginBackgroundTask(withName: "SubTelemetry.track") {
                if bgTaskID != .invalid {
                    UIApplication.shared.endBackgroundTask(bgTaskID)
                    bgTaskID = .invalid
                }
            }
            let task = URLSession.shared.dataTask(with: req) { _, _, _ in
                Task { @MainActor in
                    if bgTaskID != .invalid {
                        UIApplication.shared.endBackgroundTask(bgTaskID)
                        bgTaskID = .invalid
                    }
                }
            }
            task.resume()
        }
    }
}

/// Monotonic screen dwell & foreground session duration tracker.
/// Automatically flushes active screen timers when the app enters background so lock-screen time is never counted.
@MainActor
final class SubDwellTracker {
    static let shared = SubDwellTracker()

    private struct ActiveScreen {
        let name: String
        var startedAt: CFTimeInterval
        var properties: [String: Any]
    }

    private var activeScreens: [String: ActiveScreen] = [:]
    private var currentRootTabScreen: String?
    private var sessionStartedAt: CFTimeInterval?
    private let minimumDwellSeconds: Double = 0.3
    private let maximumDwellSeconds: Double = 14_400.0

    func onAppForegrounded(now: CFTimeInterval = CACurrentMediaTime()) {
        guard sessionStartedAt == nil else {
            // Returning from transient .inactive (StoreKit sheet, PhotosPicker, Control Center) — preserve ongoing screen dwell.
            return
        }
        sessionStartedAt = now
        SubTelemetry.track("app_foregrounded")
        for key in activeScreens.keys {
            activeScreens[key]?.startedAt = now
        }
    }

    func onAppBackgrounded(now: CFTimeInterval = CACurrentMediaTime()) {
        for key in Array(activeScreens.keys) {
            if let entry = activeScreens[key] {
                emitDwellIfMeaningful(entry: entry, now: now, reason: "background")
                activeScreens[key]?.startedAt = now
            }
        }
        if let start = sessionStartedAt {
            let duration = clampDwell(now - start)
            sessionStartedAt = nil
            if duration >= minimumDwellSeconds {
                SubTelemetry.track("app_backgrounded", properties: [
                    "session_duration_sec": duration
                ])
            }
        }
    }

    func switchRootTab(to screenName: String, now: CFTimeInterval = CACurrentMediaTime()) {
        if let previous = currentRootTabScreen, previous != screenName {
            leaveScreen(previous, reason: "tab_switch", now: now)
            SubTelemetry.track("tab_switched", properties: [
                "from_tab": previous,
                "to_tab": screenName
            ])
        }
        currentRootTabScreen = screenName
        if activeScreens[screenName] == nil {
            enterScreen(screenName, now: now)
        }
    }

    func enterScreen(_ screenName: String, properties: [String: Any] = [:], now: CFTimeInterval = CACurrentMediaTime()) {
        guard activeScreens[screenName] == nil else { return }
        activeScreens[screenName] = ActiveScreen(name: screenName, startedAt: now, properties: properties)
        var eventProps = properties
        eventProps["screen"] = screenName
        SubTelemetry.track("screen_viewed", properties: eventProps)
    }

    @discardableResult
    func leaveScreen(_ screenName: String, reason: String = "disappear", now: CFTimeInterval = CACurrentMediaTime()) -> Double? {
        guard let entry = activeScreens.removeValue(forKey: screenName) else { return nil }
        return emitDwellIfMeaningful(entry: entry, now: now, reason: reason)
    }

    @discardableResult
    private func emitDwellIfMeaningful(entry: ActiveScreen, now: CFTimeInterval, reason: String) -> Double? {
        let duration = clampDwell(now - entry.startedAt)
        guard duration >= minimumDwellSeconds else { return nil }
        var props = entry.properties
        props["screen"] = entry.name
        props["duration_sec"] = duration
        props["exit_reason"] = reason
        SubTelemetry.track("screen_dwell", properties: props)
        return duration
    }

    func clampDwell(_ raw: Double) -> Double {
        let bounded = max(0, min(maximumDwellSeconds, raw))
        return (bounded * 10).rounded() / 10
    }
}

private struct SubScreenDwellModifier: ViewModifier {
    let screenName: String
    let properties: [String: Any]

    func body(content: Content) -> some View {
        content
            .onAppear {
                SubDwellTracker.shared.enterScreen(screenName, properties: properties)
            }
            .onDisappear {
                SubDwellTracker.shared.leaveScreen(screenName, reason: "disappear")
            }
    }
}

extension View {
    func trackSubScreenDwell(_ screenName: String, properties: [String: Any] = [:]) -> some View {
        modifier(SubScreenDwellModifier(screenName: screenName, properties: properties))
    }
}
