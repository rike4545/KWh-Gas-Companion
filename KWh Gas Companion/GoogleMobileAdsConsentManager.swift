import AppTrackingTransparency
import Foundation
import Combine

#if canImport(UserMessagingPlatform)
import UserMessagingPlatform
#endif

@MainActor
final class GoogleMobileAdsConsentManager: ObservableObject {
    static let shared = GoogleMobileAdsConsentManager()

    @Published private(set) var canRequestAds: Bool

    /// False until Apple's tracking prompt has been answered or skipped.
    @Published private(set) var trackingPromptSettled: Bool

    /// Banners wait for this, so the first ad request already reflects the
    /// person's answer to the tracking prompt.
    var isReadyForAdRequests: Bool { canRequestAds && trackingPromptSettled }

    private static let maxConsentAttempts = 3

    private init() {
        #if targetEnvironment(simulator)
        trackingPromptSettled = true   // The prompt is never shown in the simulator.
        #else
        trackingPromptSettled = ATTrackingManager.trackingAuthorizationStatus != .notDetermined
        #endif
        #if canImport(UserMessagingPlatform)
        canRequestAds = ConsentInformation.shared.canRequestAds
        #else
        canRequestAds = true
        #endif
    }

    /// Call once the tracking prompt was answered, or did not need to be shown.
    func trackingPromptDidFinish() {
        trackingPromptSettled = true
    }

    private func refreshAdRequestEligibility() {
        #if canImport(UserMessagingPlatform)
        canRequestAds = ConsentInformation.shared.canRequestAds
        #endif
    }

    var isPrivacyOptionsRequired: Bool {
        #if canImport(UserMessagingPlatform)
        ConsentInformation.shared.privacyOptionsRequirementStatus == .required
        #else
        false
        #endif
    }

    func gatherConsent() async {
        #if canImport(UserMessagingPlatform)
        let parameters = RequestParameters()

        // A single failed consent-info request (offline, timeout) used to leave ads off until the
        // next foreground. Retry a few times with a short backoff so the first launch recovers on its own.
        var attempt = 0
        while true {
            do {
                try await requestConsentInfoUpdate(with: parameters)
                break
            } catch {
                attempt += 1
                print("Consent info update failed (attempt \(attempt)): \(error.localizedDescription)")
                if attempt >= Self.maxConsentAttempts {
                    refreshAdRequestEligibility()
                    return
                }
                try? await Task.sleep(for: .seconds(Double(attempt) * 3))
            }
        }
        refreshAdRequestEligibility()

        do {
            try await ConsentForm.loadAndPresentIfRequired(from: nil)
        } catch {
            print("Consent form failed to load or present: \(error.localizedDescription)")
        }
        refreshAdRequestEligibility()
        #endif
    }

    func presentPrivacyOptionsForm() async {
        #if canImport(UserMessagingPlatform)
        do {
            try await ConsentForm.presentPrivacyOptionsForm(from: nil)
        } catch {
            print("Privacy options form failed to present: \(error.localizedDescription)")
        }
        refreshAdRequestEligibility()
        NativeAdStore.shared.accessChanged()
        #endif
    }

    #if canImport(UserMessagingPlatform)
    private func requestConsentInfoUpdate(with parameters: RequestParameters) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            ConsentInformation.shared.requestConsentInfoUpdate(with: parameters) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
    #endif
}
