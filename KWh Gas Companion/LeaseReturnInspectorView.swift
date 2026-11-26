//
//  LeaseReturnInspectorView.swift
//  KWh Gas Companion
//
//  Lease-return walk-around: tap an area on the car (or pick it from the list), grade it, attach photos
//  and notes, and see a rough range for what turn-in charges could be.
//
//  The dollar ranges are editable placeholders, not Tesla's or any lessor's price list. Every flagged
//  area has a "My estimate" field so the user can enter the amount from their own lease paperwork.
//  Photos, notes and numbers stay on the device.
//

import SwiftUI
import PhotosUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Catalog

enum LeaseCondition: String, Codable, CaseIterable, Identifiable, Sendable {
    case unchecked, ok, minor, major

    var id: String { rawValue }

    var title: String {
        switch self {
        case .unchecked: return "Not checked"
        case .ok:        return "Fine"
        case .minor:     return "Minor"
        case .major:     return "Major"
        }
    }
}

enum LeaseZone: String, CaseIterable, Identifiable {
    case exterior, wheels, glass, interior, handBack

    var id: String { rawValue }

    var title: String {
        switch self {
        case .exterior: return "Exterior panels"
        case .wheels:   return "Wheels and tires"
        case .glass:    return "Glass and lights"
        case .interior: return "Interior"
        case .handBack: return "Hand back"
        }
    }
}

struct LeaseCheckDef: Identifiable, Hashable {
    let id: String
    let zone: LeaseZone
    let title: String
    let detail: String
    /// Rough charge if graded Minor / Major. Placeholders the user can override per item.
    let minor: ClosedRange<Double>
    let major: ClosedRange<Double>
}

enum LeaseCatalog {
    static let items: [LeaseCheckDef] = [
        LeaseCheckDef(id: "front", zone: .exterior, title: "Front bumper and hood",
                      detail: "Scuffs, stone chips, cracks, paint transfer.", minor: 75...250, major: 250...900),
        LeaseCheckDef(id: "leftSide", zone: .exterior, title: "Driver side",
                      detail: "Doors and fenders: dings, door-edge chips, long scratches.", minor: 75...250, major: 250...900),
        LeaseCheckDef(id: "rightSide", zone: .exterior, title: "Passenger side",
                      detail: "Doors and fenders: dings, door-edge chips, long scratches.", minor: 75...250, major: 250...900),
        LeaseCheckDef(id: "rear", zone: .exterior, title: "Rear bumper and trunk",
                      detail: "Parking scuffs, trunk-edge chips, cracked trim.", minor: 75...250, major: 250...900),
        LeaseCheckDef(id: "roof", zone: .exterior, title: "Roof and pillars",
                      detail: "Dents, scratches, chips along the edges.", minor: 75...250, major: 250...900),

        LeaseCheckDef(id: "wheelFL", zone: .wheels, title: "Front left wheel",
                      detail: "Curb rash, scrapes, bends. Check the outer lip.", minor: 85...150, major: 250...600),
        LeaseCheckDef(id: "wheelFR", zone: .wheels, title: "Front right wheel",
                      detail: "Curb rash, scrapes, bends. Check the outer lip.", minor: 85...150, major: 250...600),
        LeaseCheckDef(id: "wheelRL", zone: .wheels, title: "Rear left wheel",
                      detail: "Curb rash, scrapes, bends. Check the outer lip.", minor: 85...150, major: 250...600),
        LeaseCheckDef(id: "wheelRR", zone: .wheels, title: "Rear right wheel",
                      detail: "Curb rash, scrapes, bends. Check the outer lip.", minor: 85...150, major: 250...600),
        LeaseCheckDef(id: "tires", zone: .wheels, title: "Tires",
                      detail: "Tread depth (penny test), cuts, bulges, and matching brand and size on each axle.",
                      minor: 150...400, major: 600...1400),

        LeaseCheckDef(id: "windshield", zone: .glass, title: "Windshield",
                      detail: "Chips and cracks, especially in the driver's view.", minor: 50...150, major: 400...1500),
        LeaseCheckDef(id: "glassOther", zone: .glass, title: "Other glass, mirrors and lights",
                      detail: "Rear glass, side glass, mirror housings, headlight and taillight lenses.", minor: 50...200, major: 200...800),

        LeaseCheckDef(id: "seats", zone: .interior, title: "Seats and upholstery",
                      detail: "Stains, tears, burns, scuffed bolsters.", minor: 75...250, major: 300...1200),
        LeaseCheckDef(id: "dash", zone: .interior, title: "Dash, trim and screen",
                      detail: "Scratches, scuffs, screen marks, loose or cracked trim.", minor: 50...200, major: 200...900),
        LeaseCheckDef(id: "carpet", zone: .interior, title: "Carpet and mats",
                      detail: "Stains, burns, salt marks.", minor: 50...150, major: 150...600),
        LeaseCheckDef(id: "headliner", zone: .interior, title: "Headliner and odors",
                      detail: "Stains or marks overhead; smoke, pet or food smells.", minor: 100...300, major: 300...1000),

        LeaseCheckDef(id: "keys", zone: .handBack, title: "Key cards",
                      detail: "Every key card that came with the car.", minor: 25...100, major: 50...200),
        LeaseCheckDef(id: "connector", zone: .handBack, title: "Mobile connector and adapters",
                      detail: "The charging cable and adapters supplied at delivery.", minor: 100...250, major: 150...350),
        LeaseCheckDef(id: "mods", zone: .handBack, title: "Aftermarket changes",
                      detail: "Window tint, wraps, non-factory wheels and similar should be removed or restored.",
                      minor: 100...500, major: 500...2000)
    ]

