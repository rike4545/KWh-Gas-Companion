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
    @State private var loadState: BannerLoadState = .loading

    private var theme: any AppThemeSpec { themeBox.base }

    var body: some View {
        if adsStore.hasRemovedAds {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Advertisement", systemImage: "megaphone.fill")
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
                        .frame(height: AdBannerSizes.height)

                    AdMobBannerView(adUnitID: AdsConfig.bannerAdUnitID, adSize: AdBannerSizes.banner, loadState: $loadState)
                        .frame(width: AdBannerSizes.width, height: AdBannerSizes.height)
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
                Text("ADVERTISEMENT")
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

    // A fixed 320x50 banner, centered. It stays in place after a failure so it
    // can keep retrying, and collapses to zero height while no ad is loaded.
    private var banner: some View {
        AdMobBannerView(
            adUnitID: AdsConfig.bannerAdUnitID,
            adSize: AdBannerSizes.banner,
            loadState: $loadState
        )
        .frame(width: AdBannerSizes.width, height: AdBannerSizes.height)
        .frame(maxWidth: .infinity)
        .frame(height: loadState == .failed ? 0 : AdBannerSizes.height)
        .clipped()
        .accessibilityHidden(loadState == .failed)
    }
}
