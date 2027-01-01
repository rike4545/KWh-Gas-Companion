//
//  YearRecap.swift
//  KWh Gas Companion
//
//  Works out the yearly recap: where the energy came from, what it cost, how far
//  it went and how that compares with gas. No SwiftUI here, so tests can check it.
//

import Foundation

// MARK: - Input

/// Where a charge happened.
enum RecapSource: String, CaseIterable, Identifiable, Sendable {
    case home, work, supercharger, fast, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home:         return "Home"
        case .work:         return "Work"
        case .supercharger: return "Supercharger"
        case .fast:         return "Other fast"
        case .other:        return "Other"
        }
    }

    var icon: String {
        switch self {
        case .home:         return "house.fill"
        case .work:         return "building.2.fill"
        case .supercharger: return "bolt.fill"
        case .fast:         return "bolt.car.fill"
        case .other:        return "mappin"
        }
    }
}

struct RecapCharge: Equatable, Sendable {
    var date: Date
    var kWh: Double
    /// Nil when nobody recorded a cost. Zero is a real answer: it was free.
    var cost: Double?
    var source: RecapSource
    var site: String?
    var peakKW: Double?
}

struct RecapOdometerReading: Equatable, Sendable {
    var date: Date
    var miles: Double
    /// Readings from different cars are never mixed.
    var vehicle: String
}

/// Everything the recap needs, gathered from the app's stores.
struct RecapInput: Equatable, Sendable {
    var charges: [RecapCharge] = []
    var readings: [RecapOdometerReading] = []

    static func make(
        entries: [ExpenseEntry],
        sessions: [TeslaFiSession] = [],
        trips: [TeslaFiTrip] = []
    ) -> RecapInput {
        var input = RecapInput()

        for entry in entries where entry.isEnergyEffective {
            guard let kWh = entry.energyAddedKWh, kWh.isFinite, kWh > 0 else { continue }
            let source = RecapClassifier.source(for: entry)
            input.charges.append(RecapCharge(
                date: entry.charging?.startDate ?? entry.date,
                kWh: kWh,
                cost: RecapClassifier.cost(entry.amount, source: source, hints: [entry.category, entry.notes, entry.location]),
                source: source,
                site: RecapClassifier.site(entry.charging?.siteName ?? entry.location),
                peakKW: entry.charging?.chargerPowerkW
            ))
        }

        // Imported sessions often repeat a saved entry. Keep only the ones that don't.
        let saved = input.charges
        for session in sessions where session.energyAddedKWh.isFinite && session.energyAddedKWh > 0 {
            let isRepeat = saved.contains { charge in
                charge.date >= session.startDate.addingTimeInterval(-3_600)
                    && charge.date <= session.endDate.addingTimeInterval(3_600)
                    && abs(charge.kWh - session.energyAddedKWh) <= max(1, session.energyAddedKWh * 0.1)
            }
            guard !isRepeat else { continue }
            input.charges.append(RecapCharge(
                date: session.startDate,
                kWh: session.energyAddedKWh,
                cost: session.cost.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil },
                source: RecapClassifier.source(for: session),
                site: RecapClassifier.site(session.location),
                peakKW: nil
            ))
        }

        for entry in entries {
            let vehicle = (entry.vin ?? entry.charging?.vin ?? entry.vehicleID?.uuidString ?? entry.vehicleName ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if let start = entry.charging?.odometerStart {
                input.readings.append(.init(date: entry.charging?.startDate ?? entry.date, miles: start, vehicle: vehicle))
            }
            if let end = entry.charging?.odometerEnd ?? entry.odometer {
                input.readings.append(.init(date: entry.date, miles: end, vehicle: vehicle))
            }
        }
        for trip in trips {
            if let start = trip.startOdometer {
                input.readings.append(.init(date: trip.startDate, miles: start, vehicle: "trips"))
            }
            if let end = trip.endOdometer {
                input.readings.append(.init(date: trip.endDate, miles: end, vehicle: "trips"))
            }
        }
        // Trip imports don't say which car they belong to, so they only count
        // when the charges have no odometer readings of their own.
        if input.readings.contains(where: { $0.vehicle != "trips" }) {
            input.readings.removeAll { $0.vehicle == "trips" }
        }
        input.readings.removeAll { !$0.miles.isFinite || $0.miles <= 0 }
        return input
    }
}