    static func item(_ id: String) -> LeaseCheckDef? {
        items.first { $0.id == id }
    }

    static func items(in zone: LeaseZone) -> [LeaseCheckDef] {
        items.filter { $0.zone == zone }
    }
}

// MARK: - State and estimates

struct LeaseItemState: Codable, Hashable {
    var condition: LeaseCondition = .unchecked
    var note: String = ""
    var photoFilenames: [String] = []
    var myEstimate: Double?
}

struct LeaseReturnRecord: Codable, Hashable {
    var states: [String: LeaseItemState] = [:]
    var allowedMiles: Double?
    var currentMiles: Double?
    var overageRate: Double?
}

struct LeaseCounts: Equatable {
    var checked = 0
    var fine = 0
    var minor = 0
    var major = 0
}

enum LeaseEstimator {

    static func range(for def: LeaseCheckDef, state: LeaseItemState) -> ClosedRange<Double> {
        switch state.condition {
        case .unchecked, .ok:
            return 0...0
        case .minor:
            if let mine = state.myEstimate { return max(0, mine)...max(0, mine) }
            return def.minor
        case .major:
            if let mine = state.myEstimate { return max(0, mine)...max(0, mine) }
            return def.major
        }
    }

    static func damageRange(_ record: LeaseReturnRecord) -> ClosedRange<Double> {
        var low = 0.0
        var high = 0.0
        for def in LeaseCatalog.items {
            let r = range(for: def, state: record.states[def.id] ?? LeaseItemState())
            low += r.lowerBound
            high += r.upperBound
        }
        return low...high
    }

    static func milesOver(_ record: LeaseReturnRecord) -> Double {
        guard let allowed = record.allowedMiles, let current = record.currentMiles else { return 0 }
        return max(0, current - allowed)
    }

    static func mileageCharge(_ record: LeaseReturnRecord) -> Double {
        milesOver(record) * max(0, record.overageRate ?? 0)
    }

    static func totalRange(_ record: LeaseReturnRecord) -> ClosedRange<Double> {
        let damage = damageRange(record)
        let mileage = mileageCharge(record)
        return (damage.lowerBound + mileage)...(damage.upperBound + mileage)
    }

