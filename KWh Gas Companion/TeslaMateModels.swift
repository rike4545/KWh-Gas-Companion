//
//  TeslaMateModels.swift
//  KWh Gas Companion
//
//  Typed models for TeslaMateApi (github.com/tobiasehlert/teslamateapi) and
//  MyTeslaMate-compatible endpoints. Parsing is tolerant: every field is
//  optional, and nested objects are read from the documented TeslaMateApi
//  layout with fallbacks for older builds and compatible proxies.
//
//  All lengths are normalized to kilometers and all temperatures to Celsius
//  at parse time, using the `units` block the API returns, so the UI can
//  convert once to the user's preferred unit.
//

import Foundation
import CoreLocation

// MARK: - Units

struct TMUnits: Hashable {
    var lengthIsMiles: Bool
    var temperatureIsFahrenheit: Bool

    static let metric = TMUnits(lengthIsMiles: false, temperatureIsFahrenheit: false)

    init(lengthIsMiles: Bool, temperatureIsFahrenheit: Bool) {
        self.lengthIsMiles = lengthIsMiles
        self.temperatureIsFahrenheit = temperatureIsFahrenheit
    }

    init(json: JSONValue?) {
        let units = json?.child("data")?.child("units") ?? json?.child("units")
        lengthIsMiles = units?.string("unit_of_length")?.lowercased() == "mi"
        temperatureIsFahrenheit = units?.string("unit_of_temperature")?.uppercased() == "F"
    }

    /// Converts an API length (in the server's unit) to kilometers.
    func km(_ value: Double?) -> Double? {
        guard let value else { return nil }
        return lengthIsMiles ? value * TMFormat.kmPerMile : value
    }

    /// Converts an API speed (km/h or mph) to km/h.
    func kmh(_ value: Double?) -> Double? { km(value) }

    /// Converts an API consumption (Wh/km or Wh/mi) to Wh/km.
    func whPerKm(_ value: Double?) -> Double? {
        guard let value else { return nil }
        return lengthIsMiles ? value / TMFormat.kmPerMile : value
    }

    /// Converts an API temperature to Celsius.
    func celsius(_ value: Double?) -> Double? {
        guard let value else { return nil }
        return temperatureIsFahrenheit ? (value - 32) * 5 / 9 : value
    }
}

// MARK: - Dates

enum TMDate {
    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let fallbacks: [DateFormatter] = {
        ["yyyy-MM-dd HH:mm:ss Z", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss.SSS"].map {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(secondsFromGMT: 0)
            f.dateFormat = $0
            return f
        }
    }()

    static func parse(_ value: String?) -> Date? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        if let d = isoFractional.date(from: value) ?? iso.date(from: value) { return d }
        for f in fallbacks {
            if let d = f.date(from: value) { return d }
        }
        return nil
    }

    static func rfc3339(_ date: Date) -> String { iso.string(from: date) }
}

// MARK: - JSON helpers

extension JSONValue {
    /// Reads a value at a dotted path, e.g. "battery_details.start_battery_level".
    func value(at path: String) -> JSONValue? {
        var current: JSONValue? = self
        for key in path.split(separator: ".") {
            current = current?.child(String(key))
        }
        return current
    }

    func number(_ paths: String...) -> Double? {
        for p in paths {
            if let v = value(at: p)?.double { return v }
        }
        return nil
    }

    func text(_ paths: String...) -> String? {
        for p in paths {
            if let v = value(at: p)?.string?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty { return v }
        }
        return nil
    }

    func flag(_ paths: String...) -> Bool? {
        for p in paths {
            guard let v = value(at: p) else { continue }
            if let b = v.bool { return b }
            if let d = v.double { return d != 0 }
            if let s = v.string?.lowercased() {
                if ["true", "yes", "1", "on"].contains(s) { return true }
                if ["false", "no", "0", "off"].contains(s) { return false }
            }
        }
        return nil
    }

    /// Finds the first array under `data.<key>`, `<key>`, `data`, or the root.
    func list(_ keys: String...) -> [JSONValue] {
        for key in keys {
            if let a = child("data")?.array(key) { return a }
            if let a = array(key) { return a }
        }
        return child("data")?.array ?? array ?? []
    }
}

// MARK: - Car

struct TMCar: Identifiable, Hashable, Codable {
    let id: Int
    var name: String
    var model: String?
    var trim: String?
    var vin: String?
    var exteriorColor: String?
    var wheelType: String?
    var efficiency: Double?

    var displayModel: String {
        let m = model.map { "Model \($0)" } ?? "Tesla"
        if let trim, !trim.isEmpty { return "\(m) \(trim)" }
        return m
    }

