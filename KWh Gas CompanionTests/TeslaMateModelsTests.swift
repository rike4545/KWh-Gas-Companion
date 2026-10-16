import Foundation
import Testing
@testable import KWh_Gas_Companion

struct TeslaMateModelsTests {

    private func json(_ text: String) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
    }

    @Test func parsesDrivesAndNormalizesMilesToKilometers() throws {
        let payload = try json("""
        {"data":{"car":{"car_id":1},"drives":[{"drive_id":5,"start_date":"2021-05-20T13:55:13+02:00",
        "end_date":"2021-05-20T14:10:00+02:00","start_address":"A","end_address":"B",
        "odometer_details":{"odometer_start":100,"odometer_end":110,"odometer_distance":10},
        "duration_min":15,"speed_max":60,"battery_details":{"start_battery_level":80,"end_battery_level":77},
        "outside_temp_avg":50,"energy_consumed_net":2.5,"consumption_net":250}],
        "units":{"unit_of_length":"mi","unit_of_temperature":"F"}}}
        """)
        let units = TMUnits(json: payload)
        let drives = payload.list("drives").compactMap { TMDrive.parse($0, units: units) }

        #expect(drives.count == 1)
        let d = try #require(drives.first)
        #expect(d.id == 5)
        #expect(abs((d.distanceKm ?? 0) - 16.09344) < 0.001)
        #expect(abs((d.speedMaxKmh ?? 0) - 96.56064) < 0.001)
        #expect(abs((d.consumptionWhKm ?? 0) - 250 / 1.609344) < 0.001)
        #expect(abs((d.outsideTempC ?? 0) - 10) < 0.001)
        #expect(d.startSoc == 80)
        #expect(d.endSoc == 77)
        #expect(d.start != nil)
    }

    @Test func parsesNestedStatus() throws {
        let payload = try json("""
        {"data":{"status":{"display_name":"Blue","state":"online","odometer":1000,
        "car_status":{"locked":false,"sentry_mode":true},
        "car_geodata":{"geofence":"Home","location":{"latitude":52.1,"longitude":4.3}},
        "car_versions":{"version":"2026.32.5","update_available":true,"update_version":"2026.38.2"},
        "battery_details":{"battery_level":64,"usable_battery_level":62,"rated_battery_range":300},
        "charging_details":{"plugged_in":true,"charging_state":"Charging","charger_power":11,"charge_limit_soc":80},
        "tpms_details":{"tpms_pressure_fl":2.9,"tpms_pressure_rr":2.7}},
        "units":{"unit_of_length":"km","unit_of_temperature":"C"}}}
        """)
        let s = TMStatus.parse(payload)

        #expect(s.displayName == "Blue")
        #expect(s.batteryLevel == 64)
        #expect(s.usableBatteryLevel == 62)
        #expect(s.ratedRangeKm == 300)
        #expect(s.locked == false)
        #expect(s.sentryMode == true)
        #expect(s.geofence == "Home")
        #expect(s.coordinate?.latitude == 52.1)
        #expect(s.isCharging)
        #expect(s.chargeLimitSoc == 80)
        #expect(s.updateAvailable == true)
        #expect(s.tpms[0] == 2.9)
        #expect(s.tpms[1] == nil)
        #expect(s.tpms[3] == 2.7)
    }

    @Test func parsesCarsList() throws {
        let payload = try json("""
        {"data":{"cars":[{"car_id":1,"name":"Blue","car_details":{"model":"3","trim_badging":"P74D","vin":"5YJ3"}},
        {"car_id":2,"name":"Red","car_details":{"model":"Y"}}]}}
        """)
        let cars = TMCar.parseList(payload)
        #expect(cars.map(\.id) == [1, 2])
        #expect(cars[0].displayModel == "Model 3 P74D")
        #expect(cars[1].vin == nil)
    }

    @Test func timelineInsertsParkedGapsWithVampireDrain() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let drive1 = TMDrive(id: 1, start: t0, end: t0.addingTimeInterval(1800), endAddress: "Office", startSoc: 80, endSoc: 75)
        let drive2 = TMDrive(id: 2, start: t0.addingTimeInterval(1800 + 2 * 86_400), end: t0.addingTimeInterval(1800 + 2 * 86_400 + 1800), startSoc: 71, endSoc: 66)

        let events = TMTimelineBuilder.build(drives: [drive1, drive2], charges: [])
        let parked = events.filter { $0.kind == .parked }

        #expect(events.count == 3)
        #expect(parked.count == 1)
        #expect(parked.first?.title == "Office")
        #expect(parked.first?.drainPercent == 4)
        #expect(abs((parked.first?.drainPercentPerDay ?? 0) - 2) < 0.001)
    }

    @Test func periodSummaryComputesGasSavings() {
        let settings = TMCostSettings(homeRatePerKWh: 0.10, gasPricePerGallon: 4.0, iceMPG: 25, fallbackWhPerKm: 150)
        let drive = TMDrive(id: 1, distanceKm: 100 * TMFormat.kmPerMile, energyKWh: 30)
        let charge = TMCharge(id: 1, energyAdded: 30, energyUsed: 33, cost: 3.3)
        let s = TMPeriodSummary(drives: [drive], charges: [charge], parked: [], settings: settings)

        #expect(abs(s.gasEquivalentCost - 16) < 0.001)       // 100 mi / 25 MPG × $4
        #expect(abs((s.costPerKWh ?? 0) - 0.10) < 0.001)
        #expect(abs(s.driveElectricityCost - 3.0) < 0.001)   // 30 kWh × $0.10
        #expect(abs(s.gasSavings - 13) < 0.001)
    }

    @Test func estimatesBatteryHealthFromCharges() throws {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let charges = (0..<10).map { i in
            TMCharge(id: i, start: base.addingTimeInterval(Double(i) * 86_400 * 30),
                     energyAdded: i < 5 ? 40 : 38, startSoc: 30, endSoc: 80)
        }
        let health = try #require(TMBatteryHealth.estimate(from: charges))
        #expect(health.isEstimated)
        #expect(abs((health.maxCapacityKWh ?? 0) - 80) < 0.001)
        #expect(abs((health.currentCapacityKWh ?? 0) - 76) < 0.001)
        #expect(abs((health.healthPercent ?? 0) - 95) < 0.001)
    }

    @Test func clientBuildsAuthHeadersAndPaths() throws {
        let token = String(repeating: "a", count: 32)

        let bearer = try #require(DirectConnectionAPIClient(baseURL: "https://tm.example.com/api/", auth: TeslaMateAuth(mode: .bearer, token: token)))
        let r1 = try bearer.makeRequest(method: "GET", path: "/api/v1/cars")
        #expect(r1.url?.absoluteString == "https://tm.example.com/api/v1/cars")
        #expect(r1.value(forHTTPHeaderField: "Authorization") == "Bearer \(token)")

        let basic = try #require(DirectConnectionAPIClient(baseURL: "https://tm.example.com", auth: TeslaMateAuth(mode: .basic, username: "u", password: "p")))
        let r2 = try basic.makeRequest(method: "GET", path: "/api/v1/cars")
        #expect(r2.value(forHTTPHeaderField: "Authorization") == "Basic dTpw")

        let query = try #require(DirectConnectionAPIClient(baseURL: "https://tm.example.com", auth: TeslaMateAuth(mode: .queryToken, token: "?token=\(token)")))
        let r3 = try query.makeRequest(method: "GET", path: "/api/v1/cars")
        #expect(r3.url?.query == "token=\(token)")
        #expect(r3.value(forHTTPHeaderField: "Authorization") == nil)

        let local = try #require(DirectConnectionAPIClient(baseURL: "192.168.1.20:8080", auth: TeslaMateAuth(mode: .none)))
        #expect(local.baseURL.scheme == "http")
        let remote = try #require(DirectConnectionAPIClient(baseURL: "tm.example.com", auth: TeslaMateAuth(mode: .none)))
        #expect(remote.baseURL.scheme == "https")
    }
    @Test func tonightCheckFlagsOpenItemsAndSkipsMissingData() {
        var s = TMStatus()
        s.batteryLevel = 40
        s.chargeLimitSoc = 100
        s.pluggedIn = false
        s.locked = false
        s.trunkOpen = true
        s.doorsOpen = false

        let checks = TMTonightCheck.make(s)
        #expect(checks.map(\.kind) == [.plug, .limit, .locked, .openings])
        #expect(checks.allSatisfy { !$0.done })
        #expect(checks.first { $0.kind == .openings }?.detail == "Open: Trunk")

        s.pluggedIn = true
        s.chargeLimitSoc = 80
        s.locked = true
        s.trunkOpen = false
        s.updateAvailable = false
        let fixed = TMTonightCheck.make(s)
        #expect(fixed.count == 5)
        #expect(fixed.allSatisfy { $0.done })
    }

    @Test func tonightCheckTreatsChargedCarAsDoneWithoutPlug() {
        var s = TMStatus()
        s.batteryLevel = 80
        s.chargeLimitSoc = 80
        s.pluggedIn = false
        let plug = TMTonightCheck.make(s).first { $0.kind == .plug }
        #expect(plug?.done == true)
        #expect(plug?.detail == "Charged enough at 80%")
    }
    @Test func zeroCostSentinelFallsBackToHomeRate() throws {
        let payload = try json("""
        {"data":{"charges":[{"charge_id":7,"cost":0,"charge_energy_added":30,"charge_energy_used":33}],
        "units":{"unit_of_length":"km"}}}
        """)
        let units = TMUnits(json: payload)
        let charge = try #require(payload.list("charges").compactMap { TMCharge.parse($0, units: units) }.first)
        #expect(charge.cost == nil)
        #expect(TMCharge(id: 1, cost: 0).normalizingCost().cost == nil)
        #expect(TMCharge(id: 2, cost: 4.2).normalizingCost().cost == 4.2)

        let settings = TMCostSettings(homeRatePerKWh: 0.10, gasPricePerGallon: 4.0, iceMPG: 25, fallbackWhPerKm: 150)
        let s = TMPeriodSummary(drives: [], charges: [charge], parked: [], settings: settings)
        #expect(abs(s.chargingCost - 3.3) < 0.001)   // 33 kWh × $0.10
        #expect(s.hasEstimatedCosts)
    }

    @Test func rangeAddedComesFromStartAndEndRange() throws {
        let payload = try json("""
        {"data":{"charges":[{"charge_id":8,"range_rated":{"start_range":100,"end_range":160},
        "range_ideal":{"start_range":110,"end_range":175}}],"units":{"unit_of_length":"mi"}}}
        """)
        let units = TMUnits(json: payload)
        let charge = try #require(payload.list("charges").compactMap { TMCharge.parse($0, units: units) }.first)
        #expect(abs((charge.rangeAddedKm ?? 0) - 60 * 1.609344) < 0.001)
    }

    // MARK: Trip tags and efficiency

    private func drive(_ id: Int, km: Double, whKm: Double?, tempC: Double?) -> TMDrive {
        TMDrive(id: id, distanceKm: km, outsideTempC: tempC, energyKWh: nil, consumptionWhKm: whKm)
    }

    @MainActor @Test func tripTagsPersistAndClear() {
        let defaults = UserDefaults(suiteName: "tm.tags.\(UUID().uuidString)")!
        let store = TMTripTagStore(defaults: defaults, key: "tags")
        store.setTag(.work, for: 7)
        #expect(TMTripTagStore(defaults: defaults, key: "tags").tag(for: 7) == .work)
        store.setTag(nil, for: 7)
        #expect(TMTripTagStore(defaults: defaults, key: "tags").tag(for: 7) == nil)
    }

    @Test func tagTotalsSplitWorkPersonalAndUntagged() {
        let drives = [drive(1, km: 10, whKm: 200, tempC: 10), drive(2, km: 30, whKm: 200, tempC: 10), drive(3, km: 5, whKm: 200, tempC: 10)]
        let totals = TMDriveAnalysis.totals(drives: drives, tags: [1: .work, 2: .personal], fallbackWhPerKm: 200)
        #expect(totals[.work]?.distanceKm == 10)
        #expect(totals[.personal]?.distanceKm == 30)
        #expect(totals[Optional<TMTripTag>.none]?.drives == 1)
    }

    @Test func tempBinsWeightByDistanceAndSkipShortOrUnknown() {
        let drives = [
            drive(1, km: 10, whKm: 200, tempC: 2),
            drive(2, km: 30, whKm: 120, tempC: 3),
            drive(3, km: 0.5, whKm: 900, tempC: 3),
            drive(4, km: 20, whKm: 150, tempC: nil),
            drive(5, km: 10, whKm: 160, tempC: -3)
        ]
        let bins = TMDriveAnalysis.tempBins(drives)
        #expect(bins.map(\.lowerC) == [-5, 0])
        let cool = bins.first { $0.lowerC == 0 }
        #expect(cool?.drives == 2)
        #expect(abs((cool?.whPerKm ?? 0) - 140) < 0.001)
    }
}
