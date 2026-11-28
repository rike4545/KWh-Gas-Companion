import SwiftUI

/// Connects the ad-support prompts (decline offer and 30-day reminder) to the
/// existing Remove Ads purchase in `AdsEntitlementStore`.
@MainActor
private struct EntitlementAdSupportPrompts: ViewModifier {
    @ObservedObject private var store = AdsEntitlementStore.shared

    func body(content: Content) -> some View {
        content.adSupportPrompts(
            isAdFree: store.hasRemovedAds,
            price: store.product?.displayPrice,
            isPurchasing: store.purchaseInFlight,
            purchase: { await store.purchaseRemoveAds() },
            restore: { await store.restore() }
        )
    }
}

@MainActor
extension View {
    func entitlementAdSupportPrompts() -> some View {
        modifier(EntitlementAdSupportPrompts())
    }
}