    static func parseList(_ json: JSONValue) -> [TMCar] {
        let items = json.list("cars", "vehicles")
        let list = items.isEmpty ? [json.child("data")?.child("car") ?? json] : items
        return list.compactMap { item in
            guard let id = item.number("car_id", "id", "vehicle_id").map(Int.init), id >= 0 else { return nil }
            return TMCar(
                id: id,
                name: item.text("name", "car_name", "display_name") ?? "Car \(id)",
                model: item.text("car_details.model", "model"),
                trim: item.text("car_details.trim_badging", "trim_badging"),
                vin: item.text("car_details.vin", "vin"),
                exteriorColor: item.text("car_exterior.exterior_color", "exterior_color"),
                wheelType: item.text("car_exterior.wheel_type", "wheel_type"),
                efficiency: item.number("car_details.efficiency", "efficiency")
            )
        }
    }
}

// MARK: - Live status

struct TMStatus: Hashable, Codable {
    var displayName: String?
    var state: String?
    var stateSince: Date?
    var odometerKm: Double?

    var healthy: Bool?
    var locked: Bool?
    var sentryMode: Bool?
    var windowsOpen: Bool?
    var doorsOpen: Bool?
    var trunkOpen: Bool?
    var frunkOpen: Bool?
    var userPresent: Bool?

    var geofence: String?
    var latitude: Double?
    var longitude: Double?

    var version: String?
    var updateAvailable: Bool?
    var updateVersion: String?

    var shiftState: String?
    var powerKW: Double?
    var speedKmh: Double?
    var heading: Double?
    var elevation: Double?

    var climateOn: Bool?
    var insideTempC: Double?
    var outsideTempC: Double?
    var preconditioning: Bool?

    var estRangeKm: Double?
    var ratedRangeKm: Double?
    var idealRangeKm: Double?
    var batteryLevel: Double?
    var usableBatteryLevel: Double?

    var pluggedIn: Bool?
    var chargingState: String?
    var chargeEnergyAdded: Double?
    var chargeLimitSoc: Double?
    var chargePortOpen: Bool?
    var chargerCurrent: Double?
    var chargerPhases: Double?
    var chargerPowerKW: Double?
    var chargerVoltage: Double?
    var timeToFullHours: Double?
    var scheduledChargingStart: Date?

    var tpms: [Double?] = [nil, nil, nil, nil]      // FL, FR, RL, RR
    var tpmsWarnings: [Bool] = [false, false, false, false]
    var tpmsUnit: String = "bar"

    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude, !(latitude == 0 && longitude == 0) else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var isCharging: Bool {
        let s = chargingState?.lowercased() ?? ""
        return s == "charging" || s == "starting" || state?.lowercased() == "charging"
    }

    var isDriving: Bool {
        if state?.lowercased() == "driving" { return true }
        if let s = shiftState?.uppercased(), ["D", "R", "N"].contains(s) { return true }
        return false
    }

    static func parse(_ json: JSONValue) -> TMStatus {
        let units = TMUnits(json: json)
        let s = json.child("data")?.child("status") ?? json.child("status") ?? json.child("data") ?? json

        var st = TMStatus()
        st.displayName = s.text("display_name")
        st.state = s.text("state", "vehicle_state")
        st.stateSince = TMDate.parse(s.text("state_since"))
        st.odometerKm = units.km(s.number("odometer"))

        st.healthy = s.flag("car_status.healthy", "healthy")
        st.locked = s.flag("car_status.locked", "locked")
        st.sentryMode = s.flag("car_status.sentry_mode", "sentry_mode")
        st.windowsOpen = s.flag("car_status.windows_open", "windows_open")
        st.doorsOpen = s.flag("car_status.doors_open", "doors_open")
        st.trunkOpen = s.flag("car_status.trunk_open", "trunk_open")
        st.frunkOpen = s.flag("car_status.frunk_open", "frunk_open")
        st.userPresent = s.flag("car_status.is_user_present", "is_user_present")

        st.geofence = s.text("car_geodata.geofence", "geofence")
        st.latitude = s.number("car_geodata.location.latitude", "car_geodata.latitude", "latitude")
        st.longitude = s.number("car_geodata.location.longitude", "car_geodata.longitude", "longitude")

        st.version = s.text("car_versions.version", "version", "car_version")
        st.updateAvailable = s.flag("car_versions.update_available", "update_available")
        st.updateVersion = s.text("car_versions.update_version", "update_version")

        st.shiftState = s.text("driving_details.shift_state", "shift_state")
        st.powerKW = s.number("driving_details.power", "power")
        st.speedKmh = units.kmh(s.number("driving_details.speed", "speed"))
        st.heading = s.number("driving_details.heading", "heading")
        st.elevation = s.number("driving_details.elevation", "elevation")

        st.climateOn = s.flag("climate_details.is_climate_on", "is_climate_on")
        st.insideTempC = units.celsius(s.number("climate_details.inside_temp", "inside_temp"))
        st.outsideTempC = units.celsius(s.number("climate_details.outside_temp", "outside_temp"))
        st.preconditioning = s.flag("climate_details.is_preconditioning", "is_preconditioning")

        st.estRangeKm = units.km(s.number("battery_details.est_battery_range", "est_battery_range"))
        st.ratedRangeKm = units.km(s.number("battery_details.rated_battery_range", "rated_battery_range"))
        st.idealRangeKm = units.km(s.number("battery_details.ideal_battery_range", "ideal_battery_range"))
        st.batteryLevel = s.number("battery_details.battery_level", "battery_level")
        st.usableBatteryLevel = s.number("battery_details.usable_battery_level", "usable_battery_level")

        st.pluggedIn = s.flag("charging_details.plugged_in", "plugged_in")
        st.chargingState = s.text("charging_details.charging_state", "charging_state")
        st.chargeEnergyAdded = s.number("charging_details.charge_energy_added", "charge_energy_added")
        st.chargeLimitSoc = s.number("charging_details.charge_limit_soc", "charge_limit_soc")
        st.chargePortOpen = s.flag("charging_details.charge_port_door_open", "charge_port_door_open")
        st.chargerCurrent = s.number("charging_details.charger_actual_current", "charger_actual_current")
        st.chargerPhases = s.number("charging_details.charger_phases", "charger_phases")
        st.chargerPowerKW = s.number("charging_details.charger_power", "charger_power")
        st.chargerVoltage = s.number("charging_details.charger_voltage", "charger_voltage")
        st.timeToFullHours = s.number("charging_details.time_to_full_charge", "time_to_full_charge")
        st.scheduledChargingStart = TMDate.parse(s.text("charging_details.scheduled_charging_start_time"))

        let corners = ["fl", "fr", "rl", "rr"]
        st.tpms = corners.map { s.number("tpms_details.tpms_pressure_\($0)", "tpms_pressure_\($0)") }
        st.tpmsWarnings = corners.map { s.flag("tpms_details.tpms_soft_warning_\($0)", "tpms_soft_warning_\($0)") ?? false }
        let pressureUnit = json.text("data.units.unit_of_pressure", "units.unit_of_pressure")
        st.tpmsUnit = pressureUnit?.lowercased() == "psi" ? "psi" : "bar"
        return st
    }
}

