//
//  LeaseReturnInspectorView.swift
//  KWh Gas Companion
//
//  Lease-return walk-around built on Tesla's Excess Wear and Use Guide.
//
//  Two separate questions, kept separate on purpose:
//    1. Is this damage normal wear or excessive? The guide answers that with thresholds (scratch length,
//       dent size and count, tread depth, wheel damage, glass chips...). `LeaseRules` encodes them.
//    2. If excessive, what could the charge be? The guide publishes NO prices. The only figures here are
//       charges real lessees reported (with the source shown), and any item can be overridden with the
//       amount from the user's own inspection report. Items with no reported figure stay unpriced.
//
//  A third-party lessor's own guide can differ: this follows Tesla's published guide. Photos, notes and
//  numbers stay on the device.
//

import SwiftUI
import PhotosUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Areas

enum LeaseZone: String, CaseIterable, Identifiable {
    case exterior, wheels, glass, interior, handBack

    var id: String { rawValue }

    var title: String {
        switch self {
        case .exterior: return "Exterior panels"
        case .wheels:   return "Wheels and tires"
        case .glass:    return "Glass and lenses"
        case .interior: return "Interior"
        case .handBack: return "Hand back and mechanical"
        }
    }
}

/// Which rule set and form an area uses.
enum LeaseAreaKind: String {
    case panel, wheel, tires, glass, interior, equipment, mechanical
}

struct LeaseArea: Identifiable, Hashable {
    let id: String
    let zone: LeaseZone
    let kind: LeaseAreaKind
    let title: String
    let detail: String
}

enum LeaseCatalog {
    static let areas: [LeaseArea] = [
        LeaseArea(id: "front", zone: .exterior, kind: .panel, title: "Front bumper and hood",
                  detail: "Scratches, dents, chips, rust, earlier repairs."),
        LeaseArea(id: "leftSide", zone: .exterior, kind: .panel, title: "Driver side",
                  detail: "Doors and fenders."),
        LeaseArea(id: "rightSide", zone: .exterior, kind: .panel, title: "Passenger side",
                  detail: "Doors and fenders."),
        LeaseArea(id: "leftRocker", zone: .exterior, kind: .panel, title: "Left rocker panel",
                  detail: "The panel under the doors."),
        LeaseArea(id: "rightRocker", zone: .exterior, kind: .panel, title: "Right rocker panel",
                  detail: "The panel under the doors."),
        LeaseArea(id: "rear", zone: .exterior, kind: .panel, title: "Rear bumper and trunk",
                  detail: "Scratches, dents, chips, rust, earlier repairs."),
        LeaseArea(id: "roof", zone: .exterior, kind: .panel, title: "Roof and pillars",
                  detail: "Scratches, dents, chips."),

        LeaseArea(id: "wheelFL", zone: .wheels, kind: .wheel, title: "Front left wheel",
                  detail: "Scratches, gouges, chips, dents, bends."),
        LeaseArea(id: "wheelFR", zone: .wheels, kind: .wheel, title: "Front right wheel",
                  detail: "Scratches, gouges, chips, dents, bends."),
        LeaseArea(id: "wheelRL", zone: .wheels, kind: .wheel, title: "Rear left wheel",
                  detail: "Scratches, gouges, chips, dents, bends."),
        LeaseArea(id: "wheelRR", zone: .wheels, kind: .wheel, title: "Rear right wheel",
                  detail: "Scratches, gouges, chips, dents, bends."),
        LeaseArea(id: "tires", zone: .wheels, kind: .tires, title: "Tires",
                  detail: "Tread depth, matching size and rating, damage."),

        LeaseArea(id: "windshield", zone: .glass, kind: .glass, title: "Windshield",
                  detail: "Chips, cracks and scratches, and whether they are in the driver's line of sight."),
        LeaseArea(id: "glassOther", zone: .glass, kind: .glass, title: "Other glass and lenses",
                  detail: "Side and rear glass, headlight and taillight lenses."),

        LeaseArea(id: "seats", zone: .interior, kind: .interior, title: "Seats and upholstery",
                  detail: "Stains, tears, burns, odors."),
        LeaseArea(id: "carpet", zone: .interior, kind: .interior, title: "Carpet and mats",
                  detail: "Stains, tears, burns, grime."),
        LeaseArea(id: "cabin", zone: .interior, kind: .interior, title: "Dash, trim, headliner and screen",
                  detail: "Tears, burns, odors, grime, equipment that does not work."),

        LeaseArea(id: "keys", zone: .handBack, kind: .equipment, title: "Key fobs and cards",
                  detail: "Everything that came with the car."),
        LeaseArea(id: "cables", zone: .handBack, kind: .equipment, title: "Charging cables and adapters",
                  detail: "The mobile connector and adapters supplied at delivery."),
        LeaseArea(id: "manual", zone: .handBack, kind: .equipment, title: "Owner's manual and accessories",
                  detail: "Anything that was in the car at lease start, in working order."),
        LeaseArea(id: "mechanical", zone: .handBack, kind: .mechanical, title: "Warning lights and maintenance",
                  detail: "Warnings must be diagnosed and repaired; worn maintenance items replaced.")
    ]

