import Observation
import StoreKit

/// Humanome Pro: bought here through the App Store, or held by an account that has it on humanome.co.
@MainActor
@Observable
final class Pro {
    static let monthly = "co.humanome.app.pro.monthly"
    static let yearly = "co.humanome.app.pro.yearly"

    private(set) var products: [Product] = []
    private(set) var loadFailed = false
    /// Pro bought on this Apple account.
    private(set) var store = false
    private(set) var storePlan: String?
    private(set) var storeEnds: Date?
    private(set) var renews = true
    /// Pro of the signed-in Humanome account.
    var web = false
    private(set) var buying: String?

    var isOn: Bool { store || web }

    @ObservationIgnored private var updates: Task<Void, Never>?
    /// The last purchase the service was told about, so it is told once each launch and at each change.
    @ObservationIgnored private var claimed: String?
    /// The service now counts this purchase: the tutor's allowance has changed.
    @ObservationIgnored var onClaimed: () async -> Void = {}

    var month: Product? { products.first { $0.id == Self.monthly } }
    var year: Product? { products.first { $0.id == Self.yearly } }

    func start() async {
        if updates == nil {
            updates = Task { [weak self] in
                for await result in Transaction.updates {
                    if case .verified(let t) = result { await t.finish() }
                    await self?.refresh()
                }
            }
        }
        async let plans: Void = load()
        await refresh()
        await plans
    }

    func load() async {
        do {
            products = try await Product.products(for: [Self.monthly, Self.yearly])
            loadFailed = products.isEmpty
        } catch {
            loadFailed = products.isEmpty
        }
    }

    /// What this Apple account holds now.
    func refresh() async {
        var on = false, receipt: String?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result, [Self.monthly, Self.yearly].contains(t.productID), t.revocationDate == nil else { continue }
            on = true
            storePlan = t.productID
            storeEnds = t.expirationDate
            if case .verified(let info) = await t.subscriptionStatus?.renewalInfo { renews = info.willAutoRenew }
            receipt = result.jwsRepresentation
        }
        store = on
        if !on { storePlan = nil; storeEnds = nil }
        // Pro is open here already: telling the service must not wait on a slow connection.
        if let receipt { Task { await claim(receipt) } }
    }

    /// Hands Apple's signed receipt to the service, so the tutor answers under Pro. The service checks Apple's signature.
    private func claim(_ jws: String) async {
        guard claimed != jws else { return }
        // Only the service's own word counts: a page answered in the route's place is a 200 too, and says nothing of Pro.
        guard let (_, data) = try? await Site.send("POST", "/api/app-store/claim", body: ["transaction": jws]),
              let answer = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], answer["active"] as? Bool == true else { return }
        claimed = jws
        await onClaimed()
    }

    enum Outcome { case done, waiting, cancelled, failed }

    /// Buys a plan. The screen hands over its own purchase action, so Apple's payment sheet opens on that screen.
    func buy(_ product: Product, with purchase: ((Product) async throws -> Product.PurchaseResult)? = nil) async -> Outcome {
        buying = product.id
        defer { buying = nil }
        do {
            let bought = if let purchase { try await purchase(product) } else { try await product.purchase() }
            switch bought {
            case .success(let result):
                guard case .verified(let t) = result else { return .failed }
                await t.finish()
                await refresh()
                return .done
            case .pending: return .waiting
            case .userCancelled: return .cancelled
            @unknown default: return .failed
            }
        } catch {
            return .failed
        }
    }

    func restore() async -> Bool {
        try? await AppStore.sync()
        await refresh()
        return store
    }
}
