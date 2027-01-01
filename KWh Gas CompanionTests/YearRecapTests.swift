import Foundation
import Testing
@testable import KWh_Gas_Companion

struct YearRecapTests {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func charge(_ date: Date, _ kWh: Double, _ cost: Double?, _ source: RecapSource, _ site: String? = nil) -> RecapCharge {
        RecapCharge(date: date, kWh: kWh, cost: cost, source: source, site: site, peakKW: nil)
    }

    @Test func totalsMatchAHandWorkedYear() throws {
        let input = RecapInput(
            charges: [
                charge(date(2026, 1, 5), 200, 28, .home, "Home"),
                charge(date(2026, 2, 5), 600, 0, .work, "Office"),
                charge(date(2026, 2, 9), 200, 72, .supercharger, "Milford Supercharger"),
                charge(date(2025, 12, 30), 999, 999, .home)
            ],
            readings: [
                .init(date: date(2026, 1, 1, 0), miles: 10_000, vehicle: "a"),
                .init(date: date(2026, 12, 1), miles: 14_000, vehicle: "a")
            ]
        )
        let recap = try #require(YearRecap.make(year: 2026, input: input, mpg: 32, gasPrice: 3.2, calendar: calendar))
        #expect(recap.charges == 3)
        #expect(recap.kWh == 1_000)
        #expect(recap.cost == 100)
        #expect(recap.sources.map(\.source) == [.work, .home, .supercharger])
        #expect(recap.sources.first?.share == 0.6)
        #expect(recap.costPerKWh == 0.1)
        #expect(recap.miles == 4_000)
        #expect(recap.milesPerKWh == 4)
        #expect(recap.costPerMile == 0.025)
        #expect(recap.projectedCost(miles: 100_000) == 2_500)
        let gas = try #require(recap.gas)
        #expect(gas.gallons == 125)
        #expect(abs(gas.cost - 400) < 0.001)
        #expect(abs(gas.saved - 300) < 0.001)
        #expect(recap.status == .workPerk)
        #expect(recap.busiestMonth == 2)
        #expect(recap.superchargerVisits.count == 1)
    }

    @Test func aYearWithNoChargesHasNoRecap() {
        #expect(YearRecap.make(year: 2026, input: RecapInput(), calendar: calendar) == nil)
    }

    @Test func noGasComparisonWithoutARealPriceOrMiles() throws {
        let input = RecapInput(charges: [charge(date(2026, 3, 1), 50, 8, .home)])
        let recap = try #require(YearRecap.make(year: 2026, input: input, mpg: 30, gasPrice: 3, calendar: calendar))
        #expect(recap.miles == nil)
        #expect(recap.gas == nil)
        let typed = try #require(YearRecap.make(year: 2026, input: input, typedMiles: 200, mpg: 30, gasPrice: 0, calendar: calendar))
        #expect(typed.miles == 200)
        #expect(typed.milesAreTyped)
        #expect(typed.gas == nil)
    }

    @Test func missingCostsAreCountedNotCalledFree() {
        #expect(RecapClassifier.cost(0, source: .home, hints: ["Charging"]) == nil)
        #expect(RecapClassifier.cost(0, source: .work, hints: []) == 0)
        #expect(RecapClassifier.cost(0, source: .other, hints: ["Free charger"]) == 0)
        #expect(RecapClassifier.cost(5, source: .home, hints: []) == 5)
    }

    @Test func workIsMatchedAsAWholeWord() {
        #expect(RecapClassifier.isWork("Work - garage"))
        #expect(RecapClassifier.isWork("Head Office"))
        #expect(!RecapClassifier.isWork("Woodworking Plaza"))
        #expect(!RecapClassifier.isWork("Charging network"))
    }

    @Test func oneOdometerTypoDoesNotRuinTheYear() throws {
        let odometer = RecapOdometer([
            .init(date: date(2026, 1, 1, 0), miles: 1_000, vehicle: "a"),
            .init(date: date(2026, 3, 1), miles: 200_000, vehicle: "a"),
            .init(date: date(2026, 6, 1), miles: 2_000, vehicle: "a"),
            .init(date: date(2026, 9, 1), miles: 3_000, vehicle: "a")
        ])
        #expect(odometer.miles(from: date(2026, 1, 1, 0), to: date(2027, 1, 1, 0)) == 2_000)
    }

    @Test func carsAreAddedNotMixed() {
        let odometer = RecapOdometer([
            .init(date: date(2026, 1, 1, 0), miles: 1_000, vehicle: "a"),
            .init(date: date(2026, 9, 1), miles: 2_000, vehicle: "a"),
            .init(date: date(2026, 2, 1), miles: 50_000, vehicle: "b"),
            .init(date: date(2026, 8, 1), miles: 50_500, vehicle: "b")
        ])
        #expect(odometer.miles(from: date(2026, 1, 1, 0), to: date(2027, 1, 1, 0)) == 1_500)
    }

    @Test func importedCopiesOfASavedChargeAreSkipped() {
        let entry = ExpenseEntry(date: date(2026, 5, 1, 20), amount: 9, category: "Home Charging", energyKWh: 40, isEnergy: true)
        let copy = TeslaFiSession(startDate: date(2026, 5, 1, 18), endDate: date(2026, 5, 1, 20), energyAddedKWh: 40.5, cost: 9, location: "Home")
        let other = TeslaFiSession(startDate: date(2026, 5, 3, 18), endDate: date(2026, 5, 3, 20), energyAddedKWh: 40, cost: 9, location: "Home")
        #expect(RecapInput.make(entries: [entry], sessions: [copy, other]).charges.count == 2)
    }

    @Test func januaryLooksBackAtLastYear() {
        let input = RecapInput(charges: [charge(date(2026, 6, 1), 10, 1, .home), charge(date(2027, 1, 2), 10, 1, .home)])
        #expect(YearRecap.defaultYear(in: input, now: date(2027, 1, 10), calendar: calendar) == 2026)
        #expect(YearRecap.defaultYear(in: input, now: date(2027, 3, 10), calendar: calendar) == 2027)
        #expect(YearRecap.isSeason(date(2026, 12, 31), calendar: calendar))
        #expect(!YearRecap.isSeason(date(2026, 7, 1), calendar: calendar))
    }

    @Test func spreadsheetHasAHeaderTwelveMonthsAndATotal() throws {
        let recap = try #require(YearRecap.make(year: 2026, input: .sample(year: 2026, calendar: calendar), calendar: calendar))
        let rows = recap.csv().split(separator: "\n")
        #expect(rows.count == 14)
        #expect(Set(rows.map { $0.split(separator: ",", omittingEmptySubsequences: false).count }).count == 1)
    }
}
