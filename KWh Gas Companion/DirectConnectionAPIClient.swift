//
//  DirectConnectionAPIClient.swift
//  KWh Gas Companion
//
//  Lightweight direct API client for compatible vehicle dashboards.
//

import Foundation
import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

enum JSONValue: Decodable, Equatable {
    case object([String: JSONValue])
    case array([JSONValue])
    case string(String)
    case number(Double)
    case bool(Bool)
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null; return }
        if let value = try? container.decode(Bool.self) { self = .bool(value); return }
        if let value = try? container.decode(Double.self) { self = .number(value); return }
        if let value = try? container.decode(String.self) { self = .string(value); return }
        if let value = try? container.decode([String: JSONValue].self) { self = .object(value); return }
        if let value = try? container.decode([JSONValue].self) { self = .array(value); return }
        self = .null
    }
}

extension JSONValue {
    var object: [String: JSONValue]? {
        if case .object(let value) = self { return value }
        return nil
    }

    var array: [JSONValue]? {
        if case .array(let value) = self { return value }
        return nil
    }

    var string: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    var bool: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    var double: Double? {
        switch self {
        case .number(let value): return value
        case .string(let value): return Double(value)
        default: return nil
        }
    }

    func child(_ key: String) -> JSONValue? { object?[key] }
    func string(_ key: String) -> String? { child(key)?.string }
    func double(_ key: String) -> Double? { child(key)?.double }
    func array(_ key: String) -> [JSONValue]? { child(key)?.array }
}

extension Dictionary where Key == String, Value == JSONValue {
    func firstString(_ keys: [String]) -> String? {
        for key in keys {
            if let value = self[key]?.string?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
                return value
            }
        }
        return nil
    }

    func firstDouble(_ keys: [String]) -> Double? {
        for key in keys {
            if let value = self[key]?.double {
                return value
            }
        }
        return nil
    }

    func nestedObject(_ keys: [String]) -> [String: JSONValue] {
        var out: [String: JSONValue] = [:]
        for key in keys {
            guard let object = self[key]?.object else { continue }
            out.merge(object) { current, _ in current }
        }
        return out
    }
}

// MARK: - Authentication

/// How requests authenticate against TeslaMateApi or a compatible proxy.
enum TeslaMateAuthMode: String, CaseIterable, Identifiable, Codable {
    /// `Authorization: Bearer <API_TOKEN>` — TeslaMateApi's recommended header.
    case bearer
    /// HTTP Basic auth — MyTeslaMate and reverse proxies (Traefik, nginx) use this.
    case basic
    /// `?token=<API_TOKEN>` — for proxies that strip headers. Tokens can leak into logs.
    case queryToken
    /// No credentials — a TeslaMateApi on your local network with API_TOKEN_DISABLE=true.
    case none

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bearer: return "API token"
        case .basic: return "Username & password"
        case .queryToken: return "Token in URL"
        case .none: return "None (local)"
        }
    }

    var help: String {
        switch self {
        case .bearer:
            return "Sends the API_TOKEN you set on TeslaMateApi as an Authorization: Bearer header. Recommended."
        case .basic:
            return "HTTP Basic auth, as used by MyTeslaMate and reverse proxies such as Traefik or nginx. Always needed for MyTeslaMate."
        case .queryToken:
            return "Adds ?token= to every request. Use it only when a proxy strips headers, because the token can show up in server logs."
        case .none:
            return "For a TeslaMateApi on your home network with API_TOKEN_DISABLE=true. Don't expose it to the internet like this."
        }
    }
}

struct TeslaMateAuth: Equatable {
    var mode: TeslaMateAuthMode
    var token: String = ""
    var username: String = ""
    var password: String = ""