    static func area(_ id: String) -> LeaseArea? {
        areas.first { $0.id == id }
    }

    static func areas(in zone: LeaseZone) -> [LeaseArea] {
        areas.filter { $0.zone == zone }
    }
}

// MARK: - Findings

/// What the user measured or saw. Fields are shared across area kinds; each kind reads only its own.
struct LeaseFindings: Codable, Hashable {
    // Panels
    var scratchCount = 0              // scratches that break the paint
    var longestScratch: Double?       // inches
    var dentCount = 0
    var largestDent: Double?          // inches across
    var dentBreaksPaint = false
    var chipCount = 0                 // chips smaller than 1/8 in.
    var rust = false
    var poorRepair = false            // mismatched paint or parts, bubbles, swirls

    // Wheels
    var wheelDamageCount = 0          // scratches, gouges, chips or dents
    var wheelDamageInches: Double?    // cumulative length
    var wheelBentOrBroken = false
    var wheelCoverProblem = false     // missing or corroded cover, mismatched wheel

    // Tires
    var lowestTread: Double?          // in 32nds of an inch
    var tireMismatch = false          // size, rating, or mismatched tires (brand may differ)
    var tireDamage = false            // dry rot, cupped, cut, sidewall plug

    // Glass
    var glassChipCount = 0            // chips up to 1/4 in.
    var glassLargest: Double?         // inches: largest chip, crack or scratch
    var glassCrack = false
    var glassInLineOfSight = false

    // Interior
    var stainNeedsDeepClean = false
    var tears = false
    var burns = false
    var odor = false
    var grime = false
    var equipmentNotWorking = false

    // Equipment and mechanical
    var missingOrBroken = false
    var warningLight = false
    var maintenanceOverdue = false
}

struct LeaseAreaState: Codable, Hashable {
    var checked = false
    var findings = LeaseFindings()
    var note = ""
    var photoFilenames: [String] = []
    /// Amount from the user's own inspection report or a repair quote.
    var myCharge: Double?
}

// MARK: - Rules (Tesla Excess Wear and Use Guide)

struct LeaseVerdict: Equatable {
    enum Level: Equatable { case notChecked, normal, unclear, excessive }
    var level: Level
    var reasons: [String]
}

enum LeaseRules {

    static func verdict(for area: LeaseArea, state: LeaseAreaState) -> LeaseVerdict {
        guard state.checked else { return LeaseVerdict(level: .notChecked, reasons: []) }
        let f = state.findings
        var excessive: [String] = []
        var unclear: [String] = []

        switch area.kind {
        case .panel:     panel(f, &excessive, &unclear)
        case .wheel:     wheel(f, &excessive, &unclear)
        case .tires:     tires(f, &excessive, &unclear)
        case .glass:     glass(f, &excessive)
        case .interior:  interior(f, &excessive)
        case .equipment: equipment(f, &excessive)
        case .mechanical: mechanical(f, &excessive)
        }

        if !excessive.isEmpty { return LeaseVerdict(level: .excessive, reasons: excessive) }
        if !unclear.isEmpty { return LeaseVerdict(level: .unclear, reasons: unclear) }
        return LeaseVerdict(level: .normal, reasons: [])
    }

    private static func panel(_ f: LeaseFindings, _ excessive: inout [String], _ unclear: inout [String]) {
        // Scratches: not breaking the paint is normal. Breaking the paint is normal only under 4 in. and up to three per panel.
        if f.scratchCount > 0, let longest = f.longestScratch, longest >= 4 {
            excessive.append("A scratch that breaks the paint is 4 in. or longer.")
        }
        if f.scratchCount > 3 {
            excessive.append("More than three paint-breaking scratches on one panel (the guide allows up to three).")
        }

        // Dents: normal if the paint is intact, under 2 in., and at most two per panel.
        if f.dentCount > 0 {
            if f.dentBreaksPaint {
                excessive.append("A dent breaks the paint. The guide treats only unbroken-paint dents as normal.")
            }
            if let largest = f.largestDent {
                if largest > 2 {
                    excessive.append("A dent is wider than 2 in.")
                } else if largest == 2 {
                    unclear.append("A dent is exactly 2 in. The guide says under 2 in. is normal and over 2 in. is excessive.")
                }
            }
            if f.dentCount > 3 {
                excessive.append("More than three dents on one panel.")
            } else if f.dentCount == 3 {
                unclear.append("Three dents on one panel. The guide allows two as normal and calls more than three excessive, so three is not covered.")
            }
        }

        if f.chipCount >= 11 {
            excessive.append("11 or more chips smaller than 1/8 in. (10 or fewer is normal).")
        }
        if f.rust {
            excessive.append("Visible rust or corrosion.")
        }
        if f.poorRepair {
            excessive.append("Mismatched paint or parts, or a substandard earlier repair.")
        }
    }

