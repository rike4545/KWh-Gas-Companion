//
//  TeslaAuthManager.swift
//  KWh Gas Companion
//
//

import AuthenticationServices
import CryptoKit
import Foundation

@MainActor
final class TeslaAuthManager: NSObject, ObservableObject {
    // Configure these:
    var clientID = "<YOUR_TESLA_DEV_APP_CLIENT_ID>"
    var redirectURI = "mykwh://oauth" // Add as URL Type in Info.plist
    var regionAPIBase = URL(string: "https://fleet-api.prd.na.vn.cloud.tesla.com")! // NA default
    // Discovery (per Tesla docs, use fleet-auth host for metadata)
    private let discoveryURL = URL(string: "https://fleet-auth.prd.vn.cloud.tesla.com/oauth2/v3/thirdparty/.well-known/openid-configuration")!

    @Published private(set) var isLinked = false

    private var authEndpoint: URL?
    private var tokenEndpoint: URL?
    private var currentSession: ASWebAuthenticationSession?
    private var codeVerifier: String = ""
    private var oauthState: String = ""

    func loadDiscovery() async throws {
        struct Meta: Decodable { let authorization_endpoint: String; let token_endpoint: String }
        let (data, _) = try await URLSession.shared.data(from: discoveryURL)
        let meta = try JSONDecoder().decode(Meta.self, from: data)
        self.authEndpoint  = URL(string: meta.authorization_endpoint)
        self.tokenEndpoint = URL(string: meta.token_endpoint)
    }

    func startOAuth() async throws {
        if authEndpoint == nil || tokenEndpoint == nil { try await loadDiscovery() }
        guard let authEndpoint else { return }
        guard let callbackScheme = URL(string: redirectURI)?.scheme else { return }

        codeVerifier = Self.randomURLSafeString(64)
        let challenge = Self.codeChallengeS256(codeVerifier)
        oauthState = Self.randomURLSafeString(32)

        guard var comps = URLComponents(url: authEndpoint, resolvingAgainstBaseURL: false) else { return }
        comps.queryItems = [
            .init(name: "response_type", value: "code"),
            .init(name: "client_id", value: clientID),
            .init(name: "redirect_uri", value: redirectURI),
            .init(name: "scope", value: "openid offline_access vehicle_device_data vehicle_location"),
            .init(name: "audience", value: regionAPIBase.absoluteString),
            .init(name: "code_challenge", value: challenge),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "state", value: oauthState)
        ]
        guard let authURL = comps.url else { return }

        currentSession = ASWebAuthenticationSession(
            url: authURL,
            callbackURLScheme: callbackScheme
        ) { [weak self] callbackURL, error in
            guard let self, let url = callbackURL, error == nil else { return }
            Task { try? await self.exchangeCode(url: url) }
        }
        currentSession?.prefersEphemeralWebBrowserSession = true
        currentSession?.start()
    }

    private func exchangeCode(url: URL) async throws {
        guard let tokenEndpoint else { return }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        // Reject callbacks that did not come from the request we started (CSRF / code injection).
        guard !oauthState.isEmpty, items.first(where: { $0.name == "state" })?.value == oauthState,
              let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty else { return }
        oauthState = ""

        var req = URLRequest(url: tokenEndpoint)
        req.httpMethod = "POST"
        let body = [
            "grant_type=authorization_code",
            "client_id=\(clientID)",
            "code=\(code)",
            "code_verifier=\(codeVerifier)",
            "redirect_uri=\(redirectURI)",
            "audience=\(regionAPIBase.absoluteString)"
        ].joined(separator: "&").data(using: .utf8)!

        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = body

        let (data, response) = try await URLSession.shared.data(for: req)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { return }
        struct Token: Decodable { let access_token: String; let refresh_token: String?; let expires_in: Int }
        let tok = try JSONDecoder().decode(Token.self, from: data)

        try KeychainStore.save(token: tok.access_token, refresh: tok.refresh_token, expiry: tok.expires_in)
        isLinked = true
    }

    func refreshIfNeeded() async {
        // Implement refresh using the token_endpoint and grant_type=refresh_token
    }

    // MARK: - Helpers
    private static func randomURLSafeString(_ len: Int) -> String {
        let bytes = (0..<len).map { _ in UInt8.random(in: 0...255) }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
    private static func codeChallengeS256(_ verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

enum KeychainStore {
    private static let service = "Me.KWh-Gas-Companion.tesla-oauth"
    private static let legacyKeys = ["tesla_access", "tesla_refresh", "tesla_exp"]

    enum KeychainError: Error { case writeFailed(OSStatus) }

    static func save(token: String, refresh: String?, expiry: Int) throws {
        try write(token, account: "access")
        try write(refresh ?? "", account: "refresh")
        try write(String(Date().addingTimeInterval(TimeInterval(expiry)).timeIntervalSince1970), account: "expiry")
        removeLegacyDefaults()
    }

    static var accessToken: String? {
        migrateLegacyDefaultsIfNeeded()
        let value = read(account: "access")
        return value.isEmpty ? nil : value
    }

    /// Older builds kept the tokens in plaintext UserDefaults. Move them into the Keychain once
    /// and delete the plaintext copies.
    private static func migrateLegacyDefaultsIfNeeded() {
        let d = UserDefaults.standard
        guard let legacy = d.string(forKey: "tesla_access"), !legacy.isEmpty else {
            removeLegacyDefaults()
            return
        }
        if read(account: "access").isEmpty {
            try? write(legacy, account: "access")
            try? write(d.string(forKey: "tesla_refresh") ?? "", account: "refresh")
            if let exp = d.object(forKey: "tesla_exp") as? Date {
                try? write(String(exp.timeIntervalSince1970), account: "expiry")
            }
        }
        removeLegacyDefaults()
    }

    private static func removeLegacyDefaults() {
        legacyKeys.forEach { UserDefaults.standard.removeObject(forKey: $0) }
    }

    private static func read(account: String) -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else { return "" }
        return value
    }

    private static func write(_ value: String, account: String) throws {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(base as CFDictionary)
        guard !value.isEmpty else { return }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError.writeFailed(status) }
    }
}