    static func counts(_ record: LeaseReturnRecord) -> LeaseCounts {
        var counts = LeaseCounts()
        for def in LeaseCatalog.items {
            switch (record.states[def.id] ?? LeaseItemState()).condition {
            case .unchecked: break
            case .ok:        counts.checked += 1; counts.fine += 1
            case .minor:     counts.checked += 1; counts.minor += 1
            case .major:     counts.checked += 1; counts.major += 1
            }
        }
        return counts
    }

    static func money(_ value: Double) -> String {
        let code = Locale.current.currency?.identifier ?? "USD"
        return value.formatted(.currency(code: code).precision(.fractionLength(0)))
    }

    static func rangeText(_ range: ClosedRange<Double>) -> String {
        if range.lowerBound == range.upperBound { return money(range.lowerBound) }
        return "\(money(range.lowerBound)) – \(money(range.upperBound))"
    }

    /// Plain-text summary for the share sheet.
    static func reportText(_ record: LeaseReturnRecord) -> String {
        var lines: [String] = ["Lease return walk-around", ""]
        for zone in LeaseZone.allCases {
            lines.append(zone.title)
            for def in LeaseCatalog.items(in: zone) {
                let state = record.states[def.id] ?? LeaseItemState()
                var line = "- \(def.title): \(state.condition.title)"
                if state.condition == .minor || state.condition == .major {
                    line += " (est. \(rangeText(range(for: def, state: state))))"
                }
                if !state.note.isEmpty { line += " — \(state.note)" }
                lines.append(line)
            }
            lines.append("")
        }
        let over = milesOver(record)
        if over > 0 {
            lines.append("Miles over allowance: \(Int(over)) (est. \(money(mileageCharge(record))))")
        }
        lines.append("Possible charges at turn-in (estimate): \(rangeText(totalRange(record)))")
        lines.append("Rough placeholders, not Tesla's or your lessor's prices. Check your lease paperwork.")
        return lines.joined(separator: "\n")
    }
}

// MARK: - Store

@MainActor
final class LeaseReturnStore: ObservableObject {

    @Published private(set) var record = LeaseReturnRecord() {
        didSet { persist() }
    }

    private let filename = "lease_return_inspection.json"
    private var isHydrating = true
    private var hasPendingSave = false

    init() {
        hydrate()
        isHydrating = false
    }

    func state(for id: String) -> LeaseItemState {
        record.states[id] ?? LeaseItemState()
    }

    private func mutate(_ id: String, _ body: (inout LeaseItemState) -> Void) {
        var state = state(for: id)
        body(&state)
        record.states[id] = state
    }

    func setCondition(_ condition: LeaseCondition, id: String) {
        mutate(id) { $0.condition = condition }
    }

    func setNote(_ note: String, id: String) {
        mutate(id) { $0.note = note }
    }

    func setEstimate(_ value: Double?, id: String) {
        mutate(id) { $0.myEstimate = value }
    }

    func setAllowedMiles(_ value: Double?) { record.allowedMiles = value }
    func setCurrentMiles(_ value: Double?) { record.currentMiles = value }
    func setOverageRate(_ value: Double?) { record.overageRate = value }

    func addPhoto(_ data: Data, id: String) {
        guard let filename = savePhoto(data) else { return }
        mutate(id) { $0.photoFilenames.append(filename) }
    }

