//
//  TeslaMateTripTags.swift
//  KWh Gas Companion
//
//  Device-only Work / Personal labels for TeslaMate drives (for mileage
//  deductions), plus the efficiency-versus-temperature analysis. Tags never
//  leave the device and nothing is written back to TeslaMate.
//

import SwiftUI
import Charts

// MARK: - Tags

enum TMTripTag: String, Codable, CaseIterable, Identifiable {
    case work, personal

    var id: String { rawValue }
    var label: String { self == .work ? "Work" : "Personal" }
    var systemImage: String { self == .work ? "briefcase.fill" : "person.fill" }
}

/// Drive id → tag, persisted in UserDefaults. TeslaMate drive ids are stable
/// serial ids, so tags survive re-downloads of the history.
@MainActor
final class TMTripTagStore: ObservableObject {
    static let shared = TMTripTagStore()

    @Published private(set) var tags: [Int: TMTripTag]

    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults = .standard, key: String = "teslamate.tripTags") {
        self.defaults = defaults
        self.key = key
        if let data = defaults.data(forKey: key),
           let raw = try? JSONDecoder().decode([String: TMTripTag].self, from: data) {
            tags = Dictionary(uniqueKeysWithValues: raw.compactMap { k, v in Int(k).map { ($0, v) } })
        } else {
            tags = [:]
        }
    }

    func tag(for driveID: Int) -> TMTripTag? { tags[driveID] }

    /// Assigns a tag, or clears it when `tag` is nil.
    func setTag(_ tag: TMTripTag?, for driveID: Int) {
        if let tag { tags[driveID] = tag } else { tags.removeValue(forKey: driveID) }
        persist()
    }

    func clear() {
        tags = [:]
        defaults.removeObject(forKey: key)
    }

    private func persist() {
        let raw = Dictionary(uniqueKeysWithValues: tags.map { (String($0.key), $0.value) })
        if let data = try? JSONEncoder().encode(raw) { defaults.set(data, forKey: key) }
    }
}

// MARK: - Analysis

/// Distance and energy totals for one tag (or for untagged drives).
struct TMTagTotals: Equatable {
    var drives = 0
    var distanceKm = 0.0
    var energyKWh = 0.0
}

struct TMTempBin: Identifiable, Equatable {
    /// Lower bound of the bin in °C.
    let lowerC: Int
    /// Distance-weighted average consumption.
    let whPerKm: Double
    let drives: Int
    var id: Int { lowerC }
}

enum TMDriveAnalysis {
    /// Totals per tag; the nil key holds untagged drives.
    static func totals(drives: [TMDrive], tags: [Int: TMTripTag], fallbackWhPerKm: Double) -> [TMTripTag?: TMTagTotals] {
        var result: [TMTripTag?: TMTagTotals] = [:]
        for d in drives {
            var t = result[tags[d.id]] ?? TMTagTotals()
            t.drives += 1
            t.distanceKm += d.distanceKm ?? 0
            t.energyKWh += d.energy(fallbackWhPerKm: fallbackWhPerKm) ?? 0
            result[tags[d.id]] = t
        }
        return result
    }

    /// Buckets drives by outside temperature. Drives under 1 km or without a
    /// temperature or consumption reading are skipped, since short hops skew
    /// the average.
    static func tempBins(_ drives: [TMDrive], widthC: Int = 5) -> [TMTempBin] {
        guard widthC > 0 else { return [] }
        var buckets: [Int: (weighted: Double, distance: Double, count: Int)] = [:]
        for d in drives {
            guard let temp = d.outsideTempC, let c = d.consumptionWhKm, c > 0,
                  let dist = d.distanceKm, dist >= 1 else { continue }
            let lower = Int((temp / Double(widthC)).rounded(.down)) * widthC
            var b = buckets[lower] ?? (0, 0, 0)
            b.weighted += c * dist
            b.distance += dist
            b.count += 1
            buckets[lower] = b
        }
        return buckets
            .map { TMTempBin(lowerC: $0.key, whPerKm: $0.value.weighted / $0.value.distance, drives: $0.value.count) }
            .sorted { $0.lowerC < $1.lowerC }
    }
}

// MARK: - Tag UI

/// Capsule badge shown on drive rows.
struct TMTagBadge: View {
    @Environment(\.brandTheme) private var theme
    let tag: TMTripTag

