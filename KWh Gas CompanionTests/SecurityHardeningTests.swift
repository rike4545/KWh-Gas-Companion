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

    // The unsigned CI simulator has no Keychain entitlement, so these use an in-memory secret store.

    @Test func legacyPlaintextTeslaTokenMovesToSecretStore() {
        let defaults = freshDefaults()
        defaults.set("legacy-access-token", forKey: "tesla_access")
        defaults.set("legacy-refresh-token", forKey: "tesla_refresh")
        defaults.set(Date().addingTimeInterval(3600), forKey: "tesla_exp")
        let secrets = InMemorySecrets()

        #expect(KeychainStore.accessToken(from: secrets, defaults: defaults) == "legacy-access-token")
        #expect(secrets.values["refresh"] == "legacy-refresh-token")
        #expect(defaults.object(forKey: "tesla_access") == nil)
        #expect(defaults.object(forKey: "tesla_refresh") == nil)
        #expect(defaults.object(forKey: "tesla_exp") == nil)
    }

    @Test func failedMigrationKeepsLegacyTokenSoUserStaysSignedIn() {
        let defaults = freshDefaults()
        defaults.set("legacy-access-token", forKey: "tesla_access")
        let secrets = InMemorySecrets(failWrites: true)

        _ = KeychainStore.accessToken(from: secrets, defaults: defaults)

        #expect(defaults.string(forKey: "tesla_access") == "legacy-access-token")
    }

    @Test func savingTokensWritesSecretStoreAndClearsLegacyDefaults() throws {
        let defaults = freshDefaults()
        defaults.set("old", forKey: "tesla_access")
        let secrets = InMemorySecrets()

        try KeychainStore.save(token: "new-token", refresh: "new-refresh", expiry: 3600, into: secrets, defaults: defaults)

        #expect(KeychainStore.accessToken(from: secrets, defaults: defaults) == "new-token")
        #expect(defaults.object(forKey: "tesla_access") == nil)
    }

    private func freshDefaults() -> UserDefaults {
        let suite = "SecurityHardeningTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }
}

private final class InMemorySecrets: TeslaSecretStore {
    var values: [String: String] = [:]
    let failWrites: Bool

    init(failWrites: Bool = false) { self.failWrites = failWrites }

    func read(account: String) -> String { values[account] ?? "" }

    func write(_ value: String, account: String) throws {
        if failWrites { throw KeychainStore.KeychainError.writeFailed(-34018) }
        values[account] = value.isEmpty ? nil : value
    }
}