// MARK: - Charges

struct TMCharge: Identifiable, Hashable, Codable {
    let id: Int
    var start: Date?
    var end: Date?
    var address: String?
    var energyAdded: Double?
    var energyUsed: Double?
    var cost: Double?
    var durationMin: Double?
    var startSoc: Double?
    var endSoc: Double?
    var rangeAddedKm: Double?
    var outsideTempC: Double?
    var odometerKm: Double?
    var latitude: Double?
    var longitude: Double?
    /// Filled from the detail endpoint; nil in list responses.
    var isFastCharger: Bool?
    var fastChargerBrand: String?
    var maxPowerKW: Double?

    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Charging efficiency (energy into the battery ÷ energy drawn from the grid).
    var efficiency: Double? {
        guard let a = energyAdded, let u = energyUsed, u > 0, a > 0 else { return nil }
        return min(a / u, 1.0)
    }

    var costPerKWh: Double? {
        guard let cost, let e = energyUsed ?? energyAdded, e > 0 else { return nil }
        return cost / e
    }

    var averagePowerKW: Double? {
        guard let e = energyAdded, let m = durationMin, m > 0 else { return nil }
        return e / (m / 60)
    }

    /// DC fast charge heuristic when the detail endpoint hasn't been loaded.
    var likelyDC: Bool {
        if let isFastCharger { return isFastCharger }
        if let p = maxPowerKW { return p > 22 }
        return (averagePowerKW ?? 0) > 22
    }

    /// TeslaMateApi's charges query returns `COALESCE(cost, 0)`, so a charge with no
    /// configured cost arrives as 0. Treat that (and any non-positive value) as
    /// "no recorded cost" so summaries fall back to the home-rate estimate.
    /// A genuinely free session can't be told apart and is estimated too.
    static func normalizedCost(_ cost: Double?) -> Double? {
        guard let cost, cost > 0 else { return nil }
        return cost
    }

    /// Same normalization for charges saved before it existed (offline cache).
    func normalizingCost() -> TMCharge {
        var copy = self
        copy.cost = Self.normalizedCost(cost)
        return copy
    }

    /// Range added, in the API's distance unit. TeslaMateApi reports
    /// `range_rated` / `range_ideal` as `{start_range, end_range}`; older or other
    /// backends may send `range_added` directly.
    static func rangeAdded(_ item: JSONValue) -> Double? {
        for key in ["range_rated", "range_ideal"] {
            if let start = item.number("\(key).start_range"), let end = item.number("\(key).end_range") {
                return max(end - start, 0)
            }
        }
        return item.number("range_rated.range_added", "range_ideal.range_added", "range_added")
    }