enum RecapClassifier {
    static func source(for entry: ExpenseEntry) -> RecapSource {
        let text = [entry.category, entry.location, entry.charging?.siteName, entry.chargeType]
            .compactMap { $0 }.joined(separator: " ")
        if entry.charging?.isSupercharger == true || text.lowercased().contains("supercharg") { return .supercharger }
        if isWork(text) { return .work }
        switch ChargingClassifier.classify(entry: entry) {
        case .home:   return .home
        case .fastDC: return .fast
        default:      return .other
        }
    }

    static func source(for session: TeslaFiSession) -> RecapSource {
        let text = session.location ?? ""
        if text.lowercased().contains("supercharg") { return .supercharger }
        if isWork(text) { return .work }
        switch ChargingClassifier.classify(session: session) {
        case .home:   return .home
        case .fastDC: return .fast
        default:      return .other
        }
    }

    /// Whole words only, so "Woodworking Plaza" and "Network" are not work.
    static func isWork(_ text: String) -> Bool {
        let words = Set(text.lowercased().split { !$0.isLetter }.map(String.init))
        return !words.isDisjoint(with: ["work", "workplace", "office", "employer"])
    }

    /// A zero amount means "free" at work or where the entry says so, and
    /// "nobody wrote it down" anywhere else.
    static func cost(_ amount: Double, source: RecapSource, hints: [String?]) -> Double? {
        guard amount.isFinite else { return nil }
        if amount > 0 { return amount }
        let words = Set(hints.compactMap { $0 }.joined(separator: " ").lowercased().split { !$0.isLetter }.map(String.init))
        return source == .work || words.contains("free") || words.contains("complimentary") ? 0 : nil
    }

    static func site(_ raw: String?) -> String? {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed.lowercased() == "unknown" ? nil : trimmed
    }
}

// MARK: - Odometer

/// Miles between two dates, from odometer readings. Between readings the
/// mileage is taken to rise evenly.
struct RecapOdometer: Sendable {
    private let cars: [[RecapOdometerReading]]

    init(_ readings: [RecapOdometerReading]) {
        cars = Dictionary(grouping: readings, by: \.vehicle).values
            .map { Self.neverFalling($0.sorted { ($0.date, $0.miles) < ($1.date, $1.miles) }) }
            .filter { $0.count >= 2 }
    }

    func miles(from start: Date, to end: Date) -> Double? {
        let parts = cars.compactMap { car -> Double? in
            guard let first = car.first, let last = car.last else { return nil }
            let from = max(start, first.date), to = min(end, last.date)
            guard from < to, let a = Self.value(car, at: from), let b = Self.value(car, at: to) else { return nil }
            return max(0, b - a)
        }
        let total = parts.reduce(0, +)
        return total > 0 ? total : nil
    }

    private static func value(_ car: [RecapOdometerReading], at date: Date) -> Double? {
        guard let after = car.firstIndex(where: { $0.date >= date }) else { return car.last?.miles }
        guard after > 0 else { return car[after].miles }
        let a = car[after - 1], b = car[after]
        let span = b.date.timeIntervalSince(a.date)
        guard span > 0 else { return b.miles }
        return a.miles + (b.miles - a.miles) * date.timeIntervalSince(a.date) / span
    }

    /// The longest run of readings that never goes down, so one typo does not
    /// throw the whole year off.
    static func neverFalling(_ readings: [RecapOdometerReading]) -> [RecapOdometerReading] {
        var tails: [Int] = []
        var previous = [Int?](repeating: nil, count: readings.count)
        for i in readings.indices {
            var low = 0, high = tails.count
            while low < high {
                let mid = (low + high) / 2
                if readings[tails[mid]].miles <= readings[i].miles { low = mid + 1 } else { high = mid }
            }
            if low > 0 { previous[i] = tails[low - 1] }
            if low == tails.count { tails.append(i) } else { tails[low] = i }
        }
        var result: [RecapOdometerReading] = []
        var index = tails.last
        while let i = index { result.append(readings[i]); index = previous[i] }
        return result.reversed()
    }
}

// MARK: - Status

/// How someone charged this year, in one title.
enum RecapStatus: String, CaseIterable, Sendable {
    case workPerk, homeHero, roadTripper, nightOwl, explorer, weekendCharger, steadyCurrent

