import Foundation
import Testing
@testable import KWh_Gas_Companion

/// Encodes the thresholds in Tesla's Excess Wear and Use Guide. If the guide changes, change these first.
struct LeaseRulesTests {

    private func verdict(_ id: String, _ edit: (inout LeaseFindings) -> Void) -> LeaseVerdict {
        let area = LeaseCatalog.area(id)!
        var state = LeaseAreaState()
        state.checked = true
        edit(&state.findings)
        return LeaseRules.verdict(for: area, state: state)
    }

    @Test func uncheckedAreaHasNoVerdict() {
        let area = LeaseCatalog.area("front")!
        #expect(LeaseRules.verdict(for: area, state: LeaseAreaState()).level == .notChecked)
    }

    // MARK: Panels

    @Test func shortPaintBreakingScratchesAreNormalUpToThree() {
        #expect(verdict("front") { $0.scratchCount = 3; $0.longestScratch = 3.9 }.level == .normal)
    }

    @Test func scratchOfFourInchesOrMoreIsExcessive() {
        #expect(verdict("front") { $0.scratchCount = 1; $0.longestScratch = 4 }.level == .excessive)
        #expect(verdict("front") { $0.scratchCount = 4; $0.longestScratch = 1 }.level == .excessive)
    }

    @Test func dentsUnderTwoInchesAndTwoPerPanelAreNormal() {
        #expect(verdict("rightRocker") { $0.dentCount = 2; $0.largestDent = 1.5 }.level == .normal)
    }

    @Test func dentWiderThanTwoInchesOrBreakingPaintIsExcessive() {
        #expect(verdict("rightRocker") { $0.dentCount = 1; $0.largestDent = 2.5 }.level == .excessive)
        #expect(verdict("rightRocker") { $0.dentCount = 1; $0.largestDent = 1; $0.dentBreaksPaint = true }.level == .excessive)
    }

    @Test func threeDentsAndExactlyTwoInchesAreUnclearNotGuessed() {
        #expect(verdict("rightRocker") { $0.dentCount = 3; $0.largestDent = 1 }.level == .unclear)
        #expect(verdict("rightRocker") { $0.dentCount = 1; $0.largestDent = 2 }.level == .unclear)
        #expect(verdict("rightRocker") { $0.dentCount = 4; $0.largestDent = 1 }.level == .excessive)
    }

    @Test func chipsTenOrFewerNormalElevenExcessive() {
        #expect(verdict("roof") { $0.chipCount = 10 }.level == .normal)
        #expect(verdict("roof") { $0.chipCount = 11 }.level == .excessive)
    }

    @Test func rustAndPoorRepairAreExcessive() {
        #expect(verdict("rear") { $0.rust = true }.level == .excessive)
        #expect(verdict("rear") { $0.poorRepair = true }.level == .excessive)
    }

    // MARK: Wheels and tires

    @Test func wheelUnderSixInchesAndUnderThreeMarksIsNormal() {
        #expect(verdict("wheelRR") { $0.wheelDamageCount = 2; $0.wheelDamageInches = 5.9 }.level == .normal)
    }

    @Test func wheelSixInchesOrThreeMarksOrBentIsExcessive() {
        #expect(verdict("wheelRR") { $0.wheelDamageCount = 1; $0.wheelDamageInches = 6 }.level == .excessive)
        #expect(verdict("wheelRR") { $0.wheelDamageCount = 3; $0.wheelDamageInches = 2 }.level == .excessive)
        #expect(verdict("wheelRR") { $0.wheelBentOrBroken = true }.level == .excessive)
    }

    @Test func wheelDamageWithoutLengthAsksForIt() {
        #expect(verdict("wheelRR") { $0.wheelDamageCount = 1 }.level == .unclear)
    }

    @Test func tireTreadBelowFourThirtySecondsIsExcessive() {
        #expect(verdict("tires") { $0.lowestTread = 4 }.level == .normal)
        #expect(verdict("tires") { $0.lowestTread = 3 }.level == .excessive)
        #expect(verdict("tires") { _ in }.level == .unclear)   // no tread entered yet
        #expect(verdict("tires") { $0.lowestTread = 6; $0.tireDamage = true }.level == .excessive)
    }

    // MARK: Glass

    @Test func glassOneSmallChipOutsideViewIsNormal() {
        #expect(verdict("windshield") { $0.glassChipCount = 1; $0.glassLargest = 0.25 }.level == .normal)
    }

    @Test func glassTwoChipsLargerChipCrackOrDriverViewIsExcessive() {
        #expect(verdict("windshield") { $0.glassChipCount = 2 }.level == .excessive)
        #expect(verdict("windshield") { $0.glassChipCount = 1; $0.glassLargest = 0.3 }.level == .excessive)
        #expect(verdict("windshield") { $0.glassCrack = true }.level == .excessive)
        #expect(verdict("windshield") { $0.glassChipCount = 1; $0.glassInLineOfSight = true }.level == .excessive)
    }

    // MARK: Interior, equipment, mechanical

    @Test func interiorProblemsAreExcessiveAndCleanIsNormal() {
        #expect(verdict("seats") { _ in }.level == .normal)
        #expect(verdict("seats") { $0.tears = true }.level == .excessive)
        #expect(verdict("seats") { $0.odor = true }.level == .excessive)
    }

    @Test func missingEquipmentAndWarningLightsAreExcessive() {
        #expect(verdict("keys") { $0.missingOrBroken = true }.level == .excessive)
        #expect(verdict("mechanical") { $0.warningLight = true }.level == .excessive)
    }

    // MARK: Charges

    @Test func chargeOnlyForExcessAndOwnAmountWins() {
        let area = LeaseCatalog.area("front")!
        var state = LeaseAreaState()
        state.checked = true
        state.findings.scratchCount = 1
        state.findings.longestScratch = 5

        let excessive = LeaseRules.verdict(for: area, state: state)
        #expect(LeaseEstimator.charge(for: area, state: state, verdict: excessive) == 764...1145)

        state.myCharge = 900
        #expect(LeaseEstimator.charge(for: area, state: state, verdict: excessive) == 900...900)

        let normal = LeaseVerdict(level: .normal, reasons: [])
        #expect(LeaseEstimator.charge(for: area, state: state, verdict: normal) == nil)
    }

    @Test func areaWithNoReportedChargeStaysUnpriced() {
        let area = LeaseCatalog.area("seats")!
        var state = LeaseAreaState()
        state.checked = true
        state.findings.tears = true
        let v = LeaseRules.verdict(for: area, state: state)
        #expect(LeaseEstimator.charge(for: area, state: state, verdict: v) == nil)

        var record = LeaseReturnRecord()
        record.states["seats"] = state
        let summary = LeaseEstimator.summary(record)
        #expect(summary.excessive == 1)
        #expect(summary.unpriced == 1)
        #expect(summary.priced == 0...0)
    }

    @Test func mileageChargeUsesTheLeaseRate() {
        var record = LeaseReturnRecord()
        record.allowedMiles = 30000
        record.currentMiles = 31000
        record.overageRate = 0.25
        #expect(LeaseEstimator.milesOver(record) == 1000)
        #expect(LeaseEstimator.mileageCharge(record) == 250)
        #expect(LeaseEstimator.summary(record).priced == 250...250)
    }
}