    static func parse(_ item: JSONValue, units: TMUnits) -> TMCharge? {
        guard let id = item.number("charge_id", "id", "charging_process_id").map(Int.init), id >= 0 else { return nil }
        return TMCharge(
            id: id,
            start: TMDate.parse(item.text("start_date", "started_at")),
            end: TMDate.parse(item.text("end_date", "ended_at")),
            address: item.text("address", "geofence", "location"),
            energyAdded: item.number("charge_energy_added", "energy_added"),
            energyUsed: item.number("charge_energy_used", "energy_used"),
            cost: normalizedCost(item.number("cost")),
            durationMin: item.number("duration_min"),
            startSoc: item.number("battery_details.start_battery_level", "start_battery_level"),
            endSoc: item.number("battery_details.end_battery_level", "end_battery_level"),
            rangeAddedKm: units.km(rangeAdded(item)),
            outsideTempC: units.celsius(item.number("outside_temp_avg")),
            odometerKm: units.km(item.number("odometer")),
            latitude: item.number("latitude", "position.latitude"),
            longitude: item.number("longitude", "position.longitude"),
            isFastCharger: nil,
            fastChargerBrand: nil,
            maxPowerKW: item.number("charge_power_max", "max_power")
        )
    }
}

struct TMChargePoint: Identifiable, Hashable {
    let id: Int
    var date: Date?
    var batteryLevel: Double?
    var energyAdded: Double?
    var powerKW: Double?
    var current: Double?
    var voltage: Double?
    var phases: Double?
    var outsideTempC: Double?
    var batteryHeaterOn: Bool?
    var fastChargerPresent: Bool?
    var fastChargerBrand: String?
    var fastChargerType: String?
    var cable: String?

    static func parseList(_ charge: JSONValue, units: TMUnits) -> [TMChargePoint] {
        (charge.array("charge_details") ?? []).enumerated().map { index, p in
            TMChargePoint(
                id: p.number("detail_id").map(Int.init) ?? index,
                date: TMDate.parse(p.text("date")),
                batteryLevel: p.number("battery_level"),
                energyAdded: p.number("charge_energy_added"),
                powerKW: p.number("charger_details.charger_power", "charger_power"),
                current: p.number("charger_details.charger_actual_current", "charger_actual_current"),
                voltage: p.number("charger_details.charger_voltage", "charger_voltage"),
                phases: p.number("charger_details.charger_phases", "charger_phases"),
                outsideTempC: units.celsius(p.number("outside_temp")),
                batteryHeaterOn: p.flag("battery_info.battery_heater_on", "battery_heater_on"),
                fastChargerPresent: p.flag("fast_charger_info.fast_charger_present", "fast_charger_present"),
                fastChargerBrand: p.text("fast_charger_info.fast_charger_brand", "fast_charger_brand"),
                fastChargerType: p.text("fast_charger_info.fast_charger_type", "fast_charger_type"),
                cable: p.text("conn_charge_cable")
            )
        }
        .sorted { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
    }
}

// MARK: - Drives

struct TMDrive: Identifiable, Hashable, Codable {
    let id: Int
    var start: Date?
    var end: Date?
    var startAddress: String?
    var endAddress: String?
    var distanceKm: Double?
    var durationMin: Double?
    var speedMaxKmh: Double?
    var speedAvgKmh: Double?
    var powerMaxKW: Double?
    var powerMinKW: Double?
    var startSoc: Double?
    var endSoc: Double?
    var rangeUsedKm: Double?
    var outsideTempC: Double?
    var insideTempC: Double?
    var energyKWh: Double?
    var consumptionWhKm: Double?
    var odometerStartKm: Double?
    var odometerEndKm: Double?

    /// Energy estimate when the API omits `energy_consumed_net`.
    func energy(fallbackWhPerKm: Double) -> Double? {
        if let energyKWh, energyKWh > 0 { return energyKWh }
        guard let d = distanceKm, d > 0 else { return nil }
        let rate = consumptionWhKm ?? fallbackWhPerKm
        return d * rate / 1000
    }

    static func parse(_ item: JSONValue, units: TMUnits) -> TMDrive? {
        guard let id = item.number("drive_id", "id").map(Int.init), id >= 0 else { return nil }
        let odoStart = units.km(item.number("odometer_details.odometer_start", "start_km"))
        let odoEnd = units.km(item.number("odometer_details.odometer_end", "end_km"))
        var distance = units.km(item.number("odometer_details.odometer_distance", "distance"))
        if distance == nil, let a = odoStart, let b = odoEnd { distance = max(0, b - a) }
        return TMDrive(
            id: id,
            start: TMDate.parse(item.text("start_date", "started_at")),
            end: TMDate.parse(item.text("end_date", "ended_at")),
            startAddress: item.text("start_address", "start_geofence"),
            endAddress: item.text("end_address", "end_geofence"),
            distanceKm: distance,
            durationMin: item.number("duration_min"),
            speedMaxKmh: units.kmh(item.number("speed_max")),
            speedAvgKmh: units.kmh(item.number("speed_avg")),
            powerMaxKW: item.number("power_max"),
            powerMinKW: item.number("power_min"),
            startSoc: item.number("battery_details.start_battery_level", "start_battery_level"),
            endSoc: item.number("battery_details.end_battery_level", "end_battery_level"),
            rangeUsedKm: units.km(item.number("range_rated.range_diff", "range_ideal.range_diff")),
            outsideTempC: units.celsius(item.number("outside_temp_avg")),
            insideTempC: units.celsius(item.number("inside_temp_avg")),
            energyKWh: item.number("energy_consumed_net", "energy_used"),
            consumptionWhKm: units.whPerKm(item.number("consumption_net", "consumption")),
            odometerStartKm: odoStart,
            odometerEndKm: odoEnd
        )
    }
}

struct TMDrivePoint: Identifiable, Hashable {
    let id: Int
    var date: Date?
    var latitude: Double
    var longitude: Double
    var speedKmh: Double?
    var powerKW: Double?
    var elevation: Double?
    var batteryLevel: Double?
    var outsideTempC: Double?

    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }

    static func parseList(_ drive: JSONValue, units: TMUnits) -> [TMDrivePoint] {
        (drive.array("drive_details") ?? []).enumerated().compactMap { index, p in
            guard let lat = p.number("latitude"), let lon = p.number("longitude") else { return nil }
            return TMDrivePoint(
                id: p.number("detail_id").map(Int.init) ?? index,
                date: TMDate.parse(p.text("date")),
                latitude: lat,
                longitude: lon,
                speedKmh: units.kmh(p.number("speed")),
                powerKW: p.number("power"),
                elevation: p.number("elevation"),
                batteryLevel: p.number("battery_level"),
                outsideTempC: units.celsius(p.number("climate_info.outside_temp", "outside_temp"))
            )
        }
        .sorted { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
    }
}

// MARK: - Battery health

struct TMBatteryHealth: Hashable, Codable {
    var maxRangeKm: Double?
    var currentRangeKm: Double?
    var maxCapacityKWh: Double?
    var currentCapacityKWh: Double?
    var ratedEfficiency: Double?
    var healthPercent: Double?
    /// True when the values were derived on-device from charge history.
    var isEstimated = false

    var degradationPercent: Double? { healthPercent.map { max(0, 100 - $0) } }

    static func parse(_ json: JSONValue) -> TMBatteryHealth? {
        let units = TMUnits(json: json)
        let b = json.child("data")?.child("battery_health") ?? json.child("battery_health") ?? json.child("data") ?? json
        var h = TMBatteryHealth(
            maxRangeKm: units.km(b.number("max_range", "range_new", "max_rated_range")),
            currentRangeKm: units.km(b.number("current_range", "range_current", "current_rated_range")),
            maxCapacityKWh: b.number("max_capacity", "capacity_new", "usable_capacity_new"),
            currentCapacityKWh: b.number("current_capacity", "capacity_current", "usable_capacity_now"),
            ratedEfficiency: b.number("rated_efficiency", "efficiency"),
            healthPercent: b.number("battery_health_percentage", "battery_health", "health_percent")
        )
        if h.healthPercent == nil, let c = h.currentCapacityKWh, let m = h.maxCapacityKWh, m > 0 {
            h.healthPercent = c / m * 100
        }
        if h.healthPercent == nil, let c = h.currentRangeKm, let m = h.maxRangeKm, m > 0 {
            h.healthPercent = c / m * 100
        }
        guard h.healthPercent != nil || h.currentCapacityKWh != nil else { return nil }
        return h
    }

    /// Estimates usable capacity from larger charge sessions:
    /// capacity ≈ energy added ÷ (SoC gained ÷ 100). The first 10% of sessions
    /// by date establish the "new" baseline, the most recent 10% the current value.
    static func estimate(from charges: [TMCharge]) -> TMBatteryHealth? {
        let samples: [(Date, Double)] = charges.compactMap { c in
            guard let d = c.start, let a = c.energyAdded, let s = c.startSoc, let e = c.endSoc else { return nil }
            let gained = e - s
            guard gained >= 20, a > 5 else { return nil }
            return (d, a / (gained / 100))
        }
        .sorted { $0.0 < $1.0 }
        guard samples.count >= 3 else { return nil }
        let slice = max(1, samples.count / 10)
        let early = samples.prefix(slice).map(\.1)
        let late = samples.suffix(slice).map(\.1)
        let maxCap = max(early.reduce(0, +) / Double(early.count), samples.map(\.1).max() ?? 0)
        let curCap = late.reduce(0, +) / Double(late.count)
        guard maxCap > 0 else { return nil }
        return TMBatteryHealth(
            maxRangeKm: nil,
            currentRangeKm: nil,
            maxCapacityKWh: maxCap,
            currentCapacityKWh: curCap,
            ratedEfficiency: nil,
            healthPercent: min(100, curCap / maxCap * 100),
            isEstimated: true
        )
    }
}

// MARK: - Software updates

struct TMUpdate: Identifiable, Hashable, Codable {
    let id: Int
    var start: Date?
    var end: Date?
    var version: String

    var installMinutes: Double? {
        guard let start, let end else { return nil }
        return end.timeIntervalSince(start) / 60
    }

