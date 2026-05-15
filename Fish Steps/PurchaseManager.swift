import Combine
import RevenueCat
import SwiftUI

class PurchaseManager: ObservableObject {
    static let shared = PurchaseManager()

    static let rescueProductId = "com.fishsteps.rescue_tank"

    @Published var isLoading = false
    @Published var purchaseError: String? = nil

    private init() {}

    // MARK: - Pack Purchase

    /// Initiates the purchase for a shop pack. Returns true on success.
    @MainActor
    func purchasePack(packId: String) async -> Bool {
        guard let pack = AquariumPack.all.first(where: { $0.id == packId }) else {
            purchaseError = "Unknown pack."
            return false
        }
        let productId = "com.fishsteps.\(packId)"
        let success = await purchase(productId: productId)
        if success {
            AnalyticsManager.packPurchased(packId: packId)
            for itemId in pack.itemIds {
                InventoryManager.shared.unlockItem(id: itemId)
            }
        }
        return success
    }

    // MARK: - Rescue Purchase

    /// Initiates the $0.99 rescue purchase. Returns true on success.
    @MainActor
    func purchaseRescue() async -> Bool {
        let success = await purchase(productId: Self.rescueProductId)
        if success { AnalyticsManager.rescuePurchased() }
        return success
    }

    // MARK: - Restore

    /// Restores purchases and returns the number of packs successfully restored.
    @MainActor
    @discardableResult
    func restorePurchases() async -> Int {
        isLoading = true
        purchaseError = nil
        defer { isLoading = false }

        do {
            let customerInfo = try await Purchases.shared.restorePurchases()
            return syncPurchases(from: customerInfo)
        } catch {
            purchaseError = "Restore failed: \(error.localizedDescription)"
            return 0
        }
    }

    // MARK: - Sync (called on launch and after restore)

    /// Unlocks items for any purchased packs found in customerInfo.
    /// Returns the number of packs restored.
    @discardableResult
    func syncPurchases(from customerInfo: CustomerInfo) -> Int {
        let purchasedIds = Set(customerInfo.nonSubscriptions.map { $0.productIdentifier })
        var restoredCount = 0
        for pack in AquariumPack.all {
            if purchasedIds.contains("com.fishsteps.\(pack.id)") {
                restoredCount += 1
                for itemId in pack.itemIds {
                    InventoryManager.shared.unlockItem(id: itemId)
                }
            }
        }
        return restoredCount
    }

    // MARK: - Private

    @MainActor
    private func purchase(productId: String) async -> Bool {
        isLoading = true
        purchaseError = nil
        defer { isLoading = false }

        do {
            let products = try await Purchases.shared.products([productId])
            guard let product = products.first else {
                purchaseError = "Product not available."
                return false
            }
            let (_, _, userCancelled) = try await Purchases.shared.purchase(product: product)
            if userCancelled { return false }
            return true
        } catch {
            purchaseError = "Purchase failed: \(error.localizedDescription)"
            return false
        }
    }
}
