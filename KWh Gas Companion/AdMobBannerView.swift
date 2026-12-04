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

    /// Google's large anchored adaptive banner for this width.
    static func largeAnchored(width: CGFloat) -> AdBannerSize {
        largeAnchoredAdaptiveBanner(width: max(width, 1))
    }

    static func height(of size: AdBannerSize) -> CGFloat {
        size.size.height
    }
}

struct AdMobBannerView: View {
    let adUnitID: String
    let adSize: AdBannerSize
    @State private var loadState: BannerLoadState = .loading
    @ObservedObject private var consent = GoogleMobileAdsConsentManager.shared

    var body: some View {
        if isConfigured {
            ZStack {
                if loadState != .loaded {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(.secondary.opacity(0.12))
                        .overlay {
                            HStack(spacing: 8) {
                                ProgressView()
                                    .scaleEffect(0.75)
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
            }
        } else {
            EmptyView()
        }
    }

    private var isConfigured: Bool {
        guard adUnitID.contains("ca-app-pub-") else { return false }
        let appId = Bundle.main.object(forInfoDictionaryKey: "GADApplicationIdentifier") as? String
        return (appId?.isEmpty == false) && consent.canRequestAds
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
        private var retryAttempt = 0
        private var retryTask: Task<Void, Never>?
        private static let maxRetries = 4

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
            retryAttempt = 0
            retryTask?.cancel()
            publish(.loaded)
        }

        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
            publish(.failed)
            lastLoadedAdUnitID = nil
            lastLoadedSize = nil

            // No fill, a network blip or a not-yet-ready consent state all surface here, in any country.
            // Without a retry the banner stayed on "Ad unavailable" until the view was rebuilt.
            let code = (error as NSError).code
            print("Banner failed to load (code \(code), attempt \(retryAttempt + 1)): \(error.localizedDescription)")
            guard retryAttempt < Self.maxRetries else { return }
            retryAttempt += 1
            let delay = 20.0 * Double(1 << (retryAttempt - 1))   // 20s, 40s, 80s, 160s
            retryTask?.cancel()
            retryTask = Task { @MainActor [weak bannerView] in
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled, let bannerView else { return }
                bannerView.load(Request())
            }
        }
    }
}

private enum BannerLoadState: Equatable, Sendable {
    case loading
    case loaded
    case failed
}

#else

public typealias AdBannerSize = Any
public enum AdBannerSizes {
    static let banner: AdBannerSize = 0
    static let mediumRectangle: AdBannerSize = 0
    static let fullBanner: AdBannerSize = 0
    static func largeAnchored(width: CGFloat) -> AdBannerSize { 0 }
    static func height(of size: AdBannerSize) -> CGFloat { 0 }
}

struct AdMobBannerView: View {
    let adUnitID: String
    let adSize: AdBannerSize
    var body: some View { EmptyView() }
}

#endif

enum AdsConfig {
    /// Banner. Debug builds use Google's sample adaptive-banner unit so developer
    /// taps and impressions never hit the live unit, which AdMob policy forbids.
    #if DEBUG
    static let bannerAdUnitID = "ca-app-pub-3940256099942544/2435281174"
    #else
    static let bannerAdUnitID = "ca-app-pub-9917450718827221/8551932804"
    #endif

    /// NativeB3 (native advanced). Debug builds use Google's sample native unit so developer
    /// taps and impressions never hit the live unit, which AdMob policy forbids.
    #if DEBUG
    static let nativeAdUnitID = "ca-app-pub-3940256099942544/3986624511"
    #else
    static let nativeAdUnitID = "ca-app-pub-9917450718827221/2318933699"
    #endif
}