    static func parseList(_ json: JSONValue) -> [TMUpdate] {
        json.list("updates").compactMap { u in
            guard let version = u.text("version") else { return nil }
            let id = u.number("update_id", "id").map(Int.init) ?? version.hashValue
            return TMUpdate(id: id, start: TMDate.parse(u.text("start_date")), end: TMDate.parse(u.text("end_date")), version: version)
        }
        .sorted { ($0.start ?? .distantPast) > ($1.start ?? .distantPast) }
    }
}

// MARK: - Global settings

struct TMGlobalSettings: Hashable, Codable {
    var unitOfLength: String?
    var unitOfTemperature: String?
    var preferredRange: String?
    var language: String?
    var baseURL: String?
    var grafanaURL: String?

    static func parse(_ json: JSONValue) -> TMGlobalSettings {
        let s = json.child("data")?.child("settings") ?? json.child("settings") ?? json
        return TMGlobalSettings(
            unitOfLength: s.text("teslamate_units.unit_of_length", "unit_of_length"),
            unitOfTemperature: s.text("teslamate_units.unit_of_temperature", "unit_of_temperature"),
            preferredRange: s.text("teslamate_webgui.preferred_range", "preferred_range"),
            language: s.text("teslamate_webgui.language", "language"),
            baseURL: s.text("teslamate_urls.base_url", "base_url"),
            grafanaURL: s.text("teslamate_urls.grafana_url", "grafana_url")
        )
    }
}

// MARK: - Timeline (drives, charges, and parked gaps with vampire drain)

struct TMTimelineEvent: Identifiable, Hashable {
    enum Kind: String, Hashable { case drive, charge, parked }

    let id: String
    let kind: Kind
    let start: Date
    let end: Date
    var title: String
    var subtitle: String?
    var startSoc: Double?
    var endSoc: Double?
    var driveID: Int?
    var chargeID: Int?

    var duration: TimeInterval { max(0, end.timeIntervalSince(start)) }

    /// Battery % lost while parked (positive = drain).
    var drainPercent: Double? {
        guard kind == .parked, let s = startSoc, let e = endSoc else { return nil }
        return s - e
    }

    var drainPercentPerDay: Double? {
        guard let d = drainPercent, duration >= 3600 else { return nil }
        return d / (duration / 86_400)
    }
}

enum TMTimelineBuilder {
    /// Merges drives and charges, and inserts a parked interval between any two
    /// consecutive events separated by at least `minParkedMinutes`.
    static func build(drives: [TMDrive], charges: [TMCharge], minParkedMinutes: Double = 15) -> [TMTimelineEvent] {
        var events: [TMTimelineEvent] = []
        for d in drives {
            guard let s = d.start else { continue }
            let from = d.startAddress ?? "Unknown"
            let to = d.endAddress ?? "Unknown"
            events.append(TMTimelineEvent(
                id: "d\(d.id)", kind: .drive, start: s, end: d.end ?? s,
                title: from == to ? from : "\(from) → \(to)",
                subtitle: nil, startSoc: d.startSoc, endSoc: d.endSoc, driveID: d.id
            ))
        }
        for c in charges {
            guard let s = c.start else { continue }
            events.append(TMTimelineEvent(
                id: "c\(c.id)", kind: .charge, start: s, end: c.end ?? s,
                title: c.address ?? "Charging",
                subtitle: nil, startSoc: c.startSoc, endSoc: c.endSoc, chargeID: c.id
            ))
        }
        events.sort { $0.start < $1.start }

        var out: [TMTimelineEvent] = []
        for (i, e) in events.enumerated() {
            if i > 0 {
                let prev = events[i - 1]
                let gap = e.start.timeIntervalSince(prev.end)
                if gap >= minParkedMinutes * 60 {
                    let location: String
                    switch prev.kind {
                    case .drive: location = drives.first { $0.id == prev.driveID }?.endAddress ?? "Parked"
                    default: location = prev.title
                    }
                    out.append(TMTimelineEvent(
                        id: "p\(prev.id)-\(e.id)", kind: .parked, start: prev.end, end: e.start,
                        title: location, subtitle: nil, startSoc: prev.endSoc, endSoc: e.startSoc
                    ))
                }
            }
            out.append(e)
        }
        return out.sorted { $0.start > $1.start }
    }
}

// MARK: - Period summary

enum TMPeriod: String, CaseIterable, Identifiable {
    case day = "24h", week = "7d", month = "30d", quarter = "90d", year = "1y"

    var id: String { rawValue }

    var days: Int {
        switch self {
        case .day: return 1
        case .week: return 7
        case .month: return 30
        case .quarter: return 90
        case .year: return 365
        }
    }

    var title: String {
        switch self {
        case .day: return "Last 24 hours"
        case .week: return "Last 7 days"
        case .month: return "Last 30 days"
        case .quarter: return "Last 90 days"
        case .year: return "Last 12 months"
        }
    }
}

struct TMCostSettings: Hashable {
    var homeRatePerKWh: Double
    var gasPricePerGallon: Double
    var iceMPG: Double
    var fallbackWhPerKm: Double

