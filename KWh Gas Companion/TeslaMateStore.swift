//
//  TeslaMateStore.swift
//  KWh Gas Companion
//
//  Connection settings, data loading, offline cache, commands, diagnostics,
//  and notifications for a self-hosted TeslaMate (via TeslaMateApi) or a
//  MyTeslaMate-compatible endpoint.
//

import Foundation
import Security
import SwiftUI
import UserNotifications
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Keychain

enum TMKeychain {
    private static let service = "Me.KWh-Gas-Companion.teslamate"

    static func get(_ account: String) -> String {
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

    static func set(_ value: String, for account: String) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        _ = SecItemDelete(base as CFDictionary)
        guard !value.isEmpty else { return }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        _ = SecItemAdd(add as CFDictionary, nil)
    }
}

// MARK: - Diagnostics

struct TMDiagnosticStep: Identifiable, Hashable {
    enum Outcome: Hashable { case pass, warn, fail, skipped }

    let id = UUID()
    var title: String
    var outcome: Outcome
    var detail: String
    var hint: String?
    var latencyMs: Int?
}

// MARK: - Store

@MainActor
final class TeslaMateStore: ObservableObject {
    static let shared = TeslaMateStore()

    // MARK: Connection settings

    @Published var baseURL: String
    @Published var authMode: TeslaMateAuthMode
    @Published var username: String
    @Published var token: String
    @Published var password: String
    @Published var demoMode: Bool {
        didSet {
            UserDefaults.standard.set(demoMode, forKey: Keys.demo)
            guard oldValue != demoMode else { return }
            if demoMode {
                loadDemo()
            } else {
                resetData()
                loadCache()
            }
        }
    }
    @Published var historyDays: Int {
        didSet { UserDefaults.standard.set(historyDays, forKey: Keys.historyDays) }
    }
    @Published private(set) var lastSavedAt: Date? = nil

    // MARK: Data

    @Published private(set) var cars: [TMCar] = []
    @Published var selectedCarID: Int? = nil {
        didSet {
            if let selectedCarID { UserDefaults.standard.set(selectedCarID, forKey: Keys.selectedCar) }
        }
    }
    @Published private(set) var status: TMStatus? = nil
    @Published private(set) var charges: [TMCharge] = []
    @Published private(set) var drives: [TMDrive] = []
    @Published private(set) var batteryHealth: TMBatteryHealth? = nil
    @Published private(set) var updates: [TMUpdate] = []
    @Published private(set) var globalSettings: TMGlobalSettings? = nil
    @Published private(set) var isLoading = false
    @Published private(set) var lastError: TeslaMateAPIError? = nil
    @Published private(set) var lastRefresh: Date? = nil
    /// Optional endpoints the server didn't support (e.g. battery-health on older builds).
    @Published private(set) var unsupported: Set<String> = []
    @Published private(set) var isShowingCachedData = false

    @Published private(set) var diagnostics: [TMDiagnosticStep] = []
    @Published private(set) var isDiagnosing = false

    private enum Keys {
        static let baseURL = "direct_connection.base_url"
        static let legacyToken = "direct_connection.access_token"
        static let legacyProxy = "direct_connection.use_proxy"
        static let authMode = "teslamate.auth_mode"
        static let username = "teslamate.username"
        static let savedAt = "direct_connection.saved_at"
        static let selectedCar = "direct_connection.selected_car_id"
        static let demo = "teslamate.demo_mode"
        static let historyDays = "teslamate.history_days"
        static let tokenAccount = "api_token"
        static let passwordAccount = "basic_password"
    }

