import SwiftUI

@MainActor
struct AdBannerCard: View {
    @ObservedObject var adsStore: AdsEntitlementStore
    @Environment(\.adsInlineEnabled) private var adsInlineEnabled
    @State private var refreshTick: Int = 0

    var body: some View {
        if adsInlineEnabled {
            AdBannerCardContent(adsStore: adsStore)
                .onReceive(adsStore.$refreshTick) { tick in
                    refreshTick = tick
                }
                .id(refreshTick)
        }
    }
}

@MainActor
struct AdBannerOverlayCard: View {
    @ObservedObject var adsStore: AdsEntitlementStore

    var body: some View {
        AdBannerOverlayCompactContent(adsStore: adsStore)
    }
}

@MainActor
private struct AdBannerCardContent: View {
    @ObservedObject var adsStore: AdsEntitlementStore
    @Environment(\.appThemeBox) private var themeBox
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var loadState: BannerLoadState = .loading

    private var theme: any AppThemeSpec { themeBox.base }
    private var bannerHeight: CGFloat { horizontalSizeClass == .regular ? 60 : 250 }
    private var bannerSize: AdBannerSize {
        horizontalSizeClass == .regular ? AdBannerSizes.fullBanner : AdBannerSizes.mediumRectangle
    }

    var body: some View {
        if adsStore.hasRemovedAds {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Sponsored", systemImage: "megaphone.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.accent)
                    Spacer()
                    Text("Ad-supported")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(theme.pillTint.opacity(0.2))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(theme.separator.opacity(0.6), lineWidth: 1)
                        )
                        .frame(height: bannerHeight)

                    AdMobBannerView(adUnitID: AdsConfig.bannerAdUnitID, adSize: bannerSize, loadState: $loadState)
                        .frame(height: bannerHeight)
                        .frame(maxWidth: .infinity)
                }
            }
            .themedCard()
            .task {
                await adsStore.load()
            }
        }
    }
}

/// The ad dock at the bottom of Home. It is hidden until an ad may be requested,
/// and shrinks to its header row when no ad is available.
@MainActor
private struct AdBannerOverlayCompactContent: View {
    @ObservedObject var adsStore: AdsEntitlementStore
    @ObservedObject private var consent = GoogleMobileAdsConsentManager.shared
    @Environment(\.appThemeBox) private var themeBox
    @State private var loadState: BannerLoadState = .loading
    @State private var availableWidth: CGFloat = 0

    private var theme: any AppThemeSpec { themeBox.base }

    var body: some View {
        if !adsStore.hasRemovedAds && AdsConfig.isConfigured && consent.isReadyForAdRequests {
            VStack(spacing: 0) {
                Divider()
                    .opacity(0.3)
                header
                    .padding(.horizontal, 12)
                banner
                    .padding(.bottom, loadState == .failed ? 0 : 6)
            }
            .background(theme.cardBackground)
            .task {
                await adsStore.load()
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            // One quiet label; the banner itself is Google's creative and keeps its own AdChoices mark.
            if loadState == .failed {
                Text("Ads help fund this app")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("SPONSORED")
                    .font(.caption2.weight(.semibold))
                    .tracking(1.2)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            Button {
                AdSupportCenter.shared.presentRemoveAds()
            } label: {
                Text("Remove Ads")
                    .font(.caption.weight(.semibold))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityHint("Shows the option to remove ads")
        }
    }

    // The ad sits in an overlay so its fixed width can't hold the dock at the
    // old width when the device rotates. It stays in place after a failure so
    // it can keep retrying.
    private var banner: some View {
        let adSize = AdBannerSizes.anchored(width: max(availableWidth, 320))
        let adHeight = AdBannerSizes.height(of: adSize)

        return Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: loadState == .failed ? 0 : adHeight)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width.rounded(.down)
            } action: { width in
                availableWidth = width
            }
            .overlay(alignment: .top) {
                if availableWidth > 0 {
                    AdMobBannerView(
                        adUnitID: AdsConfig.bannerAdUnitID,
                        adSize: adSize,
                        loadState: $loadState
                    )
                    .frame(width: max(availableWidth, 320), height: adHeight)
                }
            }
            .clipped()
            .accessibilityHidden(loadState == .failed)
    }
}
