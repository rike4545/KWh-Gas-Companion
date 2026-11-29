import SwiftUI

#if canImport(GoogleMobileAds)
import GoogleMobileAds
import UIKit

// MARK: - Card

/// Native advanced ad shown as a themed card. Renders nothing until an ad has loaded, so a
/// failed or empty load never leaves a blank gap. Shown only when ads have not been removed and
/// consent allows requesting ads.
@MainActor
struct NativeAdCard: View {
    @ObservedObject var adsStore: AdsEntitlementStore
    @Environment(\.appThemeBox) private var themeBox
    @Environment(\.brandTheme) private var brandTheme
    @ObservedObject private var consent = GoogleMobileAdsConsentManager.shared
    @StateObject private var model = NativeAdLoaderModel()

    private var theme: any AppThemeSpec { themeBox.base }

    /// The ad is drawn with the active theme's colors so it sits in the feed like the cards around it.
    private var palette: NativeAdPalette {
        NativeAdPalette(
            primary: UIColor(brandTheme.tokens.textPrimary),
            secondary: UIColor(brandTheme.tokens.textSecondary),
            accent: UIColor(theme.accent),
            onAccent: UIColor(theme.onAccent),
            corner: theme.corner
        )
    }
    // Not gated on `adsInlineEnabled`: MainTabView turns that off app-wide to retire the inline banner
    // cards in favour of the bottom overlay banner, which would keep this card from ever showing.
    private var shouldLoad: Bool { !adsStore.hasRemovedAds && consent.canRequestAds }

    var body: some View {
        ZStack {
            // A real, zero-height view, so `.task(id:)` below always runs. An empty
            // Group is no view at all: when consent finished after the dashboard
            // appeared, the load never started and the card never showed.
            Color.clear.frame(height: 0)
            if shouldLoad, let ad = model.nativeAd {
                // Same small section label as "This month" and "Quick actions"; the ad itself also carries
                // the "Ad" badge, so it stays clearly marked as advertising.
                VStack(alignment: .leading, spacing: 8) {
                    TeslaSectionLabel("Sponsored")
                    NativeAdRepresentable(nativeAd: ad, palette: palette)
                        .themedCard()
                }
            }
        }
        .task(id: shouldLoad) {
            if shouldLoad {
                model.loadIfNeeded(adUnitID: AdsConfig.nativeAdUnitID, rootViewController: Self.rootViewController())
            }
        }
    }

    private static func rootViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive } as? UIWindowScene
            ?? UIApplication.shared.connectedScenes.first as? UIWindowScene
        return scene?.windows.first { $0.isKeyWindow }?.rootViewController
    }
}

// MARK: - Loader

/// Deliberately not `@MainActor`: the SDK's delegate protocols are nonisolated, and it delivers every
/// callback on the main thread. UIKit lookups happen in the (main-actor) card and are passed in.
final class NativeAdLoaderModel: NSObject, ObservableObject, NativeAdLoaderDelegate, NativeAdDelegate {
    @Published private(set) var nativeAd: NativeAd?

    private var adLoader: AdLoader?
    private var isLoading = false
    private var retryAttempt = 0
    private var retryTask: Task<Void, Never>?
    private weak var rootViewController: UIViewController?
    private static let maxRetries = 3

    func loadIfNeeded(adUnitID: String, rootViewController root: UIViewController?) {
        guard nativeAd == nil, !isLoading, adUnitID.contains("ca-app-pub-") else { return }
        guard let root else { return }
        rootViewController = root
        isLoading = true
        let loader = AdLoader(adUnitID: adUnitID, rootViewController: root, adTypes: [.native], options: nil)
        loader.delegate = self
        adLoader = loader
        loader.load(Request())
    }

    // MARK: NativeAdLoaderDelegate

    func adLoader(_ adLoader: AdLoader, didReceive nativeAd: NativeAd) {
        isLoading = false
        retryAttempt = 0
        nativeAd.delegate = self
        self.nativeAd = nativeAd
    }