    private init() {
        let d = UserDefaults.standard
        baseURL = d.string(forKey: Keys.baseURL) ?? ""
        username = d.string(forKey: Keys.username) ?? ""
        demoMode = d.bool(forKey: Keys.demo)
        let days = d.integer(forKey: Keys.historyDays)
        historyDays = days > 0 ? days : 90
        lastSavedAt = d.object(forKey: Keys.savedAt) as? Date
        if d.object(forKey: Keys.selectedCar) != nil {
            let id = d.integer(forKey: Keys.selectedCar)
            selectedCarID = id >= 0 ? id : nil
        }

        // Migrate the old plaintext UserDefaults token into the Keychain.
        if let legacy = d.string(forKey: Keys.legacyToken), !legacy.isEmpty {
            TMKeychain.set(legacy, for: Keys.tokenAccount)
            d.removeObject(forKey: Keys.legacyToken)
        }
        token = TMKeychain.get(Keys.tokenAccount)
        password = TMKeychain.get(Keys.passwordAccount)

        if let raw = d.string(forKey: Keys.authMode), let mode = TeslaMateAuthMode(rawValue: raw) {
            authMode = mode
        } else {
            authMode = d.bool(forKey: Keys.legacyProxy) ? .queryToken : .bearer
        }

        loadCache()
    }

    var auth: TeslaMateAuth {
        TeslaMateAuth(mode: authMode, token: token, username: username, password: password)
    }