    var title: String {
        switch self {
        case .workPerk:       return "Perk Collector"
        case .homeHero:       return "Home Hero"
        case .roadTripper:    return "Road Tripper"
        case .nightOwl:       return "Night Owl"
        case .explorer:       return "Plug Explorer"
        case .weekendCharger: return "Weekend Warrior"
        case .steadyCurrent:  return "Steady Current"
        }
    }

    var icon: String {
        switch self {
        case .workPerk:       return "gift.fill"
        case .homeHero:       return "house.fill"
        case .roadTripper:    return "road.lanes"
        case .nightOwl:       return "moon.stars.fill"
        case .explorer:       return "map.fill"
        case .weekendCharger: return "sun.max.fill"
        case .steadyCurrent:  return "waveform.path"
        }
    }
}

// MARK: - Result

struct RecapSourceTotal: Equatable, Sendable, Identifiable {
    var source: RecapSource
    var charges: Int
    var kWh: Double
    var cost: Double
    var share: Double
    var id: RecapSource { source }
    var costPerKWh: Double? { kWh > 0 ? cost / kWh : nil }
}

struct RecapMonth: Equatable, Sendable, Identifiable {
    /// 1 through 12.
    var month: Int
    var charges: Int
    var kWh: Double
    var cost: Double
    var miles: Double?
    var kWhBySource: [RecapSource: Double]
    var id: Int { month }
    var costPerKWh: Double? { kWh > 0 ? cost / kWh : nil }
    var costPerMile: Double? { miles.flatMap { $0 > 0 ? cost / $0 : nil } }
    var milesPerKWh: Double? { miles.flatMap { kWh > 0 ? $0 / kWh : nil } }
}

struct RecapSite: Equatable, Sendable, Identifiable {
    var name: String
    var charges: Int
    var kWh: Double
    var cost: Double
    var id: String { name.lowercased() }
}

/// What the same miles would have cost in a gas car.
struct RecapGas: Equatable, Sendable {
    var mpg: Double
    var pricePerGallon: Double
    var gallons: Double
    var cost: Double
    var saved: Double
}

struct YearRecap: Equatable, Sendable {
    var year: Int
    var charges: Int
    var kWh: Double
    var cost: Double
    /// Charges with no cost written down. They add energy but no dollars.
    var missingCosts: Int
    var miles: Double?
    var milesAreTyped: Bool
    var sources: [RecapSourceTotal]
    var months: [RecapMonth]
    var topSites: [RecapSite]
    var siteCount: Int
    var first: RecapCharge
    var biggest: RecapCharge
    var superchargerVisits: [RecapCharge]
    var gas: RecapGas?
    var status: RecapStatus
    var statusReason: String
    var busiestMonth: Int
    var nightShare: Double

    var costPerKWh: Double? { kWh > 0 && cost > 0 ? cost / kWh : nil }
    var costPerMile: Double? { miles.flatMap { $0 > 0 && cost > 0 ? cost / $0 : nil } }
    var milesPerKWh: Double? { miles.flatMap { kWh > 0 ? $0 / kWh : nil } }
    var kWhPerMile: Double? { miles.flatMap { $0 > 0 ? kWh / $0 : nil } }
    /// Around the equator.
    var lapsOfEarth: Double? { miles.map { $0 / 24_901 } }
    var activeMonths: [RecapMonth] { months.filter { $0.charges > 0 } }

    /// Cost of driving `target` miles at this year's rate.
    func projectedCost(miles target: Double) -> Double? { costPerMile.map { $0 * target } }
}

extension YearRecap {
    /// Years with at least one charge, newest first.
    static func years(in input: RecapInput, calendar: Calendar = .current) -> [Int] {
        Set(input.charges.map { calendar.component(.year, from: $0.date) }).sorted(by: >)
    }

    /// January still looks back at last year.
    static func defaultYear(in input: RecapInput, now: Date = .now, calendar: Calendar = .current) -> Int {
        let current = calendar.component(.year, from: now)
        let available = years(in: input, calendar: calendar)
        if calendar.component(.month, from: now) == 1, available.contains(current - 1) { return current - 1 }
        return available.contains(current) ? current : (available.first ?? current)
    }

    /// The dashboard invites people in from December through the end of January.
    static func isSeason(_ now: Date = .now, calendar: Calendar = .current) -> Bool {
        [12, 1].contains(calendar.component(.month, from: now))
    }

