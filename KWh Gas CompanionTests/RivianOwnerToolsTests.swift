import Foundation
import Testing
@testable import KWh_Gas_Companion

struct RivianOwnerToolsTests {

    // MARK: Tire log

    @Test
    func milesPerKWhNeedsMilesAndEnergy() {
        let set = RivianTireSet(name: "A", size: "", startOdometer: 1_000, currentOdometer: 1_500, kWhUsed: 200)
        #expect(set.miles == 500)
        #expect(set.milesPerKWh == 2.5)

        let noEnergy = RivianTireSet(name: "B", size: "", startOdometer: 0, currentOdometer: 500, kWhUsed: 0)
        #expect(noEnergy.milesPerKWh == nil)

        let backwards = RivianTireSet(name: "C", size: "", startOdometer: 500, currentOdometer: 400, kWhUsed: 10)
        #expect(backwards.miles == 0)
        #expect(backwards.milesPerKWh == nil)
    }

    @Test
    func rankingSkipsShortSetsAndSortsBestFirst() {
        let best = RivianTireSet(name: "Best", size: "", startOdometer: 0, currentOdometer: 1_000, kWhUsed: 350)
        let worse = RivianTireSet(name: "Worse", size: "", startOdometer: 0, currentOdometer: 1_000, kWhUsed: 400)
        let tooShort = RivianTireSet(name: "Short", size: "", startOdometer: 0, currentOdometer: 50, kWhUsed: 10)

        let ranked = RivianTireStats.ranked([worse, tooShort, best])

        #expect(ranked.map(\.name) == ["Best", "Worse"])
    }

    @Test
    func percentVersusBestIsNegativeForWorseSets() {
        #expect(RivianTireStats.percentVersusBest(best: 3.0, value: 2.7) < 0)
        #expect(RivianTireStats.percentVersusBest(best: 0, value: 2.7) == 0)
    }

    @MainActor
    @Test
    func tireStorePersistsAcrossInstances() throws {
        let suite = "RivianTireTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let first = RivianTireLogStore(defaults: defaults)
        let set = RivianTireSet(name: "Winter", size: "275/65R18", startOdometer: 0, currentOdometer: 300, kWhUsed: 120)
        first.upsert(set)

        let second = RivianTireLogStore(defaults: defaults)
        #expect(second.sets == [set])

        second.delete(ids: [set.id])
        #expect(RivianTireLogStore(defaults: defaults).sets.isEmpty)
    }

    // MARK: Order tracker

    @Test
    func vinValidationRejectsBadLengthAndBannedLetters() {
        var order = RivianOrder()
        order.vin = "7FCTGAAL5NN000001"
        #expect(order.hasValidVIN)

        order.vin = " 7fctgaal5nn000001 "
        #expect(order.hasValidVIN)
        #expect(order.normalizedVIN == "7FCTGAAL5NN000001")

        order.vin = "7FCTGAAL5NN00000"
        #expect(!order.hasValidVIN)

        order.vin = "7FCTGAAL5NN00000O"
        #expect(!order.hasValidVIN)
    }

    @Test
    func progressRunsFromZeroToOne() {
        var order = RivianOrder()
        order.stage = .orderPlaced
        #expect(order.progress == 0)
        order.stage = .delivered
        #expect(order.progress == 1)
    }

    @Test
    func daysUntilDeliveryCountsCalendarDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let now = try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 10, hour: 23)))

        var order = RivianOrder()
        order.stage = .deliveryScheduled
        #expect(order.daysUntilDelivery(from: now, calendar: calendar) == nil)

        order.deliveryDate = calendar.date(from: DateComponents(year: 2027, month: 1, day: 12, hour: 1))
        #expect(order.daysUntilDelivery(from: now, calendar: calendar) == 2)

        order.deliveryDate = calendar.date(from: DateComponents(year: 2027, month: 1, day: 9))
        #expect(order.daysUntilDelivery(from: now, calendar: calendar) == -1)

        order.stage = .delivered
        #expect(order.daysUntilDelivery(from: now, calendar: calendar) == nil)
    }

    @MainActor
    @Test
    func orderStorePersistsAcrossInstances() throws {
        let suite = "RivianOrderTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let first = RivianOrderStore(defaults: defaults)
        var order = RivianOrder()
        order.model = .r1s
        order.stage = .vinAssigned
        first.upsert(order)

        let second = RivianOrderStore(defaults: defaults)
        #expect(second.orders.count == 1)
        #expect(second.orders.first?.model == .r1s)
        #expect(second.orders.first?.stage == .vinAssigned)
    }
}