    func removePhoto(_ filename: String, id: String) {
        try? FileManager.default.removeItem(at: photoURL(filename))
        mutate(id) { $0.photoFilenames.removeAll { $0 == filename } }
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
                    tipsCard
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
            Button("Clear all grades, notes and photos", role: .destructive) {
                expandedID = nil
                store.reset()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: Colors

    private func color(for condition: LeaseCondition) -> Color {
        switch condition {
        case .unchecked: return Color.secondary
        case .ok:        return brandTheme.tokens.success
        case .minor:     return brandTheme.tokens.warning
        case .major:     return brandTheme.tokens.danger
        }
    }

    // MARK: Summary

    private var summaryCard: some View {
        let record = store.record
        let counts = LeaseEstimator.counts(record)
        let total = LeaseEstimator.totalRange(record)
        let progress = Double(counts.checked) / Double(max(1, LeaseCatalog.items.count))

        return VStack(alignment: .leading, spacing: 8) {
            Text("POSSIBLE CHARGES AT TURN-IN")
                .font(.caption.weight(.semibold))
                .tracking(1.2)
                .foregroundStyle(.secondary)

            Text(LeaseEstimator.rangeText(total))
                .font(.system(size: 34, weight: .semibold))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)

            Text(summaryLine(counts))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 14) {
                countChip(counts.fine, "Fine", .ok)
                countChip(counts.minor, "Minor", .minor)
                countChip(counts.major, "Major", .major)
            }
            .padding(.top, 2)

            ProgressView(value: progress)
                .tint(theme.accent)
                .padding(.top, 4)
            Text("\(counts.checked) of \(LeaseCatalog.items.count) areas checked")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private func summaryLine(_ counts: LeaseCounts) -> String {
        if counts.checked == 0 {
            return "Walk around the car and grade each area to see a rough estimate."
        }
        if counts.minor + counts.major == 0 {
            return "Nothing flagged so far. Keep going until every area is checked."
        }
        return "Rough estimate from what you flagged. Edit any amount with My estimate."
    }

    private func countChip(_ value: Int, _ label: String, _ condition: LeaseCondition) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color(for: condition))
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
                tint: { id in color(for: store.state(for: id).condition) },
                outline: theme.separator,
                onSelect: { id in
                    expandedID = id
                    withAnimation { proxy.scrollTo(id, anchor: .center) }
                }
            )
            .frame(maxWidth: .infinity)