    /// Electricity cost for `kWh` at the home rate.
    func electricityCost(kWh: Double) -> Double { kWh * homeRatePerKWh }

    /// What the same distance would have cost in a gas car.
    func gasCost(km: Double) -> Double {
        guard iceMPG > 0 else { return 0 }
        return km / TMFormat.kmPerMile / iceMPG * gasPricePerGallon
    }
}

struct TMPeriodSummary {
    var drives: [TMDrive]
    var charges: [TMCharge]
    var parked: [TMTimelineEvent]
    var settings: TMCostSettings

    var driveCount: Int { drives.count }
    var distanceKm: Double { drives.compactMap(\.distanceKm).reduce(0, +) }
    var drivingMinutes: Double { drives.compactMap(\.durationMin).reduce(0, +) }
    var energyUsedKWh: Double { drives.compactMap { $0.energy(fallbackWhPerKm: settings.fallbackWhPerKm) }.reduce(0, +) }
    var averageWhPerKm: Double? { distanceKm > 1 ? energyUsedKWh * 1000 / distanceKm : nil }
    var maxSpeedKmh: Double? { drives.compactMap(\.speedMaxKmh).max() }
    var longestDriveKm: Double? { drives.compactMap(\.distanceKm).max() }

    var chargeCount: Int { charges.count }
    var energyAddedKWh: Double { charges.compactMap(\.energyAdded).reduce(0, +) }
    var energyDrawnKWh: Double { charges.compactMap { $0.energyUsed ?? $0.energyAdded }.reduce(0, +) }
    var chargingMinutes: Double { charges.compactMap(\.durationMin).reduce(0, +) }
    var dcShare: Double? {
        let total = energyAddedKWh
        guard total > 0 else { return nil }
        let dc = charges.filter(\.likelyDC).compactMap(\.energyAdded).reduce(0, +)
        return dc / total
    }

    /// Recorded cost where TeslaMate has it; home-rate estimate otherwise.
    var chargingCost: Double {
        charges.reduce(0) { sum, c in
            if let cost = c.cost { return sum + cost }
            return sum + settings.electricityCost(kWh: c.energyUsed ?? c.energyAdded ?? 0)
        }
    }

    var hasEstimatedCosts: Bool { charges.contains { $0.cost == nil } }

    var costPerKWh: Double? { energyDrawnKWh > 0 ? chargingCost / energyDrawnKWh : nil }

    var driveElectricityCost: Double {
        let rate = costPerKWh ?? settings.homeRatePerKWh
        return energyUsedKWh * rate
    }

    var gasEquivalentCost: Double { settings.gasCost(km: distanceKm) }
    var gasSavings: Double { gasEquivalentCost - driveElectricityCost }

    var parkedHours: Double { parked.map(\.duration).reduce(0, +) / 3600 }
    var vampireDrainPercent: Double { parked.compactMap(\.drainPercent).filter { $0 > 0 }.reduce(0, +) }
    var vampireDrainPerDay: Double? {
        guard parkedHours >= 6 else { return nil }
        return vampireDrainPercent / (parkedHours / 24)
    }

    struct DayBucket: Identifiable {
        let day: Date
        var distanceKm: Double = 0
        var energyAddedKWh: Double = 0
        var energyUsedKWh: Double = 0
        var id: Date { day }
    }

    func dailyBuckets(calendar: Calendar = .current) -> [DayBucket] {
        var map: [Date: DayBucket] = [:]
        for d in drives {
            guard let s = d.start else { continue }
            let key = calendar.startOfDay(for: s)
            var b = map[key] ?? DayBucket(day: key)
            b.distanceKm += d.distanceKm ?? 0
            b.energyUsedKWh += d.energy(fallbackWhPerKm: settings.fallbackWhPerKm) ?? 0
            map[key] = b
        }
        for c in charges {
            guard let s = c.start else { continue }
            let key = calendar.startOfDay(for: s)
            var b = map[key] ?? DayBucket(day: key)
            b.energyAddedKWh += c.energyAdded ?? 0
            map[key] = b
        }
        return map.values.sorted { $0.day < $1.day }
    }
}

// MARK: - Formatting

enum TMFormat {
    static let kmPerMile = 1.609344

    static func distance(_ km: Double?, miles: Bool, digits: Int = 1) -> String {
        guard let km else { return "—" }
        let v = miles ? km / kmPerMile : km
        return String(format: "%.\(digits)f %@", v, miles ? "mi" : "km")
    }

    static func speed(_ kmh: Double?, miles: Bool) -> String {
        guard let kmh else { return "—" }
        return miles ? String(format: "%.0f mph", kmh / kmPerMile) : String(format: "%.0f km/h", kmh)
    }

    static func consumption(_ whPerKm: Double?, miles: Bool) -> String {
        guard let whPerKm else { return "—" }
        return miles ? String(format: "%.0f Wh/mi", whPerKm * kmPerMile) : String(format: "%.0f Wh/km", whPerKm)
    }