    static func make(
        year: Int,
        input: RecapInput,
        typedMiles: Double? = nil,
        mpg: Double? = nil,
        gasPrice: Double? = nil,
        calendar: Calendar = .current
    ) -> YearRecap? {
        let charges = input.charges
            .filter { calendar.component(.year, from: $0.date) == year }
            .sorted { $0.date < $1.date }
        guard let first = charges.first,
              let biggest = charges.max(by: { $0.kWh < $1.kWh }),
              let yearStart = calendar.date(from: DateComponents(year: year)),
              let yearEnd = calendar.date(from: DateComponents(year: year + 1)) else { return nil }

        let kWh = charges.reduce(0) { $0 + $1.kWh }
        let cost = charges.reduce(0) { $0 + ($1.cost ?? 0) }
        let odometer = RecapOdometer(input.readings)
        let typed = typedMiles.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        let miles = typed ?? odometer.miles(from: yearStart, to: yearEnd)

        let sources = RecapSource.allCases.compactMap { source -> RecapSourceTotal? in
            let some = charges.filter { $0.source == source }
            guard !some.isEmpty else { return nil }
            let energy = some.reduce(0) { $0 + $1.kWh }
            return RecapSourceTotal(source: source, charges: some.count, kWh: energy,
                                    cost: some.reduce(0) { $0 + ($1.cost ?? 0) }, share: energy / kWh)
        }.sorted { $0.kWh > $1.kWh }

        let months = (1...12).map { number -> RecapMonth in
            let some = charges.filter { calendar.component(.month, from: $0.date) == number }
            let start = calendar.date(from: DateComponents(year: year, month: number)) ?? yearStart
            let end = calendar.date(byAdding: .month, value: 1, to: start) ?? yearEnd
            return RecapMonth(
                month: number,
                charges: some.count,
                kWh: some.reduce(0) { $0 + $1.kWh },
                cost: some.reduce(0) { $0 + ($1.cost ?? 0) },
                miles: odometer.miles(from: start, to: end),
                kWhBySource: Dictionary(grouping: some, by: \.source).mapValues { $0.reduce(0) { $0 + $1.kWh } }
            )
        }

        let sites = Dictionary(grouping: charges.filter { $0.site != nil }, by: { $0.site?.lowercased() ?? "" })
            .values
            .map { some in
                RecapSite(name: some.last?.site ?? "", charges: some.count,
                          kWh: some.reduce(0) { $0 + $1.kWh }, cost: some.reduce(0) { $0 + ($1.cost ?? 0) })
            }
            .sorted { ($0.charges, $0.kWh, $1.name) > ($1.charges, $1.kWh, $0.name) }

        var gas: RecapGas?
        if let miles, let mpg, mpg > 0, let gasPrice, gasPrice > 0 {
            let gallons = miles / mpg
            gas = RecapGas(mpg: mpg, pricePerGallon: gasPrice, gallons: gallons,
                           cost: gallons * gasPrice, saved: gallons * gasPrice - cost)
        }

        let night = charges.filter { [21, 22, 23, 0, 1, 2, 3, 4, 5].contains(calendar.component(.hour, from: $0.date)) }
        let nightShare = Double(night.count) / Double(charges.count)
        let status = status(charges: charges, sources: sources, siteCount: sites.count,
                            nightShare: nightShare, calendar: calendar)

        return YearRecap(
            year: year,
            charges: charges.count,
            kWh: kWh,
            cost: cost,
            missingCosts: charges.filter { $0.cost == nil }.count,
            miles: miles,
            milesAreTyped: typed != nil,
            sources: sources,
            months: months,
            topSites: Array(sites.prefix(5)),
            siteCount: sites.count,
            first: first,
            biggest: biggest,
            superchargerVisits: charges.filter { $0.source == .supercharger },
            gas: gas,
            status: status.0,
            statusReason: status.1,
            busiestMonth: months.max { ($0.kWh, $1.month) < ($1.kWh, $0.month) }?.month ?? 1,
            nightShare: nightShare
        )
    }

    private static func status(
        charges: [RecapCharge], sources: [RecapSourceTotal], siteCount: Int, nightShare: Double, calendar: Calendar
    ) -> (RecapStatus, String) {
        func share(_ wanted: RecapSource...) -> Double {
            sources.filter { wanted.contains($0.source) }.reduce(0) { $0 + $1.share }
        }
        func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }
        let free = charges.filter { $0.cost == 0 }.reduce(0) { $0 + $1.kWh } / max(charges.reduce(0) { $0 + $1.kWh }, 0.001)
        let weekend = Double(charges.filter { calendar.isDateInWeekend($0.date) }.count) / Double(charges.count)