    func adLoader(_ adLoader: AdLoader, didFailToReceiveAdWithError error: Error) {
        isLoading = false
        // New ad units can take up to an hour to fill; back off instead of hammering the request.
        print("Native ad failed to load (code \((error as NSError).code), attempt \(retryAttempt + 1)): \(error.localizedDescription)")
        guard retryAttempt < Self.maxRetries else { return }
        retryAttempt += 1
        let delay = 30.0 * Double(1 << (retryAttempt - 1))   // 30s, 60s, 120s
        retryTask?.cancel()
        retryTask = Task { @MainActor [weak self] in   // AdLoader.load must run on the main thread
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            guard let self else { return }
            self.loadIfNeeded(adUnitID: AdsConfig.nativeAdUnitID, rootViewController: self.rootViewController)
        }
    }
}

// MARK: - SwiftUI bridge

/// Colors and corner radius the native ad is drawn with, taken from the active theme.
struct NativeAdPalette {
    let primary: UIColor
    let secondary: UIColor
    let accent: UIColor
    let onAccent: UIColor
    let corner: CGFloat
}

private struct NativeAdRepresentable: UIViewRepresentable {
    let nativeAd: NativeAd
    let palette: NativeAdPalette

    func makeUIView(context: Context) -> NativeAdCardUIView {
        let view = NativeAdCardUIView()
        view.apply(palette)
        view.configure(with: nativeAd)
        return view
    }

    func updateUIView(_ uiView: NativeAdCardUIView, context: Context) {
        uiView.apply(palette)
        uiView.configure(with: nativeAd)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: NativeAdCardUIView, context: Context) -> CGSize? {
        let width = proposal.width ?? 340
        let fitted = uiView.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        return CGSize(width: width, height: fitted.height)
    }
}

// MARK: - Native ad view

/// Registers every asset view with the SDK so impressions, clicks and the AdChoices overlay work.
/// Shows the required "Ad" attribution, headline, media and call to action.
final class NativeAdCardUIView: NativeAdView {
    private let adBadge = PaddedLabel()
    private let iconImageView = UIImageView()
    private let headlineLabel = UILabel()
    private let advertiserLabel = UILabel()
    private let bodyLabel = UILabel()
    private let mediaContainer = MediaView()
    private let ctaButton = UIButton(type: .system)
    private var mediaAspect: NSLayoutConstraint?
    private weak var configuredAd: NativeAd?

    override init(frame: CGRect) {
        super.init(frame: frame)
        build()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        build()
    }

