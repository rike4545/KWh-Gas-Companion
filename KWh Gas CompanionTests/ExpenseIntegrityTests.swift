import Foundation
import Testing
@testable import KWh_Gas_Companion

struct ExpenseIntegrityTests {
    @MainActor @Test func shortcutsRetainTheirDestinationUntilTheViewIsReady() async throws {
        _ = try await OpenChargingDataIntent().perform()
        #expect(ShortcutNavigation.shared.requestedTab == "charging")
        _ = try await OpenToolsIntent().perform()
        #expect(ShortcutNavigation.shared.requestedTab == "tools")
        ShortcutNavigation.shared.requestedTab = nil
    }

    @Test func chargingCategoryAndNestedEnergyAreRecognized() {
        let entry = ExpenseEntry(date: .now, amount: 10, category: "Charging", isEnergy: false)
        #expect(entry.isEnergyEffective)
    }

    @Test func dedupeSeparatesVehiclesAndNormalizesSites() {
        let first = ExpenseEntry(date: Date(timeIntervalSince1970: 1000), amount: 10, energyKWh: 20, location: " Home ", vin: "VIN1")
        var second = first
        second.location = "home"
        #expect(first.dedupeKey() == second.dedupeKey())
        second.vin = "VIN2"
        #expect(first.dedupeKey() != second.dedupeKey())
    }

    @Test func invalidNumbersDoNotEscapeCSVParser() {
        #expect(NumberParser.parseDouble("1e999") == nil)
        #expect(NumberParser.parseDouble("$1,234.50") == 1234.5)
        #expect(NumberParser.parseDouble("1.234,50 €") == 1234.5)
    }

    @Test func invalidExpenseDateThrowsInsteadOfBecomingToday() {
        let data = Data(#"{"date":"invalid","amount":12}"#.utf8)
        #expect(throws: (any Error).self) { try JSONDecoder().decode(ExpenseEntry.self, from: data) }
    }

    @Test func invalidRepeatIntervalDoesNotLoopOrDivideByZero() {
        var rule = ExpenseRepeatRule(startDate: .now, frequency: .daily)
        rule.interval = 0
        #expect(RepeatEngine.nextOccurrence(after: .now, rule: rule) == nil)
    }

    @Test func emptyWeeklyDaysDefaultsToStartWeekday() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let rule = ExpenseRepeatRule(startDate: start, frequency: .weekly, weekdays: [])
        let next = RepeatEngine.nextOccurrence(after: start, rule: rule)
        #expect(next != nil)
        #expect(next.map { $0 > start } == true)
    }

    @Test func nonfiniteEnergyHasNoDerivedPrice() {
        let entry = ExpenseEntry(date: .now, amount: 10, energyKWh: .infinity)
        #expect(entry.costPerKWh == nil)
    }
}