    var body: some View {
        Label(LocalizedStringKey(tag.label), systemImage: tag.systemImage)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(theme.tokens.accent)
            .labelStyle(.titleAndIcon)
    }
}

/// Mileage log card: distance driven per tag over the loaded history.
@MainActor
struct TMTagSummaryCard: View {
    @Environment(\.brandTheme) private var theme
    @ObservedObject private var tagStore = TMTripTagStore.shared
    let drives: [TMDrive]
    let miles: Bool
    let fallbackWhPerKm: Double

    var body: some View {
        let t = theme.tokens
        let totals = TMDriveAnalysis.totals(drives: drives, tags: tagStore.tags, fallbackWhPerKm: fallbackWhPerKm)
        return VStack(alignment: .leading, spacing: 10) {
            TMSectionHeader(title: "Work vs personal", systemImage: "briefcase")
            HStack(spacing: 12) {
                ForEach(TMTripTag.allCases) { tag in
                    let v = totals[tag] ?? TMTagTotals()
                    TMMetricTile(title: tag.label, value: TMFormat.distance(v.distanceKm, miles: miles, digits: 0),
                                 systemImage: tag.systemImage,
                                 caption: "\(v.drives) drives · \(TMFormat.energy(v.energyKWh, digits: 0))")
                }
            }
            if let untagged = totals[Optional<TMTripTag>.none], untagged.drives > 0 {
                Text("\(untagged.drives) drives are untagged. Open a drive to label it. Labels stay on this device.")
                    .font(.caption2)
                    .foregroundStyle(t.textSecondary)
            }
        }
    }
}

// MARK: - Efficiency vs temperature

@MainActor
struct TeslaMateEfficiencyView: View {
    @Environment(\.brandTheme) private var theme
    @ObservedObject private var store = TeslaMateStore.shared

    private var miles: Bool { store.prefersMiles }
    private var fahrenheit: Bool { store.prefersFahrenheit }

    private func displayTemp(_ c: Double) -> Double { fahrenheit ? c * 9 / 5 + 32 : c }
    private func displayEff(_ whKm: Double) -> Double { miles ? whKm * TMFormat.kmPerMile : whKm }

    var body: some View {
        let t = theme.tokens
        let bins = TMDriveAnalysis.tempBins(store.drives)
        let best = bins.min { $0.whPerKm < $1.whPerKm }
        let worst = bins.max { $0.whPerKm < $1.whPerKm }
        return TMScreen {
            if bins.count < 2 {
                TMMessageCard(title: "Not enough data yet",
                              message: "Efficiency by temperature needs drives over 1 km with an outside temperature reading, across at least two temperature ranges. Load more history in Connection settings.",
                              systemImage: "thermometer.snowflake")
            } else {
                if let best, let worst {
                    TMTileGrid(columns: 2) {
                        TMMetricTile(title: "Most efficient", value: TMFormat.consumption(best.whPerKm, miles: miles),
                                     systemImage: "leaf", caption: label(for: best))
                        TMMetricTile(title: "Least efficient", value: TMFormat.consumption(worst.whPerKm, miles: miles),
                                     systemImage: "snowflake", caption: label(for: worst))
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    TMSectionHeader(title: "Consumption by outside temperature", systemImage: "thermometer.medium")
                    Chart(bins) { bin in
                        BarMark(x: .value("Temperature", displayTemp(Double(bin.lowerC) + 2.5)),
                                y: .value("Consumption", displayEff(bin.whPerKm)),
                                width: .fixed(18))
                            .foregroundStyle(t.accent.gradient)
                            .cornerRadius(4)
                    }
                    .chartXAxisLabel(fahrenheit ? "°F" : "°C")
                    .chartYAxisLabel(miles ? "Wh/mi" : "Wh/km")
                    .frame(height: 220)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(t.cardBG))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(t.border, lineWidth: 1))

                Text("Averages are weighted by distance, so long drives count for more than short hops.")
                    .font(.caption2)
                    .foregroundStyle(t.textSecondary)
            }
        }
        .navigationTitle("Efficiency vs temperature")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func label(for bin: TMTempBin) -> String {
        let lo = TMFormat.temperature(Double(bin.lowerC), fahrenheit: fahrenheit)
        let hi = TMFormat.temperature(Double(bin.lowerC + 5), fahrenheit: fahrenheit)
        return "\(lo) to \(hi) · \(bin.drives) drives"
    }
}
