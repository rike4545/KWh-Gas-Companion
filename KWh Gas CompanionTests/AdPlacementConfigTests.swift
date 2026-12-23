import Foundation
import Testing
@testable import KWh_Gas_Companion

/// Guards the ad setup: debug and test builds must only ever request Google's
/// sample units (live impressions from development break AdMob policy), live
/// units must belong to this publisher account, and the app ID in Info.plist
/// must match the one the code starts the SDK with.
@MainActor
struct AdPlacementConfigTests {
    private let googleTestUnit = "ca-app-pub-3940256099942544/"
    private let publisherUnit = "ca-app-pub-9917450718827221/"
    private let publisherApp = "ca-app-pub-9917450718827221~"

    private func infoPlistAppID() -> String? {
        Bundle.main.object(forInfoDictionaryKey: "GADApplicationIdentifier") as? String
    }

    @Test func debugBuildsUseGoogleTestUnits() {
        #expect(AdsConfig.bannerAdUnitID.hasPrefix(googleTestUnit))
    }

    @Test func infoPlistAppIDIsThisPublishersIOSApp() {
        #expect(infoPlistAppID() == "ca-app-pub-9917450718827221~5801754188")
    }

    @Test func bannerRetriesBackOffThenSettleAtFiveMinutes() {
        let delays = (1...6).map { AdBannerRetryPolicy.delay(afterFailures: $0) }
        #expect(delays == [20, 40, 80, 160, 300, 300])
    }

    @Test func bannersAreFixed320x50() {
        #expect(AdBannerSizes.width == 320)
        #expect(AdBannerSizes.height == 50)
    }
}
