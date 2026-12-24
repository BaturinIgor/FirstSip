import Foundation
import Observation
import StoreKit

/// What Plus is and what it costs. The free part is the whole daily routine; Plus is the long view.
enum Plus {
    enum Plan: CaseIterable { case yearly, monthly, lifetime

        var productID: String {
            switch self {
            case .yearly: return "com.morgentakt.app.plus.yearly"
            case .monthly: return "com.morgentakt.app.plus.monthly"
            case .lifetime: return "com.morgentakt.app.plus.lifetime"
            }
        }
    }

    static let productIDs = Plan.allCases.map(\.productID)
}

/// Loads the Plus products and knows whether the user has Plus. StoreKit 2, no server.
@MainActor
@Observable
final class PlusStore {
    static let shared = PlusStore()

    private(set) var products: [Product] = []
    private(set) var isPlus = false
    private(set) var loadFailed = false
    /// Whether this Apple ID can still get the free trial.
    private(set) var trialEligible = false
    @ObservationIgnored private var updates: Task<Void, Never>?

    init() {
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let t) = result { await t.finish() }
                await self?.refresh()
            }
        }
    }

    func product(for plan: Plus.Plan) -> Product? { products.first { $0.id == plan.productID } }

    func load() async {
        do {
            products = try await Product.products(for: Plus.productIDs)
            loadFailed = products.isEmpty
            if let sub = product(for: .yearly)?.subscription { trialEligible = await sub.isEligibleForIntroOffer }
        } catch {
            loadFailed = true
        }
        await refresh()
    }

    func refresh() async {
        // Screenshots and tests can show the Plus screens without a purchase.
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "plus"), Demo.state != nil { isPlus = true; return }
        #endif
        var active = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, Plus.productIDs.contains(t.productID), t.revocationDate == nil { active = true }
        }
        isPlus = active
    }

    enum Outcome { case bought, cancelled, pending, failed }

    func buy(_ product: Product) async -> Outcome {
        guard let result = try? await product.purchase() else { return .failed }
        switch result {
        case .success(.verified(let t)):
            await t.finish()
            await refresh()
            return isPlus ? .bought : .failed
        case .success: return .failed
        case .pending: return .pending
        case .userCancelled: return .cancelled
        @unknown default: return .failed
        }
    }

    func restore() async {
        try? await AppStore.sync()
        await refresh()
    }
}