    private static func wheel(_ f: LeaseFindings, _ excessive: inout [String], _ unclear: inout [String]) {
        if let inches = f.wheelDamageInches, inches >= 6 {
            excessive.append("Scratches, gouges, chips or dents total 6 in. or more on this wheel.")
        }
        if f.wheelDamageCount >= 3 {
            excessive.append("Three or more scratches, gouges or dents on this wheel.")
        }
        if f.wheelBentOrBroken {
            excessive.append("A bent or broken part.")
        }
        if f.wheelCoverProblem {
            excessive.append("A missing or corroded wheel cover, or a mismatched wheel.")
        }
        if f.wheelDamageCount > 0 && f.wheelDamageInches == nil {
            unclear.append("Enter the total length of the damage. Under 6 in. is normal.")
        }
    }

    private static func tires(_ f: LeaseFindings, _ excessive: inout [String], _ unclear: inout [String]) {
        if let tread = f.lowestTread {
            if tread < 4 { excessive.append("Tread is below 4/32 in.") }
        } else {
            unclear.append("Enter the lowest tread depth. It must be 4/32 in. or more.")
        }
        if f.tireMismatch {
            excessive.append("A tire does not meet the size or rating (speed, seasonal) standard, or the tires are mismatched.")
        }
        if f.tireDamage {
            excessive.append("Dry rot, cupping, a cut, or a sidewall plug.")
        }
    }

    private static func glass(_ f: LeaseFindings, _ excessive: inout [String]) {
        let anyDamage = f.glassChipCount > 0 || f.glassCrack || (f.glassLargest ?? 0) > 0
        if f.glassInLineOfSight && anyDamage {
            excessive.append("Any chip, crack or scratch in the driver's line of sight.")
        }
        if f.glassChipCount >= 2 {
            excessive.append("Two or more chips. The guide allows one chip up to 1/4 in. outside the driver's view.")
        }
        if f.glassCrack {
            excessive.append("A crack.")
        }
        if let largest = f.glassLargest, largest > 0.25 {
            excessive.append("A chip, crack or scratch larger than 1/4 in.")
        }
    }

    private static func interior(_ f: LeaseFindings, _ excessive: inout [String]) {
        if f.stainNeedsDeepClean { excessive.append("A stain that needs deep cleaning or cannot be removed.") }
        if f.tears { excessive.append("A cut, tear or rip.") }
        if f.burns { excessive.append("A burn.") }
        if f.odor { excessive.append("Cigarette smoke, mold or pet odor.") }
        if f.grime { excessive.append("Grime a regular car wash would not remove.") }
        if f.equipmentNotWorking { excessive.append("Equipment that does not work.") }
    }

    private static func equipment(_ f: LeaseFindings, _ excessive: inout [String]) {
        if f.missingOrBroken {
            excessive.append("Missing or broken: the car must come back with everything it had at lease start.")
        }
    }

    private static func mechanical(_ f: LeaseFindings, _ excessive: inout [String]) {
        if f.warningLight {
            excessive.append("A warning light that has not been diagnosed and repaired.")
        }
        if f.maintenanceOverdue {
            excessive.append("A maintenance item that is dirty, low or worn.")
        }
    }
}

// MARK: - Reported charges (not Tesla's price list)

struct LeaseReportedCharge: Identifiable, Hashable {
    let id = UUID()
    /// What the charge was for, as reported (shown in the list).
    let label: String
    /// Areas this reference point is used for. A report that names one wheel or side applies to its siblings.
    let areaIDs: [String]
    let amount: Double
    let source: String
}

/// Real charges people reported. The guide itself lists no prices, so these are reference points only:
/// the amount depends on the lessor, the car and the repair estimate behind each item.
enum LeaseReportedCharges {
    static let owner = "Tesla Photo Inspection screenshot (a Model 3 lease return)"
    static let lessee = "Individual lessee report, unverified"
    static let press = "InsideEVs report of a Las Vegas lease return"

    private static let wheels = ["wheelFL", "wheelFR", "wheelRL", "wheelRR"]

    static let all: [LeaseReportedCharge] = [
        LeaseReportedCharge(label: "Front bumper: scratch", areaIDs: ["front"], amount: 764, source: owner),
        LeaseReportedCharge(label: "Front bumper replaced for a barely visible dent (about)", areaIDs: ["front"], amount: 1000, source: lessee),
        LeaseReportedCharge(label: "Front bumper replaced", areaIDs: ["front"], amount: 1145, source: lessee),
        LeaseReportedCharge(label: "Right rocker panel: dent", areaIDs: ["rightRocker", "leftRocker"], amount: 2606, source: owner),
        LeaseReportedCharge(label: "Fender: dent", areaIDs: ["leftSide", "rightSide"], amount: 691, source: lessee),
        LeaseReportedCharge(label: "Rear right wheel: scratch", areaIDs: wheels, amount: 85, source: owner),
        LeaseReportedCharge(label: "Rims: curb rash (two rims, each)", areaIDs: wheels, amount: 85, source: press)
    ]

    static func reference(for area: LeaseArea) -> [LeaseReportedCharge] {
        all.filter { $0.areaIDs.contains(area.id) }
    }

    static func range(for area: LeaseArea) -> ClosedRange<Double>? {
        let amounts = reference(for: area).map(\.amount)
        guard let low = amounts.min(), let high = amounts.max() else { return nil }
        return low...high
    }
}

