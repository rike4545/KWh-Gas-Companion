//
//  RoadDashboardData.swift
//  KWh Gas Companion
//
//  The sums behind the road screens: the charge chart on the dashboard, costs by
//  month, and what service is next. No SwiftUI, so tests can check them.
//

import Foundation

// MARK: - Charge chart

struct RoadChargePoint: Identifiable, Equatable, Sendable {
    var id: UUID
    var date: Date
    var kWh: Double
    var cost: Double?
    var site: String?
    var milesPerKWh: Double?

    var costPerKWh: Double? { cost.flatMap { $0 > 0 && kWh > 0 ? $0 / kWh : nil } }
}

/// The last charges for one car, and the figure worth showing for them.
struct RoadChart: Equatable, Sendable {
    enum Metric: Equatable, Sendable { case efficiency, price, energy }

    var metric: Metric
    var points: [RoadChargePoint]

    static let empty = RoadChart(metric: .energy, points: [])

    func value(_ point: RoadChargePoint) -> Double {
        switch metric {
        case .efficiency: return point.milesPerKWh ?? 0
        case .price:      return point.costPerKWh ?? 0
        case .energy:     return point.kWh
        }
    }

    var average: Double? {
        points.isEmpty ? nil : points.map(value).reduce(0, +) / Double(points.count)
    }

    /// The best charge. Energy has no "best", so it gets no flag.
    var bestIndex: Int? {
        guard points.count >= 3 else { return nil }
        switch metric {
        case .efficiency: return points.indices.max { value(points[$0]) < value(points[$1]) }
        case .price:      return points.indices.min { value(points[$0]) < value(points[$1]) }
        case .energy:     return nil
        }
    }

    /// 0 at the lowest value and 1 at the highest. A flat line sits in the middle.
    func height(_ index: Int) -> Double {
        let values = points.map(value)
        guard let low = values.min(), let high = values.max(), high - low > 0.000_1 else { return 0.5 }
        return (values[index] - low) / (high - low)
    }

    static func make(entries: [ExpenseEntry], vehicle: VehicleProfile?, limit: Int = 12) -> RoadChart {
        let energy = entries.filter { $0.isEnergyEffective && ($0.energyAddedKWh ?? 0) > 0 }
        let mine = energy.filter { belongs($0, to: vehicle) }.sorted { $0.date < $1.date }

        var points: [RoadChargePoint] = []
        var lastOdometer: Double?
        for entry in mine {
            let kWh = entry.energyAddedKWh ?? 0
            let arrived = entry.charging?.odometerStart ?? entry.charging?.odometerEnd ?? entry.odometer
            var efficiency: Double?
            if let arrived, let last = lastOdometer, arrived > last {
                let rate = (arrived - last) / kWh
                // Outside this range a charge was missed or the odometer is a typo.
                if (1.0...8.0).contains(rate) { efficiency = rate }
            }
            if let reading = entry.charging?.odometerEnd ?? entry.odometer ?? arrived { lastOdometer = reading }
            points.append(RoadChargePoint(
                id: entry.id, date: entry.date, kWh: kWh, cost: entry.amount > 0 ? entry.amount : nil,
                site: RecapClassifier.site(entry.charging?.siteName ?? entry.location), milesPerKWh: efficiency))
        }

        let efficient = points.filter { $0.milesPerKWh != nil }
        if efficient.count >= 3 { return RoadChart(metric: .efficiency, points: Array(efficient.suffix(limit))) }
        let priced = points.filter { $0.costPerKWh != nil }
        if !priced.isEmpty { return RoadChart(metric: .price, points: Array(priced.suffix(limit))) }
        return RoadChart(metric: .energy, points: Array(points.suffix(limit)))
    }

    /// An entry that names no car could be this one, so it counts.
    private static func belongs(_ entry: ExpenseEntry, to vehicle: VehicleProfile?) -> Bool {
        guard let vehicle else { return true }
        func clean(_ text: String?) -> String { (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        if let id = entry.vehicleID { return id == vehicle.id }
        let vin = clean(entry.vin ?? entry.charging?.vin)
        if !vin.isEmpty, !clean(vehicle.vin).isEmpty { return vin == clean(vehicle.vin) }
        let name = clean(entry.vehicleName ?? entry.charging?.vehicleName)
        return name.isEmpty || name == clean(vehicle.displayName) || name == clean(vehicle.name)
    }
}

// MARK: - Costs by month

enum CostGroup: String, CaseIterable, Identifiable, Sendable {
    case charging, service, payments, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .charging: return "Charging"
        case .service:  return "Service"
        case .payments: return "Payments & insurance"
        case .other:    return "Parking & other"
        }
    }

    var icon: String {
        switch self {
        case .charging: return "bolt.fill"
        case .service:  return "wrench.and.screwdriver.fill"
        case .payments: return "doc.text.fill"
        case .other:    return "parkingsign"
        }
    }

    static func group(for entry: ExpenseEntry) -> CostGroup {
        if entry.isEnergyEffective { return .charging }
        let category = entry.category.lowercased()
        if ["maintenance", "service", "repair", "tire", "installation"].contains(where: category.contains) { return .service }
        if DashboardEntryClassifier.isLeaseOrCarPayment(entry) || DashboardEntryClassifier.isInsurance(entry) { return .payments }
        return .other
    }
}

