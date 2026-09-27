import Foundation
import Combine

#if canImport(UserMessagingPlatform)
import UserMessagingPlatform
#endif

@MainActor
final class GoogleMobileAdsConsentManager: ObservableObject {
    static let shared = GoogleMobileAdsConsentManager()

    @Published private(set) var canRequestAds: Bool

    private init() {
        #if canImport(UserMessagingPlatform)
        canRequestAds = ConsentInformation.shared.canRequestAds
        #else
        canRequestAds = true
        #endif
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

        do {
            try await requestConsentInfoUpdate(with: parameters)
            refreshAdRequestEligibility()
            try await ConsentForm.loadAndPresentIfRequired(from: nil)
        } catch {
            print("Consent gathering failed: \(error.localizedDescription)")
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
