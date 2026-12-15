import SwiftUI
import StoreKit

/// In-app purchases (StoreKit 2). Everything is a one-time purchase: each pack, or Arqam Plus
/// for everything. What the user owns is written into the shared settings so the keyboard can
/// use it; nothing else leaves the iPhone.
///
/// Product IDs to create in App Store Connect (type: Non-Consumable):
///   com.elyas.arqam.plus
///   com.elyas.arqam.pack.<id>  for every id in Premium.allPackIDs
@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published private(set) var products: [String: Product] = [:]
    /// Pack ids the user bought (and "plus").
    @Published private(set) var purchased: Set<String> = []
    /// True once the App Store has answered, so an empty list really means "nothing bought".
    @Published private(set) var ready = false
    /// TestFlight (and other sandbox) builds: testers may unlock everything for free.
    @Published private(set) var isBeta = false
    @Published private(set) var busy = false
    @Published var message: String?

    private var updates: Task<Void, Never>?

    static func productID(_ pack: String) -> String {
        pack == Premium.plusID ? "com.elyas.arqam.plus" : "com.elyas.arqam.pack.\(pack)"
    }

    static func packID(forProduct id: String) -> String? {
        if id == "com.elyas.arqam.plus" { return Premium.plusID }
        let prefix = "com.elyas.arqam.pack."
        return id.hasPrefix(prefix) ? String(id.dropFirst(prefix.count)) : nil
    }

    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                if case .verified(let t) = result { await t.finish() }
                await self?.refresh()
            }
        }
        Task {
            await detectBeta()
            await loadProducts()
            await refresh()
        }
    }

    func loadProducts() async {
        let ids = ([Premium.plusID] + Premium.allPackIDs).map(Self.productID)
        if let list = try? await Product.products(for: ids) {
            products = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
        }
    }

    func refresh() async {
        var owned = Set<String>()
        for await result in StoreKit.Transaction.currentEntitlements {
            if case .verified(let t) = result, t.revocationDate == nil, let pack = Self.packID(forProduct: t.productID) {
                owned.insert(pack)
            }
        }
        purchased = owned
        ready = true
    }

    /// The App Store price in the user's own currency and format (from their App Store country),
    /// or "…" until it has loaded.
    func price(_ pack: String, fallback: String = "") -> String {
        products[Self.productID(pack)]?.displayPrice ?? "…"
    }

    var plusPrice: String { price(Premium.plusID) }

    @discardableResult
    func buy(_ pack: String) async -> Bool {
        guard let product = products[Self.productID(pack)] else {
            await loadProducts()
            guard products[Self.productID(pack)] != nil else {
                message = loc("Purchases are not available yet. Please try again later.")
                return false
            }
            return await buy(pack)
        }
        busy = true
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                if case .verified(let t) = verification {
                    await t.finish()
                    await refresh()
                    return true
                }
                return false
            default:
                return false
            }
        } catch {
            message = error.localizedDescription
            return false
        }
    }

    func restore() async {
        busy = true
        defer { busy = false }
        try? await AppStore.sync()
        await refresh()
    }

    private func detectBeta() async {
        if let result = try? await AppTransaction.shared, case .verified(let t) = result {
            isBeta = t.environment == .sandbox
        }
    }
}