    var normalizedBaseURL: String {
        baseURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    var isConfigured: Bool { !normalizedBaseURL.isEmpty && auth.hasCredentials }
    var hasData: Bool { demoMode || isConfigured }

    var selectedCar: TMCar? {
        cars.first { $0.id == selectedCarID } ?? cars.first
    }

    /// Distances are shown in the user's preferred unit, defaulting to the TeslaMate setting, then the locale.
    var prefersMiles: Bool {
        if let pref = UserDefaults.standard.string(forKey: "direct_connection.distance_unit"), !pref.isEmpty {
            return pref == "mi"
        }
        if let unit = globalSettings?.unitOfLength { return unit.lowercased() == "mi" }
        return Locale.current.measurementSystem == .us
    }

    var prefersFahrenheit: Bool {
        if let unit = globalSettings?.unitOfTemperature { return unit.uppercased() == "F" }
        return Locale.current.measurementSystem == .us
    }

    func save() {
        let d = UserDefaults.standard
        baseURL = normalizedBaseURL
        d.set(baseURL, forKey: Keys.baseURL)
        d.set(authMode.rawValue, forKey: Keys.authMode)
        d.set(username, forKey: Keys.username)
        d.removeObject(forKey: Keys.legacyProxy)
        TMKeychain.set(token, for: Keys.tokenAccount)
        TMKeychain.set(password, for: Keys.passwordAccount)
        let now = Date()
        d.set(now, forKey: Keys.savedAt)
        lastSavedAt = now
    }

    func clearConnection() {
        let d = UserDefaults.standard
        for key in [Keys.baseURL, Keys.authMode, Keys.username, Keys.savedAt, Keys.selectedCar, Keys.legacyProxy] {
            d.removeObject(forKey: key)
        }
        TMKeychain.set("", for: Keys.tokenAccount)
        TMKeychain.set("", for: Keys.passwordAccount)
        baseURL = ""
        token = ""
        password = ""
        username = ""
        authMode = .bearer
        lastSavedAt = nil
        resetData()
        diagnostics = []
        clearCache()
    }

    private func resetData() {
        cars = []
        status = nil
        charges = []
        drives = []
        batteryHealth = nil
        updates = []
        globalSettings = nil
        unsupported = []
        lastError = nil
        lastRefresh = nil
        isShowingCachedData = false
    }

    private func makeClient() -> DirectConnectionAPIClient? {
        DirectConnectionAPIClient(baseURL: normalizedBaseURL, auth: auth)
    }

    // MARK: Refresh

    func refresh(liveOnly: Bool = false) async {
        if demoMode {
            loadDemo()
            return
        }
        guard !isLoading, isConfigured else { return }
        guard let client = makeClient() else {
            lastError = .invalidURL
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            if cars.isEmpty || !liveOnly {
                cars = TMCar.parseList(try await client.getJSON(path: "/api/v1/cars"))
                if selectedCarID == nil || !cars.contains(where: { $0.id == selectedCarID }) {
                    selectedCarID = cars.first?.id
                }
            }
            guard let carID = selectedCar?.id else {
                lastError = nil
                lastRefresh = Date()
                return
            }

            let previous = status
            let newStatus: TMStatus?
            if liveOnly {
                // Status is the only request on a live poll, so its failure must
                // surface instead of looking like a fresh, successful update.
                newStatus = try await TMStatus.parse(client.getJSON(path: "/api/v1/cars/\(carID)/status"))
            } else {
                // Full refresh: status needs MQTT and is optional; history still loads without it.
                newStatus = try? await TMStatus.parse(client.getJSON(path: "/api/v1/cars/\(carID)/status"))
            }
            if let newStatus { status = newStatus }

            if !liveOnly {
                async let chargesTask = fetchPaged(client: client, path: "/api/v1/cars/\(carID)/charges", key: "charges") { TMCharge.parse($0, units: $1) }
                async let drivesTask = fetchPaged(client: client, path: "/api/v1/cars/\(carID)/drives", key: "drives") { TMDrive.parse($0, units: $1) }
                async let healthTask = optional("battery-health") { try await client.getJSON(path: "/api/v1/cars/\(carID)/battery-health") }
                async let updatesTask = optional("updates") { try await client.getJSON(path: "/api/v1/cars/\(carID)/updates") }
                async let settingsTask = optional("globalsettings") { try await client.getJSON(path: "/api/v1/globalsettings") }

                charges = try await chargesTask.sorted { ($0.start ?? .distantPast) > ($1.start ?? .distantPast) }
                drives = try await drivesTask.sorted { ($0.start ?? .distantPast) > ($1.start ?? .distantPast) }
                batteryHealth = await healthTask.flatMap(TMBatteryHealth.parse) ?? TMBatteryHealth.estimate(from: charges)
                updates = await updatesTask.map(TMUpdate.parseList) ?? []
                if let settings = await settingsTask { globalSettings = TMGlobalSettings.parse(settings) }
            }

            lastError = nil
            lastRefresh = Date()
            isShowingCachedData = false
            saveCache()
            if let newStatus {
                TMNotifier.evaluate(previous: previous, current: newStatus, carName: selectedCar?.name ?? "Your car")
                await publishWidgets(status: newStatus)
            }
        } catch let error as TeslaMateAPIError {
            lastError = error
        } catch {
            lastError = .transport(.unknown, error.localizedDescription)
        }
    }

    /// Runs `body`, recording 404s as an unsupported optional endpoint instead of failing the refresh.
    private func optional(_ name: String, _ body: () async throws -> JSONValue) async -> JSONValue? {
        do {
            let json = try await body()
            unsupported.remove(name)
            return json
        } catch {
            if let apiError = error as? TeslaMateAPIError, case .notFound = apiError { unsupported.insert(name) }
            return nil
        }
    }

    private func fetchPaged<T>(
        client: DirectConnectionAPIClient,
        path: String,
        key: String,
        parse: (JSONValue, TMUnits) -> T?
    ) async throws -> [T] {
        let end = Date()
        let start = Calendar.current.date(byAdding: .day, value: -historyDays, to: end) ?? end
        let pageSize = 500
        var out: [T] = []
        for page in 1...20 {
            let json = try await client.getJSON(path: path, query: [
                URLQueryItem(name: "startDate", value: TMDate.rfc3339(start)),
                URLQueryItem(name: "endDate", value: TMDate.rfc3339(end)),
                URLQueryItem(name: "page", value: "\(page)"),
                URLQueryItem(name: "show", value: "\(pageSize)")
            ])
            let units = TMUnits(json: json)
            let items = json.list(key)
            out.append(contentsOf: items.compactMap { parse($0, units) })
            if items.count < pageSize { break }
        }
        return out
    }

    // MARK: Details

    func chargeDetail(_ id: Int) async throws -> (TMCharge?, [TMChargePoint]) {
        if demoMode { return TMDemoData.chargeDetail(id: id, charges: charges) }
        guard let client = makeClient(), let carID = selectedCar?.id else { throw TeslaMateAPIError.invalidURL }
        let json = try await client.getJSON(path: "/api/v1/cars/\(carID)/charges/\(id)")
        let units = TMUnits(json: json)
        let node = json.child("data")?.child("charge") ?? json.child("charge") ?? json
        var charge = TMCharge.parse(node, units: units)
        let points = TMChargePoint.parseList(node, units: units)
        if charge != nil {
            charge?.isFastCharger = points.contains { $0.fastChargerPresent == true }
            charge?.fastChargerBrand = points.compactMap(\.fastChargerBrand).first
            charge?.maxPowerKW = points.compactMap(\.powerKW).max()
        }
        return (charge, points)
    }

    func driveDetail(_ id: Int) async throws -> [TMDrivePoint] {
        if demoMode { return TMDemoData.drivePoints(id: id, drives: drives) }
        guard let client = makeClient(), let carID = selectedCar?.id else { throw TeslaMateAPIError.invalidURL }
        let json = try await client.getJSON(path: "/api/v1/cars/\(carID)/drives/\(id)")
        let node = json.child("data")?.child("drive") ?? json.child("drive") ?? json
        return TMDrivePoint.parseList(node, units: TMUnits(json: json))
    }

    // MARK: Commands

    enum Command {
        case wakeUp, resumeLogging, suspendLogging

        var title: String {
            switch self {
            case .wakeUp: return "Wake up"
            case .resumeLogging: return "Resume logging"
            case .suspendLogging: return "Suspend logging"
            }
        }
    }

    /// Returns a user-facing result message.
    func send(_ command: Command) async -> String {
        if demoMode { return "\(command.title) sent (demo)." }
        guard let client = makeClient(), let carID = selectedCar?.id else { return "Not connected." }
        do {
            switch command {
            case .wakeUp: _ = try await client.postJSON(path: "/api/v1/cars/\(carID)/wake_up")
            case .resumeLogging: _ = try await client.putJSON(path: "/api/v1/cars/\(carID)/logging/resume")
            case .suspendLogging: _ = try await client.putJSON(path: "/api/v1/cars/\(carID)/logging/suspend")
            }
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(5))
                await self?.refresh(liveOnly: true)
            }
            return "\(command.title) sent."
        } catch let error as TeslaMateAPIError {
            return [error.errorDescription, error.recoverySuggestion].compactMap { $0 }.joined(separator: " ")
        } catch {
            return error.localizedDescription
        }
    }

    // MARK: Diagnostics

    func runDiagnostics() async {
        isDiagnosing = true
        defer { isDiagnosing = false }
        var steps: [TMDiagnosticStep] = []
        diagnostics = []

        let urlText = normalizedBaseURL
        guard let client = makeClient() else {
            steps.append(.init(title: "Server URL", outcome: .fail, detail: urlText.isEmpty ? "No URL entered." : "\"\(urlText)\" isn't a valid URL.", hint: TeslaMateAPIError.invalidURL.recoverySuggestion))
            diagnostics = steps
            return
        }

        let host = client.baseURL.host ?? ""
        let isLocal = DirectConnectionAPIClient.isLocalHost(host)
        if client.baseURL.scheme == "http" && !isLocal {
            steps.append(.init(title: "Server URL", outcome: .warn, detail: client.baseURL.absoluteString, hint: "This is unencrypted http:// on a public address, so your credentials travel in plain text. Use https:// (Cloudflare Tunnel, Tailscale, or a reverse proxy)."))
        } else {
            steps.append(.init(title: "Server URL", outcome: .pass, detail: client.baseURL.absoluteString))
        }
        if client.baseURL.port == 4000 || client.baseURL.port == 3000 {
            steps.append(.init(title: "Port", outcome: .warn, detail: "Port \(client.baseURL.port ?? 0) is usually the TeslaMate web UI (4000) or Grafana (3000).", hint: "TeslaMateApi listens on port 8080 by default."))
        }
        steps.append(.init(title: "Credentials", outcome: auth.hasCredentials ? .pass : .fail, detail: auth.hasCredentials ? authMode.title : "Missing \(authMode == .basic ? "username or password" : "API token").", hint: auth.hasCredentials ? nil : authMode.help))
        diagnostics = steps

        func probe(_ title: String, _ path: String, required: Bool, describe: (JSONValue) -> String) async -> JSONValue? {
            let started = Date()
            do {
                let json = try await client.getJSON(path: path)
                let ms = Int(Date().timeIntervalSince(started) * 1000)
                steps.append(.init(title: title, outcome: .pass, detail: describe(json), latencyMs: ms))
                diagnostics = steps
                return json
            } catch let error as TeslaMateAPIError {
                let ms = Int(Date().timeIntervalSince(started) * 1000)
                steps.append(.init(title: title, outcome: required ? .fail : .warn, detail: error.errorDescription ?? "Failed", hint: error.recoverySuggestion, latencyMs: ms))
                diagnostics = steps
                return nil
            } catch {
                steps.append(.init(title: title, outcome: .fail, detail: error.localizedDescription))
                diagnostics = steps
                return nil
            }
        }

        guard await probe("Reachability (/api/ping)", "/api/ping", required: true, describe: { $0.text("message") ?? "Server answered" }) != nil else {
            steps.append(.init(title: "Remaining checks", outcome: .skipped, detail: "Skipped because the server couldn't be reached."))
            diagnostics = steps
            return
        }
        _ = await probe("Health (/api/healthz)", "/api/healthz", required: false) { $0.text("status", "message") ?? "Healthy" }
        _ = await probe("Database (/api/readyz)", "/api/readyz", required: false) { $0.text("status", "message") ?? "Ready" }
        _ = await probe("API version (/api/v1)", "/api/v1", required: false) { $0.text("message", "version") ?? "OK" }

        guard let carsJSON = await probe("Authentication & cars", "/api/v1/cars", required: true, describe: { json in
            let n = TMCar.parseList(json).count
            return n == 1 ? "1 vehicle found" : "\(n) vehicles found"
        }) else {
            diagnostics = steps
            return
        }
        let found = TMCar.parseList(carsJSON)
        if cars.isEmpty { cars = found }
        guard let car = found.first(where: { $0.id == selectedCarID }) ?? found.first else {
            steps.append(.init(title: "Vehicles", outcome: .warn, detail: "TeslaMate has no cars yet.", hint: "Sign in to Tesla in the TeslaMate web UI first."))
            diagnostics = steps
            return
        }

        let statusJSON = await probe("Live status (MQTT)", "/api/v1/cars/\(car.id)/status", required: false) { json in
            let s = TMStatus.parse(json)
            return [s.state?.capitalized, s.batteryLevel.map { "\(Int($0))%" }].compactMap { $0 }.joined(separator: " · ").ifEmpty("Connected")
        }
        if let statusJSON, TMStatus.parse(statusJSON).batteryLevel == nil, let idx = steps.indices.last {
            steps[idx].outcome = .warn
            steps[idx].hint = "Status came back empty. Check that MQTT_HOST on TeslaMateApi points to the same Mosquitto broker as TeslaMate."
            diagnostics = steps
        } else if statusJSON == nil, let idx = steps.indices.last {
            steps[idx].hint = (steps[idx].hint ?? "") + " Live status needs MQTT_HOST (and MQTT_USERNAME/MQTT_PASSWORD, if set) to match TeslaMate's broker."
            diagnostics = steps
        }
        _ = await probe("Charges", "/api/v1/cars/\(car.id)/charges", required: false) { "\($0.list("charges").count) sessions (first page)" }
        _ = await probe("Drives", "/api/v1/cars/\(car.id)/drives", required: false) { "\($0.list("drives").count) drives (first page)" }
        _ = await probe("Battery health", "/api/v1/cars/\(car.id)/battery-health", required: false) { json in
            TMBatteryHealth.parse(json).flatMap { $0.healthPercent }.map { String(format: "%.1f%% health", $0) } ?? "Available"
        }
        if let settings = await probe("Global settings", "/api/v1/globalsettings", required: false, describe: { json in
            let s = TMGlobalSettings.parse(json)
            return "Units: \(s.unitOfLength ?? "?") / \(s.unitOfTemperature ?? "?")"
        }) {
            globalSettings = TMGlobalSettings.parse(settings)
        }
        diagnostics = steps
    }

    /// Plain-text report for support requests. Never includes secrets.
    var diagnosticsReport: String {
        var lines = [
            "My EV Companion — TeslaMate diagnostics",
            "Date: \(Date().formatted(date: .abbreviated, time: .standard))",
            "Auth: \(authMode.title)",
            "Host: \(makeClient()?.baseURL.host ?? "n/a")",
            ""
        ]
        for step in diagnostics {
            let mark: String
            switch step.outcome {
            case .pass: mark = "PASS"
            case .warn: mark = "WARN"
            case .fail: mark = "FAIL"
            case .skipped: mark = "SKIP"
            }
            var line = "[\(mark)] \(step.title): \(step.detail)"
            if let ms = step.latencyMs { line += " (\(ms) ms)" }
            lines.append(line)
            if let hint = step.hint { lines.append("       ↳ \(hint)") }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Import into charging history

    @discardableResult
    func importCharges(into store: TeslaFiSessionStore) -> Int {
        var out: [TeslaFiSession] = []
        let existing = Set(store.rawSessions.map(\.sessionHash))
        for charge in charges {
            guard let start = charge.start, let energy = charge.energyAdded, energy > 0 else { continue }
            let end = max(charge.end ?? start, start)
            let raw: [String: String] = [
                "Source": "TeslaMate",
                "TeslaMateChargeID": "\(charge.id)",
                "Start": TMDate.rfc3339(start),
                "End": TMDate.rfc3339(end),
                "EnergyAddedKWh": "\(energy)",
                "EnergyUsedKWh": charge.energyUsed.map { "\($0)" } ?? "",
                "Cost": charge.cost.map { "\($0)" } ?? "",
                "Location": charge.address ?? "",
                "StartBatteryLevel": charge.startSoc.map { "\($0)" } ?? "",
                "EndBatteryLevel": charge.endSoc.map { "\($0)" } ?? ""
            ]
            let session = TeslaFiSession(startDate: start, endDate: end, energyAddedKWh: energy, cost: charge.cost, location: charge.address, raw: raw)
            if !existing.contains(session.sessionHash) && !out.contains(where: { $0.sessionHash == session.sessionHash }) {
                out.append(session)
            }
        }
        store.append(out)
        return out.count
    }

    // MARK: Widgets & Live Activities

    private func publishWidgets(status: TMStatus) async {
        guard let battery = status.batteryLevel else { return }
        let name = selectedCar?.name ?? status.displayName ?? "Tesla"
        let latest = charges.first
        let snapshot = ChargeWidgetSnapshot(
            vehicleName: name,
            batteryLevel: Int(battery),
            chargingState: status.chargingState ?? status.state ?? "unknown",
            energyAddedKWh: status.isCharging ? status.chargeEnergyAdded : latest?.energyAdded,
            cost: latest?.cost,
            updatedAt: Date()
        )
        ChargeWidgetStore.save(snapshot)
#if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "ChargeStatusWidget")
#endif
        guard UserDefaults.standard.bool(forKey: "direct_connection.live_activities.enabled") else { return }
        if status.isCharging {
            await ChargeLiveActivityManager.shared.startOrUpdate(
                vehicleName: name,
                batteryLevel: Int(battery),
                chargingState: status.chargingState ?? "Charging",
                energyAddedKWh: status.chargeEnergyAdded,
                cost: nil
            )
        } else {
            await ChargeLiveActivityManager.shared.end()
        }
    }

    // MARK: Demo

    func loadDemo() {
        let demo = TMDemoData.make()
        cars = demo.cars
        selectedCarID = demo.cars.first?.id
        status = demo.status
        charges = demo.charges
        drives = demo.drives
        batteryHealth = demo.health
        updates = demo.updates
        globalSettings = nil
        unsupported = []
        lastError = nil
        lastRefresh = Date()
        isShowingCachedData = false
    }

    // MARK: Offline cache

    private struct Cache: Codable {
        var cars: [TMCar]
        var status: TMStatus? = nil
        var charges: [TMCharge]
        var drives: [TMDrive]
        var health: TMBatteryHealth?
        var updates: [TMUpdate]
        var settings: TMGlobalSettings?
        var savedAt: Date
    }

    private var cacheURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("teslamate-cache.json")
    }

    private func saveCache() {
        guard let url = cacheURL, !demoMode else { return }
        let cache = Cache(cars: cars, status: status, charges: charges, drives: drives, health: batteryHealth, updates: updates, settings: globalSettings, savedAt: Date())
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(cache)
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            // Cache is best-effort; the next refresh repopulates it.
        }
    }

    private func loadCache() {
        if demoMode { loadDemo(); return }
        guard let url = cacheURL, let data = try? Data(contentsOf: url),
              let cache = try? JSONDecoder().decode(Cache.self, from: data) else { return }
        cars = cache.cars
        status = cache.status
        charges = cache.charges.map { $0.normalizingCost() }
        drives = cache.drives
        batteryHealth = cache.health
        updates = cache.updates
        globalSettings = cache.settings
        lastRefresh = cache.savedAt
        isShowingCachedData = true
    }

    private func clearCache() {
        if let url = cacheURL { try? FileManager.default.removeItem(at: url) }
    }
}

private extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}

// MARK: - Notifications

enum TMNotifier {
    static let chargingKey = "teslamate.notify.charging"
    static let drivingKey = "teslamate.notify.driving"
    static let lowBatteryKey = "teslamate.notify.low_battery"
    static let lowBatteryThresholdKey = "teslamate.notify.low_battery_threshold"
    static let updateKey = "teslamate.notify.update"

    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// Compares two status snapshots and posts local notifications for changes the user opted into.
    static func evaluate(previous: TMStatus?, current: TMStatus, carName: String) {
        guard let previous else { return }
        let d = UserDefaults.standard

        if d.bool(forKey: chargingKey) {
            if !previous.isCharging && current.isCharging {
                let power = current.chargerPowerKW.map { String(format: " at %.0f kW", $0) } ?? ""
                post(id: "charging-start", title: "\(carName) started charging", body: "Battery at \(TMFormat.percent(current.batteryLevel))\(power).")
            } else if previous.isCharging && !current.isCharging {
                let added = current.chargeEnergyAdded.map { String(format: "%.1f kWh added. ", $0) } ?? ""
                post(id: "charging-end", title: "\(carName) finished charging", body: "\(added)Battery at \(TMFormat.percent(current.batteryLevel)).")
            }
        }
        if d.bool(forKey: drivingKey), !previous.isDriving, current.isDriving {
            post(id: "drive-start", title: "\(carName) is driving", body: current.geofence.map { "Left \($0)." } ?? "A drive just started.")
        }
        if d.bool(forKey: lowBatteryKey) {
            let threshold = d.object(forKey: lowBatteryThresholdKey) as? Double ?? 20
            if let now = current.batteryLevel, let before = previous.batteryLevel, before > threshold, now <= threshold {
                post(id: "low-battery", title: "\(carName) battery is low", body: "Battery at \(Int(now))%. Time to plug in.")
            }
        }
        if d.bool(forKey: updateKey), previous.updateAvailable != true, current.updateAvailable == true {
            post(id: "update", title: "Software update available", body: current.updateVersion.map { "Version \($0) is ready to install." } ?? "A new version is ready to install.")
        }
    }

    private static func post(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: "teslamate.\(id).\(UUID().uuidString)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