// MARK: - Estimate

struct LeaseSummary: Equatable {
    var checked = 0
    var normal = 0
    var unclear = 0
    var excessive = 0
    /// Total of the amounts we can price: your own amounts, else reported ranges.
    var priced: ClosedRange<Double> = 0...0
    var unpriced = 0
}

enum LeaseEstimator {

    static func charge(for area: LeaseArea, state: LeaseAreaState, verdict: LeaseVerdict) -> ClosedRange<Double>? {
        guard verdict.level == .excessive else { return nil }
        if let mine = state.myCharge { return max(0, mine)...max(0, mine) }
        return LeaseReportedCharges.range(for: area)
    }

    static func milesOver(_ record: LeaseReturnRecord) -> Double {
        guard let allowed = record.allowedMiles, let current = record.currentMiles else { return 0 }
        return max(0, current - allowed)
    }

    static func mileageCharge(_ record: LeaseReturnRecord) -> Double {
        milesOver(record) * max(0, record.overageRate ?? 0)
    }

    static func summary(_ record: LeaseReturnRecord) -> LeaseSummary {
        var s = LeaseSummary()
        var low = 0.0
        var high = 0.0
        for area in LeaseCatalog.areas {
            let state = record.states[area.id] ?? LeaseAreaState()
            let verdict = LeaseRules.verdict(for: area, state: state)
            switch verdict.level {
            case .notChecked: break
            case .normal:     s.checked += 1; s.normal += 1
            case .unclear:    s.checked += 1; s.unclear += 1
            case .excessive:
                s.checked += 1
                s.excessive += 1
                if let range = charge(for: area, state: state, verdict: verdict) {
                    low += range.lowerBound
                    high += range.upperBound
                } else {
                    s.unpriced += 1
                }
            }
        }
        let mileage = mileageCharge(record)
        s.priced = (low + mileage)...(high + mileage)
        return s
    }

    static func money(_ value: Double) -> String {
        let code = Locale.current.currency?.identifier ?? "USD"
        return value.formatted(.currency(code: code).precision(.fractionLength(0)))
    }

    static func rangeText(_ range: ClosedRange<Double>) -> String {
        if range.lowerBound == range.upperBound { return money(range.lowerBound) }
        return "\(money(range.lowerBound)) – \(money(range.upperBound))"
    }

    static func reportText(_ record: LeaseReturnRecord) -> String {
        var lines: [String] = ["Lease return walk-around (Tesla Excess Wear and Use Guide)", ""]
        for zone in LeaseZone.allCases {
            lines.append(zone.title)
            for area in LeaseCatalog.areas(in: zone) {
                let state = record.states[area.id] ?? LeaseAreaState()
                let verdict = LeaseRules.verdict(for: area, state: state)
                var line = "- \(area.title): \(verdict.level.label)"
                if let range = charge(for: area, state: state, verdict: verdict) {
                    line += " (\(state.myCharge == nil ? "reported" : "my") \(rangeText(range)))"
                }
                lines.append(line)
                for reason in verdict.reasons { lines.append("    \(reason)") }
                if !state.note.isEmpty { lines.append("    Note: \(state.note)") }
            }
            lines.append("")
        }
        let s = summary(record)
        lines.append("Likely excess wear: \(s.excessive) areas; could go either way: \(s.unclear)")
        lines.append("Priced from reported charges or my amounts: \(rangeText(s.priced)); \(s.unpriced) with no price on file.")
        lines.append("The guide lists no prices. Check your lease and your inspection report.")
        return lines.joined(separator: "\n")
    }
}

extension LeaseVerdict.Level {
    var label: String {
        switch self {
        case .notChecked: return "Not checked"
        case .normal:     return "Normal wear"
        case .unclear:    return "Could go either way"
        case .excessive:  return "Excess wear"
        }
    }
}

// MARK: - Record and store

struct LeaseReturnRecord: Codable, Hashable {
    var states: [String: LeaseAreaState] = [:]
    var allowedMiles: Double?
    var currentMiles: Double?
    var overageRate: Double?
}

@MainActor
final class LeaseReturnStore: ObservableObject {

    @Published private(set) var record = LeaseReturnRecord() {
        didSet { persist() }
    }

    private let filename = "lease_return_inspection_v2.json"
    private var isHydrating = true
    private var hasPendingSave = false

    init() {
        hydrate()
        isHydrating = false
    }

    func state(for id: String) -> LeaseAreaState {
        record.states[id] ?? LeaseAreaState()
    }

    func update(_ id: String, _ body: (inout LeaseAreaState) -> Void) {
        var state = state(for: id)
        body(&state)
        record.states[id] = state
    }

    func setAllowedMiles(_ value: Double?) { record.allowedMiles = value }
    func setCurrentMiles(_ value: Double?) { record.currentMiles = value }
    func setOverageRate(_ value: Double?) { record.overageRate = value }

    func addPhoto(_ data: Data, id: String) {
        guard let filename = savePhoto(data) else { return }
        update(id) { $0.photoFilenames.append(filename) }
    }

    func removePhoto(_ filename: String, id: String) {
        try? FileManager.default.removeItem(at: photoURL(filename))
        update(id) { $0.photoFilenames.removeAll { $0 == filename } }
    }