            Text("Front of the car is at the top. Green is fine, amber minor, red major, grey not checked yet.")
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
            ForEach(LeaseCatalog.items(in: zone)) { def in
                LeaseItemRow(
                    def: def,
                    state: store.state(for: def.id),
                    store: store,
                    theme: theme,
                    conditionColor: { color(for: $0) },
                    isExpanded: expandedID == def.id,
                    onToggle: { expandedID = (expandedID == def.id) ? nil : def.id }
                )
                .id(def.id)
            }
        }
    }

    // MARK: Mileage

    private var mileageCard: some View {
        let record = store.record
        let over = LeaseEstimator.milesOver(record)

        return VStack(alignment: .leading, spacing: 10) {
            TeslaSectionLabel("Mileage")

            numberField("Miles allowed on the lease", value: record.allowedMiles) { store.setAllowedMiles($0) }
            numberField("Miles on the car now", value: record.currentMiles) { store.setCurrentMiles($0) }
            numberField("Charge per extra mile (from your lease)", value: record.overageRate) { store.setOverageRate($0) }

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

    // MARK: Tips and notes

    private var tipsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            TeslaSectionLabel("Before you hand it in")
            tip("Tesla's lease-end process includes a self-inspection before the lease ends, so there is time to fix problems.")
            tip("Repairing damage first, and keeping the receipts, can avoid or reduce charges. Ask your lessor what proof they accept.")
            tip("Check tire tread with a penny, make sure each axle's tires match, and remove aftermarket changes such as tint, wraps or non-factory wheels.")
            tip("Return every key card and the mobile connector that came with the car.")
            tip("Photograph each area with good light before the final inspection.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private func tip(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("•").foregroundStyle(.secondary)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var disclaimerCard: some View {
        Text("The dollar ranges are rough placeholders, not Tesla's or your lessor's price list. Charges vary by lessor, country and contract. Use your lease's wear-and-tear guide, and enter your own amount for any flagged area. Photos, notes and numbers stay on this device.")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }
}

// MARK: - Item row

@MainActor
private struct LeaseItemRow: View {

    let def: LeaseCheckDef
    let state: LeaseItemState
    @ObservedObject var store: LeaseReturnStore
    let theme: any AppThemeSpec
    let conditionColor: (LeaseCondition) -> Color
    let isExpanded: Bool
    let onToggle: () -> Void

    @State private var noteDraft: String = ""
    @State private var pickerItem: PhotosPickerItem?
    @State private var showingCamera = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            conditionButtons
            if isExpanded { details }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
        .onAppear { noteDraft = state.note }
        .onChange(of: pickerItem) { _, newValue in
            guard let newValue else { return }
            Task {
                if let data = try? await newValue.loadTransferable(type: Data.self) {
                    store.addPhoto(data, id: def.id)
                }
                pickerItem = nil
            }
        }
        #if canImport(UIKit)
        .fullScreenCover(isPresented: $showingCamera) {
            DeliveryPhotoCamera { data in
                store.addPhoto(data, id: def.id)
            }
            .ignoresSafeArea()
        }
        #endif
    }

    private var header: some View {
        Button(action: onToggle) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(def.title)
                        .font(.system(.body, weight: .semibold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                    Text(def.detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if !state.photoFilenames.isEmpty && !isExpanded {
                        Label("\(state.photoFilenames.count) photo(s)", systemImage: "photo")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    costLabel
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var costLabel: some View {
        if state.condition == .minor || state.condition == .major {
            let text = LeaseEstimator.rangeText(LeaseEstimator.range(for: def, state: state))
            Text(state.myEstimate == nil ? "est. \(text)" : text)
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(conditionColor(state.condition))
        }
    }

    private var conditionButtons: some View {
        HStack(spacing: 8) {
            conditionButton(.ok)
            conditionButton(.minor)
            conditionButton(.major)
        }
    }

    private func conditionButton(_ condition: LeaseCondition) -> some View {
        let selected = state.condition == condition
        let tint = conditionColor(condition)
        return Button {
            store.setCondition(selected ? .unchecked : condition, id: def.id)
        } label: {
            Text(condition.title)
                .font(.footnote.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.bordered)
        .tint(selected ? tint : Color.secondary)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()

            TextField("Note: what you saw and where", text: $noteDraft, axis: .vertical)
                .font(.footnote)
                .lineLimit(2...6)
                .onChange(of: noteDraft) { _, newValue in
                    store.setNote(newValue, id: def.id)
                }

            estimateField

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

    private var estimateField: some View {
        let binding = Binding<Double?>(
            get: { state.myEstimate },
            set: { store.setEstimate($0, id: def.id) }
        )
        return VStack(alignment: .leading, spacing: 4) {
            Text("My estimate (from your lease paperwork)")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                TextField("Use the rough range", value: binding, format: .number)
                    .keyboardType(.decimalPad)
                    .textFieldStyle(.roundedBorder)
                if state.myEstimate != nil {
                    Button("Clear") { store.setEstimate(nil, id: def.id) }
                        .font(.footnote)
                }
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
                            store.removePhoto(filename, id: def.id)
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

/// Top-down schematic. Each shape is a tappable area tinted by its grade; front is at the top.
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
            zone("leftSide", width: 16, height: 120, corner: 8, x: -40, y: 0)
            zone("rightSide", width: 16, height: 120, corner: 8, x: 40, y: 0)
            zone("wheelFL", width: 14, height: 38, corner: 7, x: -64, y: -64)
            zone("wheelFR", width: 14, height: 38, corner: 7, x: 64, y: -64)
            zone("wheelRL", width: 14, height: 38, corner: 7, x: -64, y: 64)
            zone("wheelRR", width: 14, height: 38, corner: 7, x: 64, y: 64)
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
        .accessibilityLabel(LeaseCatalog.item(id)?.title ?? id)
    }
}
