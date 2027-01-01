import Testing
@testable import KWh_Gas_Companion

struct StateElectricityTests {
    @Test func everyStateIsListedOnceWithASanePrice() {
        #expect(StateElectricity.all.count == 51)
        #expect(Set(StateElectricity.all.map(\.code)).count == 51)
        #expect(Set(StateElectricity.all.map(\.name)).count == 51)
        #expect(StateElectricity.all.allSatisfy { (5...60).contains($0.centsPerKWh) })
    }

    @Test func costMatchesTheSourcesOwnExample() throws {
        // Home Cost Pulse lists New York at $9.08 per 100 miles, at 3.5 mi/kWh with 10% losses.
        let newYork = try #require(StateElectricity.price("ny"))
        let cost = try #require(StateElectricity.cost(miles: 100, milesPerKWh: 3.5, dollarsPerKWh: newYork.dollarsPerKWh))
        #expect(abs(cost - 9.08) < 0.01)
        #expect(StateElectricity.cost(miles: 100, milesPerKWh: 0, dollarsPerKWh: 0.2) == nil)
    }

    @Test func statePagesUseTheSitesAddresses() {
        #expect(StateElectricity.price("DC")?.page.absoluteString == "https://homecostpulse.com/electricity-rates/district-of-columbia/")
    }
}
