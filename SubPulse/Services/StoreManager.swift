import Foundation
import Observation
import StoreKit

@MainActor
@Observable
final class StoreManager {
    private(set) var products: [Product] = []
    private(set) var purchasedProductIDs: Set<String> = []
    private(set) var isLoadingProducts = false
    private(set) var isPurchasing = false
    var errorMessage: String?

    // Not UI state: keep it out of Observation tracking so it stays a plain stored
    // property that the nonisolated `deinit` is allowed to cancel.
    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    var isPro: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-SCREENSHOT_MODE") { return true }
        #endif
        return !purchasedProductIDs.isEmpty
    }

    var isLifetimePro: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-SCREENSHOT_MODE") { return true }
        #endif
        return purchasedProductIDs.contains(AppConfig.ProductID.proLifetime)
    }

    var hasActiveSubscription: Bool {
        purchasedProductIDs.contains(AppConfig.ProductID.proMonthly) ||
        purchasedProductIDs.contains(AppConfig.ProductID.proYearly)
    }

    var monthlyProduct: Product? {
        products.first { $0.id == AppConfig.ProductID.proMonthly }
    }

    var yearlyProduct: Product? {
        products.first { $0.id == AppConfig.ProductID.proYearly }
    }

    var lifetimeProduct: Product? {
        products.first { $0.id == AppConfig.ProductID.proLifetime }
    }

    init() {
        updatesTask = Task { [weak self] in
            await self?.observeTransactionUpdates()
        }
        Task { [weak self] in
            await self?.loadProducts()
            await self?.refreshEntitlements()
        }
    }

    deinit {
        updatesTask?.cancel()
    }

    func loadProducts() async {
        guard !isLoadingProducts else { return }
        isLoadingProducts = true
        defer { isLoadingProducts = false }

        do {
            let storeProducts = try await Product.products(for: AppConfig.ProductID.all)
            products = storeProducts.sorted { $0.price < $1.price }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func purchase(_ product: Product) async -> Bool {
        isPurchasing = true
        errorMessage = nil
        defer { isPurchasing = false }

        let plan = SubTelemetry.planKey(for: product.id)
        SubTelemetry.track("purchase_started", properties: ["plan": plan])

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                let transaction = try checkVerified(verification)
                await transaction.finish()
                await refreshEntitlements()
                SubTelemetry.track("purchase_completed", properties: ["plan": plan])
                return true
            case .userCancelled:
                SubTelemetry.track("purchase_cancelled", properties: ["plan": plan])
                return false
            case .pending:
                SubTelemetry.track("purchase_pending", properties: ["plan": plan])
                errorMessage = NSLocalizedString("store.pending", comment: "")
                return false
            @unknown default:
                return false
            }
        } catch {
            let nsError = error as NSError
            SubTelemetry.track("purchase_failed", properties: [
                "plan": plan,
                "error_domain": nsError.domain,
                "error_code": nsError.code
            ])
            errorMessage = error.localizedDescription
            return false
        }
    }

    func restorePurchases() async -> Bool {
        isPurchasing = true
        errorMessage = nil
        defer { isPurchasing = false }

        do {
            try await AppStore.sync()
            await refreshEntitlements()
            SubTelemetry.track("restore_completed", properties: ["restored_pro": isPro])
            return isPro
        } catch {
            let nsError = error as NSError
            SubTelemetry.track("restore_failed", properties: [
                "error_domain": nsError.domain,
                "error_code": nsError.code
            ])
            errorMessage = error.localizedDescription
            return false
        }
    }

    func refreshEntitlements() async {
        var activeIDs: Set<String> = []
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.revocationDate == nil,
               AppConfig.ProductID.all.contains(transaction.productID) {
                activeIDs.insert(transaction.productID)
            }
        }
        purchasedProductIDs = activeIDs
    }

    private func observeTransactionUpdates() async {
        for await result in Transaction.updates {
            if case .verified(let transaction) = result {
                await transaction.finish()
                await refreshEntitlements()
            }
        }
    }

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified(_, let error):
            throw error
        case .verified(let safe):
            return safe
        }
    }
}
