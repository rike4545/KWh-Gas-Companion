//
//  TeslaMateDemoData.swift
//  KWh Gas Companion
//
//  Deterministic sample data so people can explore the TeslaMate screens
//  without a server. Values are generated from a fixed seed, so the demo
//  looks the same on every launch.
//

import Foundation

enum TMDemoData {
    struct Bundle {
        var cars: [TMCar]
        var status: TMStatus
        var charges: [TMCharge]
        var drives: [TMDrive]
        var health: TMBatteryHealth
        var updates: [TMUpdate]
    }

    /// Small deterministic PRNG (SplitMix64) so demo data is stable.
    private struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }

    private static let places: [(name: String, lat: Double, lon: Double)] = [
        ("Home", 37.4419, -122.1430),
        ("Office", 37.3875, -122.0575),
        ("Grocery Store", 37.4275, -122.1697),
        ("Gym", 37.4030, -122.1120),
        ("Supercharger Gilroy", 37.0058, -121.5683),
        ("Downtown", 37.7749, -122.4194)
    ]

    static func make(now: Date = Date()) -> Bundle {
        var rng = Seeded(state: 42)
        let car = TMCar(id: 1, name: "Demo Model Y", model: "Y", trim: "Long Range", vin: "7SAYGDEE0PA000000", exteriorColor: "PearlWhite", wheelType: "Gemini19", efficiency: 0.153)

        var drives: [TMDrive] = []
        var charges: [TMCharge] = []
        var soc = 80.0
        var odometer = 18_420.0
        var driveID = 1000
        var chargeID = 500
        let calendar = Calendar.current

        for dayOffset in stride(from: 120, through: 0, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -dayOffset, to: calendar.startOfDay(for: now)) else { continue }
            let weekday = calendar.component(.weekday, from: day)
            let isWeekend = weekday == 1 || weekday == 7
            let tripCount = isWeekend ? Int.random(in: 0...3, using: &rng) : 2
            var hour = isWeekend ? 10.0 : 7.5

            for trip in 0..<tripCount {
                let from = trip % 2 == 0 ? places[0] : places[isWeekend ? 2 + (trip % 2) : 1]
                let to = trip % 2 == 0 ? places[isWeekend ? 2 + Int.random(in: 0...1, using: &rng) : 1] : places[0]
                let isRoadTrip = isWeekend && trip == 0 && (dayOffset / 7) % 3 == 0
                let km = isRoadTrip ? Double.random(in: 170...240, using: &rng) : Double.random(in: 8...28, using: &rng)
                let minutes = km / (isRoadTrip ? 1.6 : 0.75)
                let whKm = Double.random(in: 135...185, using: &rng) + (dayOffset > 60 ? 10 : 0)
                let energy = km * whKm / 1000
                let socUsed = energy / 75 * 100
                guard let start = calendar.date(byAdding: .minute, value: Int(hour * 60), to: day), start < now else { continue }
                let end = start.addingTimeInterval(minutes * 60)
                let endSoc = max(8, soc - socUsed)
                drives.append(TMDrive(
                    id: driveID, start: start, end: end,
                    startAddress: from.name, endAddress: isRoadTrip ? "Downtown" : to.name,
                    distanceKm: km, durationMin: minutes,
                    speedMaxKmh: isRoadTrip ? 128 : Double.random(in: 70...105, using: &rng),
                    speedAvgKmh: km / (minutes / 60), powerMaxKW: Double.random(in: 90...210, using: &rng), powerMinKW: -Double.random(in: 30...60, using: &rng),
                    startSoc: soc.rounded(), endSoc: endSoc.rounded(), rangeUsedKm: km * 1.08,
                    outsideTempC: 12 + Double.random(in: -4...10, using: &rng), insideTempC: 21,
                    energyKWh: energy, consumptionWhKm: whKm,
                    odometerStartKm: odometer, odometerEndKm: odometer + km
                ))
                driveID += 1
                odometer += km
                soc = endSoc
                hour += isWeekend ? 2.5 : 9.5

                if isRoadTrip, soc < 45 {
                    let added = (80 - soc) / 100 * 75
                    let s = end.addingTimeInterval(600)
                    charges.append(TMCharge(
                        id: chargeID, start: s, end: s.addingTimeInterval(22 * 60), address: "Supercharger Gilroy",
                        energyAdded: added, energyUsed: added * 1.03, cost: added * 1.03 * 0.44, durationMin: 22,
                        startSoc: soc.rounded(), endSoc: 80, rangeAddedKm: added / 0.153, outsideTempC: 15, odometerKm: odometer,
                        latitude: places[4].lat, longitude: places[4].lon, isFastCharger: true, fastChargerBrand: "Tesla", maxPowerKW: 182
                    ))
                    chargeID += 1
                    soc = 80
                }
            }

            // Overnight vampire drain, then home charging when below 50%.
            soc = max(5, soc - Double.random(in: 0.3...1.4, using: &rng))
            if soc < 50, dayOffset > 0, let start = calendar.date(byAdding: .hour, value: 23, to: day) {
                let target = 80.0
                let added = (target - soc) / 100 * 75
                let minutes = added / 7.4 * 60
                charges.append(TMCharge(
                    id: chargeID, start: start, end: start.addingTimeInterval(minutes * 60), address: "Home",
                    energyAdded: added, energyUsed: added / 0.9, cost: dayOffset % 9 == 0 ? nil : added / 0.9 * 0.13, durationMin: minutes,
                    startSoc: soc.rounded(), endSoc: target, rangeAddedKm: added / 0.153, outsideTempC: 9, odometerKm: odometer,
                    latitude: places[0].lat, longitude: places[0].lon, isFastCharger: false, fastChargerBrand: nil, maxPowerKW: 7.6
                ))
                chargeID += 1
                soc = target
            }
        }

        var status = TMStatus()
        status.displayName = car.name
        status.state = "asleep"
        status.stateSince = now.addingTimeInterval(-3 * 3600)
        status.odometerKm = odometer
        status.healthy = true
        status.locked = true
        status.sentryMode = false
        status.windowsOpen = false
        status.doorsOpen = false
        status.trunkOpen = false
        status.frunkOpen = false
        status.geofence = "Home"
        status.latitude = places[0].lat
        status.longitude = places[0].lon
        status.version = "2026.32.5"
        status.updateAvailable = true
        status.updateVersion = "2026.38.2"
        status.climateOn = false
        status.insideTempC = 19
        status.outsideTempC = 14
        status.batteryLevel = soc.rounded()
        status.usableBatteryLevel = soc.rounded() - 1
        status.ratedRangeKm = soc / 100 * 500
        status.estRangeKm = soc / 100 * 455
        status.idealRangeKm = soc / 100 * 500
        status.pluggedIn = true
        status.chargingState = "Stopped"
        status.chargeLimitSoc = 80
        status.tpms = [2.9, 2.9, 2.8, 2.9]
        status.tpmsUnit = "bar"

        let health = TMBatteryHealth(maxRangeKm: 533, currentRangeKm: 507, maxCapacityKWh: 78.1, currentCapacityKWh: 74.3, ratedEfficiency: 0.153, healthPercent: 95.1)

        let versions = ["2026.20.3", "2026.26.1", "2026.32.5"]
        let updates: [TMUpdate] = versions.enumerated().map { i, v in
            let start = now.addingTimeInterval(-Double(100 - i * 35) * 86_400)
            return TMUpdate(id: i + 1, start: start, end: start.addingTimeInterval(Double(26 + i * 4) * 60), version: v)
        }
        .reversed()

        return Bundle(
            cars: [car],
            status: status,
            charges: charges.sorted { ($0.start ?? .distantPast) > ($1.start ?? .distantPast) },
            drives: drives.sorted { ($0.start ?? .distantPast) > ($1.start ?? .distantPast) },
            health: health,
            updates: updates
        )
    }

    static func chargeDetail(id: Int, charges: [TMCharge]) -> (TMCharge?, [TMChargePoint]) {
        guard let c = charges.first(where: { $0.id == id }), let start = c.start,
              let s = c.startSoc, let e = c.endSoc, let minutes = c.durationMin else { return (nil, []) }
        let steps = max(8, Int(minutes / 2))
        let dc = c.likelyDC
        let points: [TMChargePoint] = (0...steps).map { i in
            let t = Double(i) / Double(steps)
            let level = s + (e - s) * t
            // DC taper: peak near low SoC, falling off above ~50%.
            let power = dc ? max(35, min(185, 250 - level * 2.4)) : 7.4
            return TMChargePoint(
                id: i, date: start.addingTimeInterval(minutes * 60 * t), batteryLevel: level.rounded(),
                energyAdded: (c.energyAdded ?? 0) * t, powerKW: power,
                current: dc ? power * 1000 / 380 : 32, voltage: dc ? 380 : 230, phases: dc ? nil : 1,
                outsideTempC: c.outsideTempC, batteryHeaterOn: false,
                fastChargerPresent: dc, fastChargerBrand: dc ? "Tesla" : nil, fastChargerType: dc ? "Supercharger" : nil, cable: dc ? "IEC" : "SAE"
            )
        }
        return (c, points)
    }

    static func drivePoints(id: Int, drives: [TMDrive]) -> [TMDrivePoint] {
        guard let d = drives.first(where: { $0.id == id }), let start = d.start, let minutes = d.durationMin else { return [] }
        let from = places.first { $0.name == d.startAddress } ?? places[0]
        let to = places.first { $0.name == d.endAddress } ?? places[1]
        var rng = Seeded(state: UInt64(id))
        let count = 60
        var soc = d.startSoc ?? 80
        let socStep = ((d.startSoc ?? 80) - (d.endSoc ?? 70)) / Double(count)
        return (0...count).map { i in
            let t = Double(i) / Double(count)
            // A gentle curve between the two places so the route isn't a straight line.
            let bend = sin(t * .pi) * 0.012
            let speed = i == 0 || i == count ? 0 : min(d.speedMaxKmh ?? 100, (d.speedAvgKmh ?? 45) * Double.random(in: 0.6...1.5, using: &rng))
            defer { soc -= socStep }
            return TMDrivePoint(
                id: i, date: start.addingTimeInterval(minutes * 60 * t),
                latitude: from.lat + (to.lat - from.lat) * t + bend,
                longitude: from.lon + (to.lon - from.lon) * t - bend,
                speedKmh: speed, powerKW: speed * 0.35 + Double.random(in: -25...40, using: &rng),
                elevation: 20 + sin(t * 6) * 35 + t * 15, batteryLevel: soc.rounded(),
                outsideTempC: d.outsideTempC
            )
        }
    }
}
