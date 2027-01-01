import Foundation
import Testing
@testable import KWh_Gas_Companion

@MainActor
struct RoadDashboardDataTests {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func charge(_ date: Date, _ kWh: Double, _ cost: Double, odometer: Double? = nil) -> ExpenseEntry {
        var entry = ExpenseEntry(date: date, amount: cost)
        entry.energyKWh = kWh
        entry.odometer = odometer
        return entry
    }

    private func expense(_ date: Date, _ cost: Double, _ category: String) -> ExpenseEntry {
        var entry = ExpenseEntry(date: date, amount: cost)
        entry.category = category
        entry.isEnergy = false
        return entry
    }

    private func record(_ title: String, _ date: Date, miles: Double, cost: Double = 0, everyMiles: Double, everyMonths: Int) -> MaintenanceRecord {
        MaintenanceRecord(id: UUID(), title: title, date: date, mileage: miles, cost: cost, notes: "",
                          reminderMiles: everyMiles, reminderMonths: everyMonths)
    }

    // MARK: - Chart

    @Test func chartShowsEfficiencyOnceTheOdometerAllowsIt() {
        let entries = [
            charge(date(2026, 12, 1), 50, 10, odometer: 1_000),
            charge(date(2026, 12, 5), 50, 10, odometer: 1_200),   // 4.0
            charge(date(2026, 12, 9), 50, 10, odometer: 1_350),   // 3.0
            charge(date(2026, 12, 13), 40, 10, odometer: 1_550)   // 5.0
        ]
        let chart = RoadChart.make(entries: entries.shuffled(), vehicle: nil)
        #expect(chart.metric == .efficiency)
        #expect(chart.points.compactMap(\.milesPerKWh) == [4, 3, 5])
        #expect(chart.average == 4)
        #expect(chart.bestIndex == 2)
        #expect(chart.height(1) == 0)
        #expect(chart.height(2) == 1)
    }

    @Test func aMissedChargeDoesNotBecomeARecord() {
        let entries = [
            charge(date(2026, 12, 1), 50, 10, odometer: 1_000),
            charge(date(2026, 12, 9), 10, 5, odometer: 3_000)
        ]
        let chart = RoadChart.make(entries: entries, vehicle: nil)
        #expect(chart.metric == .price)
        #expect(chart.points.allSatisfy { $0.milesPerKWh == nil })
    }

    @Test func chartFallsBackToPriceThenEnergy() {
        #expect(RoadChart.make(entries: [charge(date(2026, 12, 1), 50, 10)], vehicle: nil).metric == .price)
        #expect(RoadChart.make(entries: [charge(date(2026, 12, 1), 50, 0)], vehicle: nil).metric == .energy)
        #expect(RoadChart.make(entries: [], vehicle: nil).points.isEmpty)
    }

    // MARK: - Costs

    @Test func costsFallInTheirMonthAndGroup() throws {
        let entries = [
            charge(date(2026, 11, 3), 50, 10, odometer: 1_000),
            charge(date(2026, 12, 3), 50, 20, odometer: 2_000),
            expense(date(2026, 12, 4), 120, "Maintenance"),
            expense(date(2026, 12, 6), 8, "Parking"),
            expense(date(2026, 1, 6), 999, "Parking")
        ]
        let report = CostReport.make(entries: entries, service: [], months: 2, now: date(2026, 12, 20), calendar: calendar)
        #expect(report.months.count == 2)
        let december = try #require(report.months.last)
        #expect(december.totals[.charging] == 20)
        #expect(december.totals[.service] == 120)
        #expect(december.totals[.other] == 8)
        #expect(report.total == 158)
    }

    @Test func aServiceBillSavedTwiceCountsOnce() {
        let bill = expense(date(2026, 12, 4), 120, "Maintenance")
        let same = record("Tire rotation", date(2026, 12, 5), miles: 9_000, cost: 120, everyMiles: 5_000, everyMonths: 6)
        let other = record("Cabin filter", date(2026, 12, 8), miles: 9_000, cost: 40, everyMiles: 0, everyMonths: 24)
        let report = CostReport.make(entries: [bill], service: [same, other], months: 1, now: date(2026, 12, 20), calendar: calendar)
        #expect(report.totals[.service] == 160)
    }

    @Test func noMilesMeansNoCostPerMile() {
        let report = CostReport.make(entries: [charge(date(2026, 12, 3), 50, 20)], service: [], months: 1,
                                     now: date(2026, 12, 20), calendar: calendar)
        #expect(report.costPerMile == nil)
    }

    // MARK: - Service

    @Test func theMostUrgentServiceComesFirst() throws {
        let records = [
            record("Cabin filter", date(2026, 6, 1), miles: 9_000, everyMiles: 0, everyMonths: 24),
            record("Tire rotation", date(2026, 1, 1), miles: 1_000, everyMiles: 5_000, everyMonths: 0),
            record("tire rotation ", date(2026, 10, 1), miles: 10_000, everyMiles: 5_000, everyMonths: 0)
        ]
        let plan = ServiceDue.plan(records: records, odometer: 14_700, now: date(2026, 12, 20), calendar: calendar)
        #expect(plan.count == 2)
        let first = try #require(plan.first)
        #expect(first.milesLeft == 300)
        #expect(first.level == .soon)
        #expect(plan.last?.level == .later)
    }

    @Test func overdueByMilesOrByDate() {
        let now = date(2026, 12, 20)
        let tires = record("Tires", date(2026, 10, 1), miles: 10_000, everyMiles: 5_000, everyMonths: 0)
        let byMiles = ServiceDue.plan(records: [tires], odometer: 15_200, now: now, calendar: calendar).first
        #expect(byMiles?.milesLeft == -200)
        #expect(byMiles?.level == .overdue)
        let brakes = record("Brakes", date(2026, 1, 1), miles: 0, everyMiles: 0, everyMonths: 6)
        #expect(ServiceDue.plan(records: [brakes], odometer: nil, now: now, calendar: calendar).first?.level == .overdue)
    }

    @Test func noOdometerAndNoMonthsMeansNoReminder() {
        let tires = record("Tires", date(2026, 10, 1), miles: 10_000, everyMiles: 5_000, everyMonths: 0)
        #expect(ServiceDue.plan(records: [tires], odometer: nil, now: date(2026, 12, 20), calendar: calendar).isEmpty)
    }

    @Test func historyListsEachJobOnce() {
        let bill = expense(date(2026, 12, 4), 120, "Maintenance")
        let same = record("Tire rotation", date(2026, 12, 5), miles: 9_000, cost: 120, everyMiles: 5_000, everyMonths: 6)
        let items = ServiceHistoryItem.all(records: [same], vault: [], entries: [bill, charge(date(2026, 12, 1), 50, 10)])
        #expect(items.map(\.title) == ["Tire rotation"])
        let pdf = ServiceHistoryPDF.make(items: items, vehicle: nil, odometer: 9_500, currency: "USD")
        #expect(pdf.starts(with: Data("%PDF".utf8)))
    }
}
