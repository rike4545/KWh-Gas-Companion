import Foundation
import Testing
@testable import KWh_Gas_Companion

struct SecurityHardeningTests {

    @Test func epcHostAcceptsOnlyTeslaEPC() {
        #expect(isTeslaEPCHost("epc.tesla.com"))
        #expect(isTeslaEPCHost("EPC.Tesla.com"))
        #expect(isTeslaEPCHost("eu.epc.tesla.com"))
    }

    @Test func epcHostRejectsLookAlikes() {
        #expect(!isTeslaEPCHost(nil))
        #expect(!isTeslaEPCHost(""))
        #expect(!isTeslaEPCHost("epc.tesla.com.evil.example"))
        #expect(!isTeslaEPCHost("evilepc.tesla.com"))
        #expect(!isTeslaEPCHost("notepc.tesla.com"))
        #expect(!isTeslaEPCHost("tesla.com"))
    }

    @Test func legacyPlaintextTeslaTokenMovesToKeychain() throws {
        let d = UserDefaults.standard
        d.set("legacy-access-token", forKey: "tesla_access")
        d.set("legacy-refresh-token", forKey: "tesla_refresh")
        d.set(Date().addingTimeInterval(3600), forKey: "tesla_exp")

        #expect(KeychainStore.accessToken == "legacy-access-token")
        #expect(d.object(forKey: "tesla_access") == nil)
        #expect(d.object(forKey: "tesla_refresh") == nil)
        #expect(d.object(forKey: "tesla_exp") == nil)

        // Clean up the Keychain entries this test created.
        try KeychainStore.save(token: "", refresh: nil, expiry: 0)
        #expect(KeychainStore.accessToken == nil)
    }
}