    func reset() {
        try? FileManager.default.removeItem(at: photoDirectory)
        record = LeaseReturnRecord()
    }

    // MARK: Photos

    private var documentsDirectory: URL {
        (try? FileManager.default.url(
            for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )) ?? FileManager.default.temporaryDirectory
    }

    private var photoDirectory: URL {
        documentsDirectory.appendingPathComponent("LeaseReturn")
    }

    func photoURL(_ filename: String) -> URL {
        photoDirectory.appendingPathComponent(filename)
    }

    private func savePhoto(_ data: Data) -> String? {
        try? FileManager.default.createDirectory(at: photoDirectory, withIntermediateDirectories: true)
        let filename = "\(UUID().uuidString).jpg"
        do {
            try data.write(to: photoDirectory.appendingPathComponent(filename), options: [.atomic])
            return filename
        } catch {
            return nil
        }
    }

    // MARK: Persistence

    private var saveURL: URL {
        documentsDirectory.appendingPathComponent(filename)
    }

    private func hydrate() {
        guard let data = try? Data(contentsOf: saveURL),
              let decoded = try? JSONDecoder().decode(LeaseReturnRecord.self, from: data) else { return }
        record = decoded
    }

    /// Coalesced: typing a note mutates the record on every keystroke.
    private func persist() {
        guard !isHydrating, !hasPendingSave else { return }
        hasPendingSave = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.hasPendingSave = false
            self.flush(self.record)
        }
    }

    private func flush(_ snapshot: LeaseReturnRecord) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(snapshot) else { return }
        try? data.write(to: saveURL, options: [.atomic])
    }
}

// MARK: - Screen

@MainActor
struct LeaseReturnInspectorView: View {

    @Environment(\.appThemeBox) private var themeBox
    @Environment(\.brandTheme) private var brandTheme
    @StateObject private var store = LeaseReturnStore()

    @State private var expandedID: String?
    @State private var confirmingReset = false

