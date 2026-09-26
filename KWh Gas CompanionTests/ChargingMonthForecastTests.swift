import Foundation
import Testing
@testable import KWh_Gas_Companion

struct ChargingMonthForecastTests {
    @Test func separatesChargingFromLeaseAndExcludesMatchingImport() {
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 9, day: 10, hour: 12))!
        let start = now.addingTimeInterval(-3600)
        var manual = ExpenseEntry(date: now, amount: 12, category: "Home Charging",
                                  energyKWh: 30, location: "Home", isEnergy: true)
        manual.charging = ChargingDetails(startDate: start, energyAddedKWh: 30)
        let lease = ExpenseEntry(date: now, amount: 657.56, category: "Lease", isEnergy: false)
        let duplicate = TeslaFiSession(startDate: start, endDate: now,
                                       energyAddedKWh: 30, cost: 12, location: "Home")
        let fast = TeslaFiSession(startDate: now.addingTimeInterval(-86400),
                                  endDate: now.addingTimeInterval(-86000),
                                  energyAddedKWh: 20, cost: 8, location: "Supercharger")
        let result = ChargingMonthForecast.make(entries: [manual, lease],
                                                 sessions: [duplicate, fast], now: now, calendar: calendar)
        #expect(result.home == 12)
        #expect(result.dcFast == 8)
        #expect(result.spent == 20)
        #expect(result.importedCount == 1)
        #expect(result.entryCount == 1)
        #expect(result.daysElapsed == 10)
        #expect(result.daysInMonth == 30)
        #expect(result.projected == 60)
    }
}
