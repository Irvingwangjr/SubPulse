import StoreKit
import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.requestReview) private var requestReview
    @Environment(StoreManager.self) private var storeManager
    @Query(sort: \SubscriptionItem.nextBillingDate) private var items: [SubscriptionItem]

    @AppStorage("baseCurrencyCode") private var baseCurrencyCode: String = Currency.systemDefault.rawValue
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding: Bool = false

    @State private var selectedTab: AppTab = .overview
    @State private var pageProgress: CGFloat = 0
    @State private var showingPaywall = false
    @State private var paywallSource = "unknown"
    @State private var showingOnboardingReplay = false
    #if DEBUG
    @State private var showingDebugSmartImport = false
    #endif

    private var baseCurrency: Currency {
        Currency.from(code: baseCurrencyCode)
    }

    private var hasUrgentTrial: Bool {
        items.contains { $0.isTrial && $0.daysUntilRenewal <= 3 }
    }

    private var tabAccent: Color {
        switch selectedTab {
        case .overview: return hasUrgentTrial ? Color(hex: "#F97316") : Color(hex: "#4F46E5")
        case .subscriptions: return Color(hex: "#2563EB")
        case .upcoming: return Color(hex: "#F97316")
        case .settings: return Color(hex: "#6366F1")
        }
    }

    private var tabSecondaryAccent: Color {
        switch selectedTab {
        case .overview: return Color(hex: "#EC4899")
        case .subscriptions: return Color(hex: "#8B5CF6")
        case .upcoming: return Color(hex: "#6366F1")
        case .settings: return Color(hex: "#0EA5E9")
        }
    }

    var body: some View {
        Group {
            if !hasCompletedOnboarding {
                OnboardingView(
                    baseCurrency: baseCurrency,
                    existingCount: items.count,
                    onComplete: {
                        withAnimation(AppMotion.bouncy) {
                            hasCompletedOnboarding = true
                        }
                    }
                )
                .environment(storeManager)
                .transition(.opacity.combined(with: .scale(scale: 1.03)))
            } else {
                mainAppContent
                    .transition(.opacity)
            }
        }
        .animation(AppMotion.gentle, value: hasCompletedOnboarding)
        #if DEBUG
        .task {
            configureScreenshotHarnessIfNeeded()
        }
        #endif
    }

    private func openPaywall(source: String) {
        paywallSource = source
        showingPaywall = true
    }

    private func tabScreenName(_ tab: AppTab) -> String {
        switch tab {
        case .overview: return "overview"
        case .subscriptions: return "subscriptions"
        case .upcoming: return "upcoming"
        case .settings: return "settings"
        }
    }

    private var mainAppContent: some View {
        ZStack(alignment: .bottom) {
            AmbientBackgroundView(
                accent: tabAccent,
                secondaryAccent: tabSecondaryAccent
            )
            .animation(.easeInOut(duration: 0.45), value: selectedTab)

            TabView(selection: $selectedTab) {
                OverviewView(
                    items: items,
                    baseCurrency: baseCurrency,
                    onShowPaywall: { openPaywall(source: "overview") },
                    onJumpToSubscriptions: {
                        withAnimation(AppMotion.bouncy) {
                            selectedTab = .subscriptions
                        }
                    }
                )
                .trackTabPageProgress(index: AppTab.overview.rawValue, in: "mainTabPager") {
                    pageProgress = $0
                }
                .tag(AppTab.overview)

                SubscriptionListView(
                    items: items,
                    baseCurrency: baseCurrency,
                    onShowPaywall: { openPaywall(source: "subscriptions") }
                )
                .trackTabPageProgress(index: AppTab.subscriptions.rawValue, in: "mainTabPager") {
                    pageProgress = $0
                }
                .tag(AppTab.subscriptions)

                UpcomingView(
                    items: items,
                    baseCurrency: baseCurrency
                )
                .trackTabPageProgress(index: AppTab.upcoming.rawValue, in: "mainTabPager") {
                    pageProgress = $0
                }
                .tag(AppTab.upcoming)

                SettingsView(
                    items: items,
                    baseCurrencyCode: $baseCurrencyCode,
                    onShowPaywall: { openPaywall(source: "settings") },
                    onReplayOnboarding: { showingOnboardingReplay = true }
                )
                .trackTabPageProgress(index: AppTab.settings.rawValue, in: "mainTabPager") {
                    pageProgress = $0
                }
                .tag(AppTab.settings)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .coordinateSpace(name: "mainTabPager")
            .ignoresSafeArea(.container, edges: .bottom)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear {
                SubDwellTracker.shared.switchRootTab(to: tabScreenName(selectedTab))
            }
            .onChange(of: selectedTab) { _, newTab in
                SubDwellTracker.shared.switchRootTab(to: tabScreenName(newTab))
                withAnimation(AppMotion.bouncy) {
                    pageProgress = CGFloat(newTab.rawValue)
                }
            }

            FloatingTabBar(selectedTab: $selectedTab, pageProgress: pageProgress)
                .zIndex(10)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .sheet(isPresented: $showingPaywall) {
            PaywallView(source: paywallSource)
                .environment(storeManager)
        }
        .fullScreenCover(isPresented: $showingOnboardingReplay) {
            OnboardingView(
                baseCurrency: baseCurrency,
                existingCount: items.count,
                onComplete: {
                    showingOnboardingReplay = false
                }
            )
            .environment(storeManager)
        }
        .task {
            await NotificationManager.shared.rescheduleAll(items)
        }
        #if DEBUG
        .sheet(isPresented: $showingDebugSmartImport) {
            SmartImportView(existingCount: items.count, onShowPaywall: { openPaywall(source: "smart_import") })
                .environment(storeManager)
        }
        #endif
        .onChange(of: items.count) { oldCount, newCount in
            guard hasCompletedOnboarding,
                  newCount > oldCount,
                  ReviewPrompter.consumeIfEligible(itemCount: newCount) else {
                return
            }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(1100))
                requestReview()
            }
        }
    }
    #if DEBUG
    @MainActor
    private func configureScreenshotHarnessIfNeeded() {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("-SCREENSHOT_MODE") else { return }
        hasCompletedOnboarding = true

        if let idx = args.firstIndex(of: "-SCREENSHOT_CURRENCY"), args.indices.contains(idx + 1) {
            baseCurrencyCode = args[idx + 1]
        }

        for existing in items {
            modelContext.delete(existing)
        }

        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let day: (Int) -> Date = { offset in
            cal.date(byAdding: .day, value: offset, to: today) ?? today
        }

        let isJP = baseCurrencyCode == "JPY"
        let isEU = baseCurrencyCode == "EUR"
        let isCN = baseCurrencyCode == "CNY"

        let demo: [SubscriptionItem] = [
            SubscriptionItem(
                name: "ChatGPT Plus",
                amount: 20.00,
                currency: .usd,
                billingCycle: .monthly,
                category: .aiTools,
                nextBillingDate: day(2),
                reminderDaysBefore: 3,
                isTrial: true,
                iconSymbol: "sparkles",
                colorHex: "#10A37F"
            ),
            SubscriptionItem(
                name: "Claude Pro",
                amount: 20.00,
                currency: .usd,
                billingCycle: .monthly,
                category: .aiTools,
                nextBillingDate: day(5),
                reminderDaysBefore: 3,
                isTrial: false,
                iconSymbol: "brain.head.profile",
                colorHex: "#D97757"
            ),
            SubscriptionItem(
                name: "Spotify Premium",
                amount: isJP ? 980 : (isEU ? 10.99 : (isCN ? 18 : 11.99)),
                currency: isJP ? .jpy : (isEU ? .eur : (isCN ? .cny : .usd)),
                billingCycle: .monthly,
                category: .music,
                nextBillingDate: day(8),
                reminderDaysBefore: 7,
                isTrial: false,
                iconSymbol: "music.note",
                colorHex: "#1DB954"
            ),
            SubscriptionItem(
                name: "Netflix Standard",
                amount: isJP ? 1590 : (isEU ? 13.99 : 15.49),
                currency: isJP ? .jpy : (isEU ? .eur : .usd),
                billingCycle: .monthly,
                category: .streaming,
                nextBillingDate: day(11),
                reminderDaysBefore: 7,
                isTrial: false,
                iconSymbol: "play.tv.fill",
                colorHex: "#E50914"
            ),
            SubscriptionItem(
                name: "iCloud+ 200GB",
                amount: isJP ? 450 : (isEU ? 2.99 : (isCN ? 21 : 2.99)),
                currency: isJP ? .jpy : (isEU ? .eur : (isCN ? .cny : .usd)),
                billingCycle: .monthly,
                category: .cloud,
                nextBillingDate: day(16),
                reminderDaysBefore: 1,
                isTrial: false,
                iconSymbol: "icloud.fill",
                colorHex: "#0A84FF"
            ),
            SubscriptionItem(
                name: "Adobe CC",
                amount: isEU ? 119.88 : 119.88,
                currency: isEU ? .eur : .usd,
                billingCycle: .yearly,
                category: .productivity,
                nextBillingDate: day(4),
                reminderDaysBefore: 7,
                isTrial: true,
                iconSymbol: "paintbrush.pointed.fill",
                colorHex: "#FF2D55"
            ),
        ]
        for item in demo {
            modelContext.insert(item)
        }
        try? modelContext.save()

        if let idx = args.firstIndex(of: "-SCREENSHOT_TAB"), args.indices.contains(idx + 1) {
            switch args[idx + 1] {
            case "overview": selectedTab = .overview
            case "subscriptions": selectedTab = .subscriptions
            case "upcoming": selectedTab = .upcoming
            case "settings": selectedTab = .settings
            case "import":
                selectedTab = .subscriptions
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    showingDebugSmartImport = true
                }
            default: break
            }
        }
    }
    #endif
}