    private var theme: any AppThemeSpec { themeBox.base }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    summaryCard
                    diagramCard(proxy: proxy)
                    ForEach(LeaseZone.allCases) { zone in
                        zoneSection(zone)
                    }
                    mileageCard
                    avoidChargesCard
                    reportedChargesCard
                    checkYourChargesCard
                    disclaimerCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
        }
        .navigationTitle("Lease Return Inspector")
        .navigationBarTitleDisplayMode(.inline)
        .background(Rectangle().fill(theme.screenBackground).ignoresSafeArea())
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                ShareLink(item: LeaseEstimator.reportText(store.record)) {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("Share summary")

                Button {
                    confirmingReset = true
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .accessibilityLabel("Start over")
            }
        }
        .confirmationDialog("Start over?", isPresented: $confirmingReset, titleVisibility: .visible) {
            Button("Clear all answers, notes and photos", role: .destructive) {
                expandedID = nil
                store.reset()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: Colors

    private func color(for level: LeaseVerdict.Level) -> Color {
        switch level {
        case .notChecked: return Color.secondary
        case .normal:     return brandTheme.tokens.success
        case .unclear:    return brandTheme.tokens.warning
        case .excessive:  return brandTheme.tokens.danger
        }
    }

    private func verdict(_ area: LeaseArea) -> LeaseVerdict {
        LeaseRules.verdict(for: area, state: store.state(for: area.id))
    }

    // MARK: Summary

    private var summaryCard: some View {
        let s = LeaseEstimator.summary(store.record)

        return VStack(alignment: .leading, spacing: 8) {
            Text("POSSIBLE CHARGES AT TURN-IN")
                .font(.caption.weight(.semibold))
                .tracking(1.2)
                .foregroundStyle(.secondary)

            Text(s.excessive == 0 ? "No excess wear flagged" : LeaseEstimator.rangeText(s.priced))
                .font(.system(.largeTitle, weight: .semibold))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)

            Text(summaryLine(s))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 14) {
                countChip(s.normal, "Normal", .normal)
                countChip(s.unclear, "Unclear", .unclear)
                countChip(s.excessive, "Excess", .excessive)
            }
            .padding(.top, 2)

            ProgressView(value: Double(s.checked), total: Double(max(1, LeaseCatalog.areas.count)))
                .tint(theme.accent)
                .padding(.top, 4)
            Text("\(s.checked) of \(LeaseCatalog.areas.count) areas checked")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private func summaryLine(_ s: LeaseSummary) -> String {
        if s.checked == 0 {
            return "Walk around the car and check each area against Tesla's guide."
        }
        if s.excessive == 0 {
            return "Nothing over the guide's limits so far. Normal wear is not charged."
        }
        var line = "Priced from your own amounts and charges others reported."
        if s.unpriced > 0 {
            line += " \(s.unpriced) flagged area(s) have no price on file; enter the amount from your report or a body-shop quote."
        }
        return line
    }

    private func countChip(_ value: Int, _ label: String, _ level: LeaseVerdict.Level) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color(for: level))
                .frame(width: 8, height: 8)
            Text("\(value) \(label)")
                .font(.footnote.weight(.medium))
                .monospacedDigit()
        }
    }

    // MARK: Diagram

    private func diagramCard(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("TAP AN AREA")
                .font(.caption.weight(.semibold))
                .tracking(1.2)
                .foregroundStyle(.secondary)

            LeaseCarDiagram(
                tint: { id in
                    guard let area = LeaseCatalog.area(id) else { return Color.secondary }
                    return color(for: verdict(area).level)
                },
                outline: theme.separator,
                onSelect: { id in
                    expandedID = id
                    withAnimation { proxy.scrollTo(id, anchor: .center) }
                }
            )
            .frame(maxWidth: .infinity)

            Text("Front of the car is at the top. Green is normal wear, amber could go either way, red is excess wear, grey is not checked yet.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    // MARK: Zones

    private func zoneSection(_ zone: LeaseZone) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TeslaSectionLabel(zone.title)
            ForEach(LeaseCatalog.areas(in: zone)) { area in
                LeaseAreaRow(
                    area: area,
                    state: store.state(for: area.id),
                    store: store,
                    theme: theme,
                    levelColor: { color(for: $0) },
                    isExpanded: expandedID == area.id,
                    onToggle: { expandedID = (expandedID == area.id) ? nil : area.id }
                )
                .id(area.id)
            }
        }
    }

    // MARK: Mileage

    private var mileageCard: some View {
        let record = store.record
        let over = LeaseEstimator.milesOver(record)

        return VStack(alignment: .leading, spacing: 10) {
            TeslaSectionLabel("Mileage")

            Text("Your allowance and the per-mile fee are in your lease agreement.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            numberField("Miles allowed on the lease", value: record.allowedMiles) { store.setAllowedMiles($0) }
            numberField("Miles on the car now", value: record.currentMiles) { store.setCurrentMiles($0) }
            numberField("Fee per extra mile (from your lease)", value: record.overageRate) { store.setOverageRate($0) }

            if over > 0 {
                Text("\(Int(over)) miles over: about \(LeaseEstimator.money(LeaseEstimator.mileageCharge(record)))")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            } else if record.allowedMiles != nil && record.currentMiles != nil {
                Text("Under your allowance so far.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private func numberField(_ title: String, value: Double?, onChange: @escaping (Double?) -> Void) -> some View {
        let binding = Binding<Double?>(get: { value }, set: { onChange($0) })
        return VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("0", value: binding, format: .number)
                .keyboardType(.decimalPad)
                .textFieldStyle(.roundedBorder)
        }
    }

    // MARK: Guidance

    private var avoidChargesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            TeslaSectionLabel("Avoid excess charges")
            bullet("The self-inspection happens before your lease ends, so there may be time to repair damage first.")
            bullet("Check whether your insurance covers any of it. You can have Tesla or a Tesla Certified Collision Center repair it, and ask your End of Lease Specialist whether the manufacturer's warranty covers an issue.")
            bullet("After repairs, tell Tesla. You may need to send receipts and proof before the excess wear charges are removed.")
            bullet("Normal wear includes a few small door dings, chips or scratches. These are not charged.")
            bullet("If a third-party lessor holds your lease, their lease-end rules can differ. Ask them.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private var reportedChargesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            TeslaSectionLabel("Charges people have reported")
            Text("Tesla's guide lists no prices. These are real charges, shown only as reference points. Your amounts depend on your lessor, car and repair estimate.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(LeaseReportedCharges.all) { item in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.label)
                            .font(.subheadline)
                        Text(item.source)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Text(LeaseEstimator.money(item.amount))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private var checkYourChargesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            TeslaSectionLabel("If you were charged")
            bullet("Check each charge against the guide's limits above: scratch length and whether the paint is broken, dent size and count per panel, wheel damage total, tread depth. Measure from the inspection photos.")
            bullet("Charges only apply to excess wear. A charge for damage inside the normal limits is worth questioning.")
            bullet("The guide is not all-inclusive, and it is unclear in places (three dents on one panel, for example). Ask Tesla to show which rule an item broke.")
            bullet("Ask for the itemized report with photos, and get a body-shop quote to compare. Dispute in writing and keep copies.")
            bullet("The Federal Reserve's leasing guidance says wear standards in a lease must be reasonable, and state law may limit what a lessor can charge. Check your state's rules.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("•").foregroundStyle(.secondary)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var disclaimerCard: some View {
        Text("This follows Tesla's published Excess Wear and Use Guide. Your lessor's guide and your lease control what you are charged, and the final call is theirs. Verdicts and amounts here are estimates, not legal or financial advice. Photos, notes and numbers stay on this device.")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }
}

// MARK: - Area row

@MainActor
private struct LeaseAreaRow: View {

    let area: LeaseArea
    let state: LeaseAreaState
    @ObservedObject var store: LeaseReturnStore
    let theme: any AppThemeSpec
    let levelColor: (LeaseVerdict.Level) -> Color
    let isExpanded: Bool
    let onToggle: () -> Void

    @State private var noteDraft: String = ""
    @State private var pickerItem: PhotosPickerItem?
    @State private var showingCamera = false

    private var verdict: LeaseVerdict { LeaseRules.verdict(for: area, state: state) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if isExpanded { details }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
        .onAppear { noteDraft = state.note }
        .onChange(of: pickerItem) { _, newValue in
            guard let newValue else { return }
            Task {
                if let data = try? await newValue.loadTransferable(type: Data.self) {
                    store.addPhoto(data, id: area.id)
                }
                pickerItem = nil
            }
        }
        #if canImport(UIKit)
        .fullScreenCover(isPresented: $showingCamera) {
            DeliveryPhotoCamera { data in
                store.addPhoto(data, id: area.id)
            }
            .ignoresSafeArea()
        }
        #endif
    }

    // MARK: Header

    private var header: some View {
        Button(action: onToggle) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(area.title)
                        .font(.system(.body, weight: .semibold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                    Text(area.detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    verdictBadge
                    chargeLabel
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var verdictBadge: some View {
        Text(verdict.level.label)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(levelColor(verdict.level))
    }

    @ViewBuilder
    private var chargeLabel: some View {
        if let range = LeaseEstimator.charge(for: area, state: state, verdict: verdict) {
            Text(state.myCharge == nil ? "reported \(LeaseEstimator.rangeText(range))" : LeaseEstimator.rangeText(range))
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        } else if verdict.level == .excessive {
            Text("no price on file")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Details

    private var details: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()

            Toggle("I checked this area", isOn: checkedBinding)
                .font(.subheadline.weight(.semibold))

            if state.checked {
                form
                reasons
                chargeField
            }

            TextField("Note: what you saw and where", text: $noteDraft, axis: .vertical)
                .font(.footnote)
                .lineLimit(2...6)
                .onChange(of: noteDraft) { _, newValue in
                    store.update(area.id) { $0.note = newValue }
                }

            photos
        }
    }

    @ViewBuilder
    private var reasons: some View {
        if !verdict.reasons.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(verdict.reasons, id: \.self) { reason in
                    Text("• \(reason)")
                        .font(.footnote)
                        .foregroundStyle(levelColor(verdict.level))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } else if verdict.level == .normal {
            Text("Within the guide's normal wear. Not charged.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Forms by kind

    @ViewBuilder
    private var form: some View {
        switch area.kind {
        case .panel:
            panelForm
        case .wheel:
            wheelForm
        case .tires:
            tiresForm
        case .glass:
            glassForm
        case .interior:
            interiorForm
        case .equipment:
            toggle("Something is missing or broken", \.missingOrBroken)
        case .mechanical:
            VStack(alignment: .leading, spacing: 8) {
                toggle("A warning light is on or was never diagnosed", \.warningLight)
                toggle("A maintenance item is dirty, low or worn", \.maintenanceOverdue)
            }
        }
    }

    private var panelForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Count only damage that breaks the paint for scratches. Dents and dings count even if the paint is intact.")
                .font(.caption)
                .foregroundStyle(.secondary)
            stepper("Scratches that break the paint", \.scratchCount)
            if state.findings.scratchCount > 0 {
                number("Longest scratch (inches)", \.longestScratch)
            }
            stepper("Dents or dings on this panel", \.dentCount)
            if state.findings.dentCount > 0 {
                number("Widest dent (inches)", \.largestDent)
                toggle("A dent breaks the paint", \.dentBreaksPaint)
            }
            stepper("Chips smaller than 1/8 in.", \.chipCount)
            toggle("Visible rust or corrosion", \.rust)
            toggle("Mismatched paint or parts, or a poor earlier repair", \.poorRepair)
        }
    }

    private var wheelForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            stepper("Scratches, gouges or dents", \.wheelDamageCount)
            if state.findings.wheelDamageCount > 0 {
                number("Total length of damage (inches)", \.wheelDamageInches)
            }
            toggle("A bent or broken part", \.wheelBentOrBroken)
            toggle("Missing or corroded wheel cover, or mismatched wheel", \.wheelCoverProblem)
        }
    }

    private var tiresForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Penny test: put a penny upside down in the shallowest groove. If the tread covers part of Lincoln's head it is about 4/32 in. or more.")
                .font(.caption)
                .foregroundStyle(.secondary)
            number("Lowest tread depth (32nds of an inch)", \.lowestTread)
            toggle("Wrong size or rating, or mismatched tires (brand may differ)", \.tireMismatch)
            toggle("Dry rot, cupping, a cut, or a sidewall plug", \.tireDamage)
        }
    }

    private var glassForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            stepper("Chips up to 1/4 in.", \.glassChipCount)
            number("Largest chip, crack or scratch (inches)", \.glassLargest)
            toggle("A crack", \.glassCrack)
            toggle("Any damage is in the driver's line of sight", \.glassInLineOfSight)
        }
    }

    private var interiorForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            toggle("A stain that needs deep cleaning or will not come out", \.stainNeedsDeepClean)
            toggle("A cut, tear or rip", \.tears)
            toggle("A burn", \.burns)
            toggle("Smoke, mold or pet odor", \.odor)
            toggle("Grime a regular car wash would not remove", \.grime)
            toggle("Equipment that does not work", \.equipmentNotWorking)
        }
    }

    // MARK: Field helpers

    private func bindFinding<T>(_ keyPath: WritableKeyPath<LeaseFindings, T>) -> Binding<T> {
        Binding(
            get: { state.findings[keyPath: keyPath] },
            set: { value in store.update(area.id) { $0.findings[keyPath: keyPath] = value } }
        )
    }

    private var checkedBinding: Binding<Bool> {
        Binding(
            get: { state.checked },
            set: { value in store.update(area.id) { $0.checked = value } }
        )
    }

    private func toggle(_ title: String, _ keyPath: WritableKeyPath<LeaseFindings, Bool>) -> some View {
        Toggle(title, isOn: bindFinding(keyPath))
            .font(.subheadline)
    }

    private func stepper(_ title: String, _ keyPath: WritableKeyPath<LeaseFindings, Int>) -> some View {
        Stepper(value: bindFinding(keyPath), in: 0...50) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                Text("\(state.findings[keyPath: keyPath])")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
        }
    }

    private func number(_ title: String, _ keyPath: WritableKeyPath<LeaseFindings, Double?>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("0", value: bindFinding(keyPath), format: .number)
                .keyboardType(.decimalPad)
                .textFieldStyle(.roundedBorder)
        }
    }

    @ViewBuilder
    private var chargeField: some View {
        if verdict.level == .excessive {
            let binding = Binding<Double?>(
                get: { state.myCharge },
                set: { value in store.update(area.id) { $0.myCharge = value } }
            )
            VStack(alignment: .leading, spacing: 4) {
                Text("Charge on your report, or a repair quote")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack {
                    TextField("Enter an amount", value: binding, format: .number)
                        .keyboardType(.decimalPad)
                        .textFieldStyle(.roundedBorder)
                    if state.myCharge != nil {
                        Button("Clear") { store.update(area.id) { $0.myCharge = nil } }
                            .font(.footnote)
                    }
                }
            }
        }
    }

    // MARK: Photos

    private var photos: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !state.photoFilenames.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(state.photoFilenames, id: \.self) { filename in
                            photoThumb(filename)
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                #if canImport(UIKit)
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button {
                        showingCamera = true
                    } label: {
                        Label("Camera", systemImage: "camera")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                }
                #endif

                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Label("Photo", systemImage: "photo.on.rectangle")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func photoThumb(_ filename: String) -> some View {
        let url = store.photoURL(filename)
        return Group {
            #if canImport(UIKit)
            if let data = try? Data(contentsOf: url), let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 78, height: 78)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        Button {
                            store.removePhoto(filename, id: area.id)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.white, .black.opacity(0.55))
                        }
                        .buttonStyle(.plain)
                        .padding(3)
                        .accessibilityLabel("Remove photo")
                    }
            } else {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(theme.pillTint.opacity(0.3))
                    .frame(width: 78, height: 78)
            }
            #else
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(theme.pillTint.opacity(0.3))
                .frame(width: 78, height: 78)
            #endif
        }
    }
}