        if free >= 0.5 { return (.workPerk, "\(percent(free)) of your energy cost you nothing.") }
        if share(.supercharger, .fast) >= 0.4 {
            return (.roadTripper, "\(percent(share(.supercharger, .fast))) of your energy came from fast chargers.")
        }
        if charges.count >= 5, nightShare >= 0.6 { return (.nightOwl, "\(percent(nightShare)) of your charges started after dark.") }
        if siteCount >= 10 { return (.explorer, "You plugged in at \(siteCount) different places.") }
        if share(.home) >= 0.7 { return (.homeHero, "\(percent(share(.home))) of your energy came from home.") }
        if charges.count >= 5, weekend >= 0.5 { return (.weekendCharger, "\(percent(weekend)) of your charges were on a weekend.") }
        return (.steadyCurrent, "No single habit. You charged wherever it made sense.")
    }

    /// The month-by-month table as a spreadsheet file.
    func csv() -> String {
        func number(_ value: Double?, _ digits: Int) -> String {
            value.map { String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? ""
        }
        var rows = [(["Month", "Charges", "kWh"] + RecapSource.allCases.map { "\($0.title) kWh" }
            + ["Cost", "Cost per kWh", "Miles", "Miles per kWh", "Cost per mile"]).joined(separator: ",")]
        let names = DateFormatter().monthSymbols ?? []
        for m in months {
            rows.append(([names.indices.contains(m.month - 1) ? names[m.month - 1] : "\(m.month)", "\(m.charges)", number(m.kWh, 1)]
                + RecapSource.allCases.map { number(m.kWhBySource[$0] ?? 0, 1) }
                + [number(m.cost, 2), number(m.costPerKWh, 3), number(m.miles, 0), number(m.milesPerKWh, 2), number(m.costPerMile, 3)])
                .joined(separator: ","))
        }
        rows.append((["\(year) total", "\(charges)", number(kWh, 1)]
            + RecapSource.allCases.map { s in number(sources.first { $0.source == s }?.kWh ?? 0, 1) }
            + [number(cost, 2), number(costPerKWh, 3), number(miles, 0), number(milesPerKWh, 2), number(costPerMile, 3)])
            .joined(separator: ","))
        return rows.joined(separator: "\n") + "\n"
    }
}

// MARK: - Sample

extension RecapInput {
    /// A made-up year for people with nothing logged yet. The screens mark it "Sample".
    static func sample(year: Int, calendar: Calendar = .current) -> RecapInput {
        var input = RecapInput()
        var miles = 8_200.0
        let homeByMonth: [Double] = [310, 280, 220, 190, 160, 150, 170, 180, 170, 200, 260, 300]
        for month in 1...12 {
            func day(_ d: Int, _ hour: Int) -> Date {
                calendar.date(from: DateComponents(year: year, month: month, day: d, hour: hour)) ?? .now
            }
            input.readings.append(.init(date: day(1, 0), miles: miles, vehicle: "sample"))
            for d in stride(from: 2, through: 26, by: 6) {
                input.charges.append(.init(date: day(d, 22), kWh: homeByMonth[month - 1] / 5, cost: homeByMonth[month - 1] / 5 * 0.15,
                                           source: .home, site: "Home", peakKW: 11))
            }
            for d in [9, 23] {
                input.charges.append(.init(date: day(d, 9), kWh: 38, cost: 0, source: .work, site: "Office garage", peakKW: 7))
            }
            if [3, 6, 7, 8, 11].contains(month) {
                input.charges.append(.init(date: day(15, 14), kWh: 41 + Double(month), cost: (41 + Double(month)) * 0.39,
                                           source: .supercharger, site: month.isMultiple(of: 2) ? "Lakeside Supercharger" : "Hilltop Supercharger", peakKW: 210))
            }
            miles += homeByMonth[month - 1] * 3.3 + 250
        }
        input.readings.append(.init(date: calendar.date(from: DateComponents(year: year, month: 12, day: 31, hour: 23)) ?? .now,
                                    miles: miles, vehicle: "sample"))
        return input
    }
}