    static func temperature(_ c: Double?, fahrenheit: Bool) -> String {
        guard let c else { return "—" }
        return fahrenheit ? String(format: "%.0f°F", c * 9 / 5 + 32) : String(format: "%.0f°C", c)
    }

    static func energy(_ kWh: Double?, digits: Int = 1) -> String {
        guard let kWh else { return "—" }
        return String(format: "%.\(digits)f kWh", kWh)
    }

    static func percent(_ v: Double?) -> String {
        guard let v else { return "—" }
        return "\(Int(v.rounded()))%"
    }

    static func currency(_ v: Double?) -> String {
        guard let v else { return "—" }
        return v.formatted(.currency(code: Locale.current.currency?.identifier ?? "USD"))
    }

    static func duration(minutes: Double?) -> String {
        guard let minutes, minutes >= 0 else { return "—" }
        let total = Int(minutes.rounded())
        if total < 60 { return "\(total) min" }
        let h = total / 60, m = total % 60
        if h < 48 { return m == 0 ? "\(h) h" : "\(h) h \(m) min" }
        return "\(h / 24) d \(h % 24) h"
    }

    static func duration(_ interval: TimeInterval) -> String { duration(minutes: interval / 60) }
}

// MARK: - Tonight check

/// One item on the "Tonight" checklist, derived from live status.
struct TMTonightCheck: Identifiable, Hashable {
    enum Kind: String { case plug, limit, locked, openings, tires, software }

    let kind: Kind
    let title: String
    let detail: String
    let done: Bool

    var id: String { kind.rawValue }

    var systemImage: String {
        switch kind {
        case .plug:     return "powerplug"
        case .limit:    return "slider.horizontal.3"
        case .locked:   return "lock"
        case .openings: return "door.left.hand.closed"
        case .tires:    return "circle.circle"
        case .software: return "arrow.down.circle"
        }
    }

    /// Builds the checklist. Items whose data TeslaMateApi didn't report are left out.
    static func make(_ s: TMStatus) -> [TMTonightCheck] {
        var checks: [TMTonightCheck] = []
        let level = s.batteryLevel
        let limit = s.chargeLimitSoc

        if s.pluggedIn != nil || s.isCharging || level != nil {
            let charged = level.map { $0 >= (limit ?? 80) - 1 } ?? false
            let done = s.isCharging || s.pluggedIn == true || charged
            let detail: String
            if s.isCharging {
                detail = "Charging" + (s.chargerPowerKW.map { String(format: " at %.0f kW", $0) } ?? "")
            } else if s.pluggedIn == true {
                detail = "Plugged in and ready"
            } else if charged {
                detail = "Charged enough at \(TMFormat.percent(level))"
            } else {
                detail = "Battery \(TMFormat.percent(level))" + (limit.map { " · limit \(Int($0))%" } ?? "")
            }
            checks.append(TMTonightCheck(kind: .plug, title: "Plugged in", detail: detail, done: done))
        }

        if let limit {
            let done = limit <= 90
            checks.append(TMTonightCheck(
                kind: .limit,
                title: "Daily charge limit",
                detail: done ? "Set to \(Int(limit))%" : "Set to \(Int(limit))%. 90% or lower is easier on the battery day to day",
                done: done
            ))
        }

        if let locked = s.locked {
            let detail = locked ? (s.sentryMode == true ? "Locked · Sentry Mode on" : "Locked") : "Unlocked"
            checks.append(TMTonightCheck(kind: .locked, title: "Locked", detail: detail, done: locked))
        }

        let openingFlags: [(String, Bool?)] = [("Doors", s.doorsOpen), ("Windows", s.windowsOpen), ("Trunk", s.trunkOpen), ("Frunk", s.frunkOpen)]
        if openingFlags.contains(where: { $0.1 != nil }) {
            let open = openingFlags.filter { $0.1 == true }.map { $0.0 }
            checks.append(TMTonightCheck(
                kind: .openings,
                title: "All closed",
                detail: open.isEmpty ? "Doors, windows and trunks" : "Open: " + open.joined(separator: ", "),
                done: open.isEmpty
            ))
        }

        if s.tpms.contains(where: { $0 != nil }) {
            let names = ["front left", "front right", "rear left", "rear right"]
            let flagged = zip(names, s.tpmsWarnings).filter { $0.1 }.map { $0.0 }
            checks.append(TMTonightCheck(
                kind: .tires,
                title: "Tire pressure",
                detail: flagged.isEmpty ? "All four look fine" : "Check " + flagged.joined(separator: ", "),
                done: flagged.isEmpty
            ))
        }

        if let update = s.updateAvailable {
            checks.append(TMTonightCheck(
                kind: .software,
                title: "Software",
                detail: update ? "Update \(s.updateVersion ?? "") is ready to install" : "Up to date",
                done: !update
            ))
        }
        return checks
    }
}