// MARK: - Car diagram

/// Top-down schematic. Each shape is a tappable area tinted by its verdict; front is at the top.
private struct LeaseCarDiagram: View {

    let tint: (String) -> Color
    let outline: Color
    let onSelect: (String) -> Void

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 44, style: .continuous)
                .stroke(outline, lineWidth: 2)
                .frame(width: 104, height: 232)

            zone("front", width: 80, height: 40, corner: 16, x: 0, y: -96)
            zone("windshield", width: 62, height: 28, corner: 8, x: 0, y: -52)
            zone("roof", width: 62, height: 50, corner: 10, x: 0, y: -4)
            zone("glassOther", width: 62, height: 24, corner: 8, x: 0, y: 40)
            zone("rear", width: 80, height: 40, corner: 16, x: 0, y: 92)
            zone("leftSide", width: 16, height: 84, corner: 8, x: -40, y: -14)
            zone("rightSide", width: 16, height: 84, corner: 8, x: 40, y: -14)
            zone("leftRocker", width: 10, height: 44, corner: 5, x: -50, y: 56)
            zone("rightRocker", width: 10, height: 44, corner: 5, x: 50, y: 56)
            zone("wheelFL", width: 14, height: 38, corner: 7, x: -68, y: -64)
            zone("wheelFR", width: 14, height: 38, corner: 7, x: 68, y: -64)
            zone("wheelRL", width: 14, height: 38, corner: 7, x: -68, y: 64)
            zone("wheelRR", width: 14, height: 38, corner: 7, x: 68, y: 64)
        }
        .frame(width: 180, height: 264)
    }

    private func zone(_ id: String, width: CGFloat, height: CGFloat, corner: CGFloat, x: CGFloat, y: CGFloat) -> some View {
        let color = tint(id)
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        return Button {
            onSelect(id)
        } label: {
            shape
                .fill(color.opacity(0.28))
                .overlay(shape.stroke(color, lineWidth: 1.5))
                .frame(width: width, height: height)
        }
        .buttonStyle(.plain)
        .offset(x: x, y: y)
        .accessibilityLabel(LeaseCatalog.area(id)?.title ?? id)
    }
}
