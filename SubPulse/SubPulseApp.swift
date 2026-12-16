import SwiftData
import SwiftUI

@main
struct SubPulseApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var storeManager = StoreManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(storeManager)
        }
        .modelContainer(for: SubscriptionItem.self)
        .onChange(of: scenePhase, initial: true) { _, newPhase in
            switch newPhase {
            case .active:
                SubDwellTracker.shared.onAppForegrounded()
            case .background:
                SubDwellTracker.shared.onAppBackgrounded()
            case .inactive:
                break
            @unknown default:
                break
            }
        }
    }
}