    var cleanToken: String {
        token
            .replacingOccurrences(of: "?token=", with: "")
            .replacingOccurrences(of: "token=", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var hasCredentials: Bool {
        switch mode {
        case .bearer, .queryToken: return !cleanToken.isEmpty
        case .basic: return !username.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty
        case .none: return true
        }
    }
}

// MARK: - Errors

enum TeslaMateAPIError: LocalizedError, Equatable {
    case invalidURL
    case unauthorized(Int)
    case notFound(String)
    case commandsDisabled(String?)
    case server(Int, String?)
    case notJSON
    case transport(URLError.Code, String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "The server URL isn't valid."
        case .unauthorized(let code):
            return "The server rejected the credentials (HTTP \(code))."
        case .notFound(let path):
            return "The endpoint \(path) wasn't found (HTTP 404)."
        case .commandsDisabled(let message):
            return message ?? "Commands are disabled on this TeslaMateApi."
        case .server(let code, let message):
            return message.map { "Server error \(code): \($0)" } ?? "Server error (HTTP \(code))."
        case .notJSON:
            return "The server answered, but not with TeslaMateApi JSON."
        case .transport(_, let message):
            return message
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .invalidURL:
            return "Enter the full address, e.g. http://192.168.1.20:8080 or https://teslamate.example.com."
        case .unauthorized:
            return "Check the auth method. TeslaMateApi uses the API_TOKEN environment variable (32+ characters). MyTeslaMate and reverse proxies need a username and password."
        case .notFound:
            return "Point the URL at TeslaMateApi (usually port 8080), not at the TeslaMate web UI (port 4000) or Grafana (port 3000). Older TeslaMateApi builds may lack newer endpoints such as battery-health."
        case .commandsDisabled:
            return "Set ENABLE_COMMANDS=true (plus COMMANDS_WAKE or COMMANDS_LOGGING) on TeslaMateApi to allow this."
        case .server:
            return "Check the TeslaMateApi container logs. A 5xx error often means it can't reach the TeslaMate database or MQTT broker."
        case .notJSON:
            return "A login page or captive portal may be in the way (Cloudflare Access, a VPN login, hotel Wi-Fi). Open the URL in Safari to check."
        case .transport(let code, _):
            switch code {
            case .cannotFindHost, .dnsLookupFailed:
                return "The host name couldn't be resolved. For a local address, make sure you're on the same Wi-Fi or connected over VPN (Tailscale, WireGuard)."
            case .cannotConnectToHost, .networkConnectionLost:
                return "Nothing answered on that port. Check that TeslaMateApi is running and the port (default 8080) is published."
            case .timedOut:
                return "The server took too long. It may be asleep, behind a firewall, or only reachable from your home network."
            case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot:
                return "The HTTPS certificate isn't trusted. Use a valid certificate (Let's Encrypt, a Cloudflare Tunnel) or plain http:// on your local network."
            case .appTransportSecurityRequiresSecureConnection:
                return "iOS blocked a plain http:// connection. Use https:// or a local IP address."
            case .notConnectedToInternet:
                return "This device is offline."
            default:
                return nil
            }
        }
    }
}

// MARK: - Client

struct DirectConnectionAPIClient {
    let baseURL: URL
    let auth: TeslaMateAuth
    private let session: URLSession

    /// One shared session: creating a URLSession per client would leak them.
    private static let sharedSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 60
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    init?(baseURL: String, auth: TeslaMateAuth) {
        let trimmed = baseURL
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !trimmed.isEmpty else { return nil }
        let urlString: String
        if trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://") {
            urlString = trimmed
        } else {
            // No scheme: local addresses almost always serve plain HTTP; anything else gets HTTPS.
            let host = trimmed.split(separator: "/").first.map { String($0.split(separator: ":").first ?? "") } ?? ""
            urlString = (Self.isLocalHost(host) ? "http://" : "https://") + trimmed
        }
        guard let url = URL(string: urlString), url.host != nil else { return nil }

        self.baseURL = url
        self.auth = auth
        self.session = Self.sharedSession
    }