struct CostMonth: Identifiable, Equatable, Sendable {
    var start: Date
    var totals: [CostGroup: Double]
    var miles: Double?
    var id: Date { start }
    var total: Double { totals.values.reduce(0, +) }
}

struct CostReport: Equatable, Sendable {
    var months: [CostMonth]

    var total: Double { months.reduce(0) { $0 + $1.total } }
    var totals: [CostGroup: Double] {
        months.reduce(into: [:]) { sum, month in month.totals.forEach { sum[$0.key, default: 0] += $0.value } }
    }
    var miles: Double? {
        let known = months.compactMap(\.miles)
        return known.isEmpty ? nil : known.reduce(0, +)
    }
    /// Only months with both costs and miles, so a gap in the odometer doesn't inflate it.
    var costPerMile: Double? {
        let both = months.filter { ($0.miles ?? 0) > 0 }
        let miles = both.reduce(0) { $0 + ($1.miles ?? 0) }
        return miles > 0 ? both.reduce(0) { $0 + $1.total } / miles : nil
    }

    /// The last `count` months, this one included.
    static func make(
        entries: [ExpenseEntry], service: [MaintenanceRecord], months count: Int,
        now: Date = .now, calendar: Calendar = .current
    ) -> CostReport {
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        let odometer = RecapOdometer(RecapInput.make(entries: entries).readings)
        // A service bill is often saved in both places. Count it once.
        let extraService = service.filter { record in
            record.cost > 0 && !entries.contains { entry in
                CostGroup.group(for: entry) == .service
                    && abs(entry.amount - record.cost) < 0.01
                    && abs(entry.date.timeIntervalSince(record.date)) < 4 * 86_400
            }
        }
        let months = (0..<max(1, count)).reversed().compactMap { back -> CostMonth? in
            guard let start = calendar.date(byAdding: .month, value: -back, to: thisMonth),
                  let end = calendar.date(byAdding: .month, value: 1, to: start) else { return nil }
            var totals: [CostGroup: Double] = [:]
            for entry in entries where entry.date >= start && entry.date < end && entry.amount.isFinite && entry.amount > 0 {
                totals[CostGroup.group(for: entry), default: 0] += entry.amount
            }
            for record in extraService where record.date >= start && record.date < end {
                totals[.service, default: 0] += record.cost
            }
            return CostMonth(start: start, totals: totals, miles: odometer.miles(from: start, to: min(end, now)))
        }
        return CostReport(months: months)
    }
}

// MARK: - Next service

struct ServiceDue: Identifiable, Equatable, Sendable {
    enum Level: Int, Sendable { case overdue, soon, later }

    var record: MaintenanceRecord
    var milesLeft: Double?
    var daysLeft: Int?
    var dueDate: Date?
    /// How much of the interval is used up, 0 through 1.
    var used: Double
    var level: Level
    var id: UUID { record.id }

    /// What's due next, most urgent first. Only the newest record of each job counts.
    static func plan(
        records: [MaintenanceRecord], odometer: Double?, now: Date = .now, calendar: Calendar = .current
    ) -> [ServiceDue] {
        let newest = Dictionary(grouping: records) { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .values.compactMap { $0.max { ($0.date, $0.mileage) < ($1.date, $1.mileage) } }

        return newest.compactMap { record -> ServiceDue? in
            var milesLeft: Double?, daysLeft: Int?, dueDate: Date?
            var used = 0.0
            if record.reminderMiles > 0, let odometer, record.mileage > 0 {
                let left = record.mileage + record.reminderMiles - odometer
                milesLeft = left
                used = max(used, 1 - left / record.reminderMiles)
            }
            if record.reminderMonths > 0, let due = calendar.date(byAdding: .month, value: record.reminderMonths, to: record.date) {
                let left = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: due)).day ?? 0
                let whole = max(1, calendar.dateComponents([.day], from: record.date, to: due).day ?? 1)
                daysLeft = left
                dueDate = due
                used = max(used, 1 - Double(left) / Double(whole))
            }
            guard milesLeft != nil || daysLeft != nil else { return nil }
            let level: Level
            if (milesLeft ?? 1) <= 0 || (daysLeft ?? 1) <= 0 { level = .overdue }
            else if (milesLeft ?? .infinity) <= 500 || (daysLeft ?? .max) <= 14 { level = .soon }
            else { level = .later }
            return ServiceDue(record: record, milesLeft: milesLeft, daysLeft: daysLeft, dueDate: dueDate,
                              used: min(max(used, 0), 1), level: level)
        }
        .sorted { ($0.level.rawValue, -$0.used, $0.record.title) < ($1.level.rawValue, -$1.used, $1.record.title) }
    }
}

enum LatestOdometer {
    /// The newest reading in the log for this car.
    static func miles(entries: [ExpenseEntry], vehicle: VehicleProfile?) -> Double? {
        let logged = entries
            .filter { entry in vehicle == nil || entry.vehicleID == nil || entry.vehicleID == vehicle?.id }
            .compactMap { entry in (entry.charging?.odometerEnd ?? entry.odometer).map { (entry.date, $0) } }
            .filter { $0.1.isFinite && $0.1 > 0 }
            .max { $0.0 < $1.0 }?.1
        return [logged, vehicle?.odometerMiles].compactMap { $0 }.max()
    }
}
