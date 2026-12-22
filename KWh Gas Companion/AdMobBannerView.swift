import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

#if canImport(GoogleMobileAds)
import GoogleMobileAds

public typealias AdBannerSize = AdSize
public enum AdBannerSizes {
    static let banner: AdBannerSize = AdSizeBanner
    static let mediumRectangle: AdBannerSize = AdSizeMediumRectangle
    static let fullBanner: AdBannerSize = AdSizeFullBanner

    /// Google's large anchored adaptive size: full width, 50-150 pt tall and
    /// never more than 20% of the screen height.
    @MainActor static func anchored(width: CGFloat) -> AdBannerSize {
        largeAnchoredAdaptiveBanner(width: width)
    }

    static func height(of size: AdBannerSize) -> CGFloat { cgSize(for: size).height }
}

struct AdMobBannerView: View {
    let adUnitID: String
    let adSize: AdBannerSize
    @Binding var loadState: BannerLoadState
    @ObservedObject private var consent = GoogleMobileAdsConsentManager.shared

    var body: some View {
        if AdsConfig.isConfigured && consent.isReadyForAdRequests {
            ZStack {
                if loadState != .loaded {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(.secondary.opacity(0.12))
                        .overlay {
                            HStack(spacing: 8) {
                                if loadState == .loading {
                                    ProgressView()
                                        .scaleEffect(0.75)
                                }
                                Text(loadState == .failed ? "Ad unavailable" : "Loading ad…")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                }

                BannerRepresentable(
                    adUnitID: adUnitID,
                    adSize: adSize,
                    loadState: $loadState
                )
                .opacity(loadState == .loaded ? 1 : 0.02)
                .allowsHitTesting(loadState == .loaded)
            }
        } else {
            EmptyView()
        }
    }
}

private struct BannerRepresentable: UIViewRepresentable {
    let adUnitID: String
    let adSize: AdBannerSize
    @Binding var loadState: BannerLoadState

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: adSize)
        context.coordinator.configure(
            banner,
            adUnitID: adUnitID,
            adSize: adSize,
            rootViewController: rootViewController()
        )
        return banner
    }

    func updateUIView(_ uiView: BannerView, context: Context) {
        context.coordinator.configure(
            uiView,
            adUnitID: adUnitID,
            adSize: adSize,
            rootViewController: rootViewController()
        )
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(loadState: $loadState)
    }

    private func rootViewController() -> UIViewController? {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return nil }
        return scene.windows.first { $0.isKeyWindow }?.rootViewController
    }

    final class Coordinator: NSObject, BannerViewDelegate {
        @Binding var loadState: BannerLoadState
        private var lastLoadedAdUnitID: String?
        private var lastLoadedSize: AdBannerSize?
        /// True while the banner is showing an ad, including during an auto-refresh.
        private var hasLoadedAd = false
        private var retryAttempt = 0
        private var retryTask: Task<Void, Never>?

        init(loadState: Binding<BannerLoadState>) {
            _loadState = loadState
        }

        func configure(
            _ banner: BannerView,
            adUnitID: String,
            adSize: AdBannerSize,
            rootViewController: UIViewController?
        ) {
            banner.delegate = self

            if banner.adUnitID != adUnitID {
                banner.adUnitID = adUnitID
            }

            if !isAdSizeEqualToSize(size1: banner.adSize, size2: adSize) {
                banner.adSize = adSize
            }

            banner.rootViewController = rootViewController

            let shouldLoad =
                rootViewController != nil &&
                (lastLoadedAdUnitID != adUnitID || lastLoadedSize.map { !isAdSizeEqualToSize(size1: $0, size2: adSize) } ?? true)

            guard shouldLoad else { return }

            retryTask?.cancel()
            retryAttempt = 0
            hasLoadedAd = false
            publish(.loading)
            lastLoadedAdUnitID = adUnitID
            lastLoadedSize = adSize
            banner.load(Request())
        }

        // GoogleMobileAds may invoke callbacks while SwiftUI updates this representable.
        // Deliver binding writes on the next main actor turn.
        private func publish(_ state: BannerLoadState) {
            Task { @MainActor [weak self] in
                self?.loadState = state
            }
        }

        func bannerViewDidReceiveAd(_ bannerView: BannerView) {
            hasLoadedAd = true
            retryAttempt = 0
            retryTask?.cancel()
            publish(.loaded)
        }

        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
            // No fill, a network blip or a not-yet-ready consent state all surface here, in any country.
            let code = (error as NSError).code
            print("Banner failed to load (code \(code), attempt \(retryAttempt + 1)): \(error.localizedDescription)")

            // A failed auto-refresh leaves the previous ad on screen, and the SDK refreshes again by itself.
            guard !hasLoadedAd else { return }

            // Keep lastLoadedAdUnitID and lastLoadedSize: clearing them made the view update that
            // follows `.failed` request another ad at once, which skipped the wait below.
            publish(.failed)
            retryAttempt += 1
            let delay = AdBannerRetryPolicy.delay(afterFailures: retryAttempt)
            retryTask?.cancel()
            retryTask = Task { @MainActor [weak bannerView] in
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled, let bannerView else { return }
                bannerView.load(Request())
            }
        }
    }
}

#else

public typealias AdBannerSize = Any
public enum AdBannerSizes {
    static let banner: AdBannerSize = 0
    static let mediumRectangle: AdBannerSize = 0
    static let fullBanner: AdBannerSize = 0
    @MainActor static func anchored(width: CGFloat) -> AdBannerSize { 0 }
    static func height(of size: AdBannerSize) -> CGFloat { 50 }
}

struct AdMobBannerView: View {
    let adUnitID: String
    let adSize: AdBannerSize
    @Binding var loadState: BannerLoadState
    var body: some View { EmptyView() }
}

#endif

enum BannerLoadState: Equatable, Sendable {
    case loading
    case loaded
    case failed
}

/// Seconds to wait before asking for another ad after consecutive failures:
/// 20, 40, 80, 160, then every 5 minutes for as long as the banner is on screen.
enum AdBannerRetryPolicy {
    static func delay(afterFailures failures: Int) -> Double {
        guard failures <= 4 else { return 300 }
        return 20 * Double(1 << max(0, failures - 1))
    }
}

enum AdsConfig {
    /// True when the app has an AdMob app ID and a banner unit to request.
    static var isConfigured: Bool {
        let appID = Bundle.main.object(forInfoDictionaryKey: "GADApplicationIdentifier") as? String
        return appID?.isEmpty == false && bannerAdUnitID.contains("ca-app-pub-")
    }

    /// Banner. Debug builds use Google's sample adaptive-banner unit so developer
    /// taps and impressions never hit the live unit, which AdMob policy forbids.
    #if DEBUG
    static let bannerAdUnitID = "ca-app-pub-3940256099942544/2435281174"
    #else
    static let bannerAdUnitID = "ca-app-pub-9917450718827221/8551932804"
    #endif
}