    /// True for private IPv4 ranges, loopback, and mDNS (.local) names.
    static func isLocalHost(_ host: String) -> Bool {
        let h = host.lowercased()
        if h == "localhost" || h.hasSuffix(".local") || h.hasPrefix("127.") || h.hasPrefix("10.") || h.hasPrefix("192.168.") {
            return true
        }
        if h.hasPrefix("172."), let second = h.split(separator: ".").dropFirst().first.flatMap({ Int($0) }) {
            return (16...31).contains(second)
        }
        // Tailscale CGNAT range 100.64.0.0/10.
        if h.hasPrefix("100."), let second = h.split(separator: ".").dropFirst().first.flatMap({ Int($0) }) {
            return (64...127).contains(second)
        }
        return false
    }

    func getJSON(path: String, query: [URLQueryItem] = []) async throws -> JSONValue {
        try await send(method: "GET", path: path, query: query)
    }

    func postJSON(path: String, body: [String: Any]? = nil) async throws -> JSONValue {
        try await send(method: "POST", path: path, body: body)
    }

    func putJSON(path: String) async throws -> JSONValue {
        try await send(method: "PUT", path: path)
    }

    func ping() async throws -> Bool {
        let json = try await getJSON(path: "/api/ping")
        return json != .null
    }

    func getFirstJSON(paths: [String], query: [URLQueryItem] = []) async throws -> JSONValue {
        var lastError: Error?
        for path in paths {
            do {
                return try await getJSON(path: path, query: query)
            } catch let error as TeslaMateAPIError {
                // Only fall through to alternate paths on 404; auth and network
                // errors would fail the same way everywhere.
                if case .notFound = error { lastError = error; continue }
                throw error
            }
        }
        throw lastError ?? TeslaMateAPIError.invalidURL
    }

    func makeRequest(method: String, path: String, query: [URLQueryItem] = []) throws -> URLRequest {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        let normalizedPath = path.hasPrefix("/") ? path : "/\(path)"
        components?.path = joinPath(base: baseURL.path, append: normalizedPath)

        var items = query
        if auth.mode == .queryToken, !auth.cleanToken.isEmpty {
            items.append(URLQueryItem(name: "token", value: auth.cleanToken))
        }
        components?.queryItems = items.isEmpty ? nil : items

        guard let url = components?.url else { throw TeslaMateAPIError.invalidURL }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        switch auth.mode {
        case .bearer:
            if !auth.cleanToken.isEmpty {
                request.setValue("Bearer \(auth.cleanToken)", forHTTPHeaderField: "Authorization")
            }
        case .basic:
            let raw = "\(auth.username.trimmingCharacters(in: .whitespaces)):\(auth.password)"
            let encoded = Data(raw.utf8).base64EncodedString()
            request.setValue("Basic \(encoded)", forHTTPHeaderField: "Authorization")
        case .queryToken, .none:
            break
        }
        return request
    }

    private func send(method: String, path: String, query: [URLQueryItem] = [], body: [String: Any]? = nil) async throws -> JSONValue {
        var request = try makeRequest(method: method, path: path, query: query)
        if let body {
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            throw TeslaMateAPIError.transport(error.code, error.localizedDescription)
        }

        let decoded = try? JSONDecoder().decode(JSONValue.self, from: data)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let message = decoded?.text("error", "message", "data.error")
            switch http.statusCode {
            case 401, 403:
                if let message, message.lowercased().contains("command") {
                    throw TeslaMateAPIError.commandsDisabled(message)
                }
                throw TeslaMateAPIError.unauthorized(http.statusCode)
            case 404:
                throw TeslaMateAPIError.notFound(path)
            default:
                throw TeslaMateAPIError.server(http.statusCode, message)
            }
        }
        guard let decoded, decoded != .null else {
            throw TeslaMateAPIError.notJSON
        }
        return decoded
    }

    private func joinPath(base: String, append: String) -> String {
        var basePath = base
        while basePath.hasSuffix("/") { basePath.removeLast() }
        // Allow users to paste ".../api" or ".../api/v1" as the base URL.
        for suffix in ["/api/v1", "/api"] where basePath.hasSuffix(suffix) {
            if append.hasPrefix("/api") {
                basePath.removeLast(suffix.count)
            }
            break
        }
        return basePath + append
    }
}