    private func build() {
        adBadge.text = "Ad"
        adBadge.font = .preferredFont(forTextStyle: .caption2).bold()
        // A quiet outlined "Ad" tag, colored by `apply(_:)`. It stays clearly visible, as ad attribution must.
        adBadge.backgroundColor = .clear
        adBadge.layer.cornerRadius = 4
        adBadge.layer.borderWidth = 1
        adBadge.layer.masksToBounds = true
        adBadge.setContentHuggingPriority(.required, for: .horizontal)

        iconImageView.contentMode = .scaleAspectFill
        iconImageView.layer.cornerRadius = 10
        iconImageView.clipsToBounds = true
        iconImageView.widthAnchor.constraint(equalToConstant: 44).isActive = true
        iconImageView.heightAnchor.constraint(equalToConstant: 44).isActive = true

        headlineLabel.font = .preferredFont(forTextStyle: .headline)
        headlineLabel.textColor = .label
        headlineLabel.numberOfLines = 2

        advertiserLabel.font = .preferredFont(forTextStyle: .caption1)
        advertiserLabel.textColor = .secondaryLabel

        bodyLabel.font = .preferredFont(forTextStyle: .subheadline)
        bodyLabel.textColor = .secondaryLabel
        bodyLabel.numberOfLines = 3

        // Fit, not fill: with the height cap below, filling would crop the creative.
        mediaContainer.contentMode = .scaleAspectFit
        mediaContainer.clipsToBounds = true
        // Caps the media so a square creative can't push the other assets outside
        // the ad view, which AdMob's native ad validator flags as an integration error.
        mediaContainer.heightAnchor.constraint(lessThanOrEqualToConstant: 220).isActive = true
        mediaContainer.layer.cornerRadius = 10

        var config = UIButton.Configuration.filled()
        config.cornerStyle = .capsule
        config.buttonSize = .medium
        ctaButton.configuration = config
        ctaButton.isUserInteractionEnabled = false   // the SDK handles the tap on the whole ad

        let titleStack = UIStackView(arrangedSubviews: [headlineLabel, advertiserLabel])
        titleStack.axis = .vertical
        titleStack.spacing = 2

        let header = UIStackView(arrangedSubviews: [iconImageView, titleStack, UIView(), adBadge])
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 10

        let stack = UIStackView(arrangedSubviews: [header, mediaContainer, bodyLabel, ctaButton])
        stack.axis = .vertical
        stack.spacing = 10
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])

        headlineView = headlineLabel
        iconView = iconImageView
        advertiserView = advertiserLabel
        bodyView = bodyLabel
        callToActionView = ctaButton
        mediaView = mediaContainer
    }

    /// Draws the ad in the active theme's colors. Safe to call on every SwiftUI update.
    func apply(_ palette: NativeAdPalette) {
        headlineLabel.textColor = palette.primary
        advertiserLabel.textColor = palette.secondary
        bodyLabel.textColor = palette.secondary
        adBadge.textColor = palette.secondary
        adBadge.layer.borderColor = palette.secondary.withAlphaComponent(0.6).cgColor
        mediaContainer.layer.cornerRadius = max(6, palette.corner - 4)
        ctaButton.configuration?.baseBackgroundColor = palette.accent
        ctaButton.configuration?.baseForegroundColor = palette.onAccent
    }

    func configure(with ad: NativeAd) {
        guard configuredAd !== ad else { return }
        configuredAd = ad

        headlineLabel.text = ad.headline

        mediaContainer.mediaContent = ad.mediaContent
        let ratio = ad.mediaContent.aspectRatio
        let aspect = ratio > 0 ? min(max(ratio, 1.0), 2.0) : 1.91
        mediaAspect?.isActive = false
        let constraint = mediaContainer.widthAnchor.constraint(equalTo: mediaContainer.heightAnchor, multiplier: aspect)
        // Below the 220-point height cap (set in init), which wins for square creatives on wide screens.
        constraint.priority = .defaultHigh
        constraint.isActive = true
        mediaAspect = constraint
        mediaContainer.isHidden = !ad.mediaContent.hasVideoContent && ad.mediaContent.mainImage == nil

        bodyLabel.text = ad.body
        bodyLabel.isHidden = ad.body == nil

        advertiserLabel.text = ad.advertiser
        advertiserLabel.isHidden = ad.advertiser == nil

        iconImageView.image = ad.icon?.image
        iconImageView.isHidden = ad.icon == nil

        ctaButton.configuration?.title = ad.callToAction
        ctaButton.isHidden = ad.callToAction == nil

        nativeAd = ad   // assign last, after all asset views are populated
    }
}

private final class PaddedLabel: UILabel {
    private let inset = UIEdgeInsets(top: 1, left: 5, bottom: 1, right: 5)

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: inset))
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width + inset.left + inset.right, height: size.height + inset.top + inset.bottom)
    }
}

private extension UIFont {
    func bold() -> UIFont {
        guard let descriptor = fontDescriptor.withSymbolicTraits(.traitBold) else { return self }
        return UIFont(descriptor: descriptor, size: 0)
    }
}

#else

struct NativeAdCard: View {
    @ObservedObject var adsStore: AdsEntitlementStore
    var body: some View { EmptyView() }
}

#endif
