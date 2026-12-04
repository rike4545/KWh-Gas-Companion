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

                    AdMobBannerView(adUnitID: AdsConfig.bannerAdUnitID, adSize: bannerSize)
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

@MainActor
private struct AdBannerOverlayCompactContent: View {
    @ObservedObject var adsStore: AdsEntitlementStore
    @Environment(\.appThemeBox) private var themeBox

    private var theme: any AppThemeSpec { themeBox.base }
    @State private var bannerWidth: CGFloat = 0

    /// Large adaptive banner: Google picks the height for this width, and the
    /// slot is exactly that tall so the ad is never cut off.
    private var bannerSize: AdBannerSize { AdBannerSizes.largeAnchored(width: bannerWidth) }

    var body: some View {
        if adsStore.hasRemovedAds {
            EmptyView()
        } else {
            VStack(spacing: 4) {
                // One quiet label; the banner itself is Google's creative and keeps its own AdChoices mark.
                Text("SPONSORED")
                    .font(.caption2.weight(.semibold))
                    .tracking(1.2)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Color.clear
                    .frame(height: bannerWidth > 0 ? AdBannerSizes.height(of: bannerSize) : 0)
                    .frame(maxWidth: .infinity)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { bannerWidth = $0 }
                    .overlay {
                        if bannerWidth > 0 {
                            AdMobBannerView(adUnitID: AdsConfig.bannerAdUnitID, adSize: bannerSize)
                                .frame(height: AdBannerSizes.height(of: bannerSize))
                        }
                    }
            }
            .task {
                await adsStore.load()
            }
        }
    }
}
