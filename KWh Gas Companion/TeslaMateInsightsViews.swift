//
//  TeslaMateInsightsViews.swift
//  KWh Gas Companion
//
//  Battery health, timeline with vampire drain, period summaries, costs by
//  location, and software update history for TeslaMate data.
//

import SwiftUI
import Charts

// MARK: - Battery

@MainActor
struct TeslaMateBatteryView: View {
    @Environment(\.brandTheme) private var theme
    @ObservedObject private var store = TeslaMateStore.shared
    private let prefs = TMPrefs()

    private var miles: Bool { store.prefersMiles }

    private struct SocPoint: Identifiable {
        let id: String
        let date: Date
        let soc: Double
    }

    private struct CapacityPoint: Identifiable {
        let id: Int
        let date: Date
        let kWh: Double
    }

    private var socPoints: [SocPoint] {
        var out: [SocPoint] = []
        for d in store.drives {
            if let s = d.start, let v = d.startSoc { out.append(SocPoint(id: "ds\(d.id)", date: s, soc: v)) }
            if let e = d.end, let v = d.endSoc { out.append(SocPoint(id: "de\(d.id)", date: e, soc: v)) }
        }
        for c in store.charges {
            if let s = c.start, let v = c.startSoc { out.append(SocPoint(id: "cs\(c.id)", date: s, soc: v)) }
            if let e = c.end, let v = c.endSoc { out.append(SocPoint(id: "ce\(c.id)", date: e, soc: v)) }
        }
        let since = Date().addingTimeInterval(-30 * 86_400)
        return out.filter { $0.date >= since }.sorted { $0.date < $1.date }
    }

    private var capacityPoints: [CapacityPoint] {
        store.charges.compactMap { c in
            guard let d = c.start, let a = c.energyAdded, let s = c.startSoc, let e = c.endSoc, e - s >= 20, a > 5 else { return nil }
            let kWh = a / ((e - s) / 100)
            guard kWh > 20, kWh < 150 else { return nil }
            return CapacityPoint(id: c.id, date: d, kWh: kWh)
        }
        .sorted { $0.date < $1.date }
    }

    var body: some View {
        TMScreen {
            healthCard
            socChart
            capacityChart
            chargingHabits
        }
        .navigationTitle("Battery")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await store.refresh() }
    }

    @ViewBuilder
    private var healthCard: some View {
        let t = theme.tokens
        if let h = store.batteryHealth, let pct = h.healthPercent {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 16) {
                    ZStack {
                        Circle().stroke(t.textTertiary.opacity(0.25), lineWidth: 12)
                        Circle()
                            .trim(from: 0, to: min(1, pct / 100))
                            .stroke(pct >= 90 ? t.success : (pct >= 80 ? t.warning : t.danger), style: StrokeStyle(lineWidth: 12, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: 0) {
                            Text(String(format: "%.1f%%", pct)).font(.title3.weight(.bold)).monospacedDigit()
                            Text("health").font(.caption2).foregroundStyle(t.textSecondary)
                        }
                    }
                    .frame(width: 104, height: 104)
                    .accessibilityElement(children: .combine)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(h.degradationPercent.map { String(format: "%.1f%% degradation", $0) } ?? "Battery health")
                            .font(.headline)
                            .foregroundStyle(t.textPrimary)
                        Text(assessment(pct))
                            .font(.footnote)
                            .foregroundStyle(t.textSecondary)
                        if h.isEstimated {
                            BrandBadge("Estimated from charges", style: .muted)
                        }
                    }
                }
                TMTileGrid(columns: 2) {
                    TMMetricTile(title: "Usable capacity", value: TMFormat.energy(h.currentCapacityKWh), systemImage: "battery.100percent",
                                 caption: h.maxCapacityKWh.map { "New: \(TMFormat.energy($0))" })
                    TMMetricTile(title: "Full range", value: TMFormat.distance(h.currentRangeKm, miles: miles, digits: 0), systemImage: "arrow.left.and.right",
                                 caption: h.maxRangeKm.map { "New: \(TMFormat.distance($0, miles: miles, digits: 0))" })
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(t.cardBG))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(t.border, lineWidth: 1))
        } else {
            TMMessageCard(title: "Battery health not available yet", message: store.unsupported.contains("battery-health") ? "This TeslaMateApi build has no battery-health endpoint. Update it, or log a few charges of 20% or more so health can be estimated." : "Log a few charges of 20% or more so the app can estimate usable capacity.", systemImage: "battery.100percent")
        }
    }

    private func assessment(_ pct: Double) -> String {
        switch pct {
        case 95...: return "Excellent. Right in line with a young pack."
        case 90..<95: return "Normal. Most packs lose 5–10% in the first years, then level off."
        case 80..<90: return "Moderate wear, typical for high mileage or frequent DC charging."
        default: return "Noticeable wear. If the car is under battery warranty (usually 70% threshold), keep an eye on the trend."
        }
    }

    @ViewBuilder
    private var socChart: some View {
        let points = socPoints
        if points.count >= 4 {
            let t = theme.tokens
            VStack(alignment: .leading, spacing: 8) {
                TMSectionHeader(title: "State of charge · 30 days", systemImage: "chart.xyaxis.line")
                Chart(points) { p in
                    LineMark(x: .value("Date", p.date), y: .value("SoC", p.soc))
                        .interpolationMethod(.linear)
                        .foregroundStyle(t.success)
                    AreaMark(x: .value("Date", p.date), y: .value("SoC", p.soc))
                        .foregroundStyle(t.success.opacity(0.12).gradient)
                }
                .chartYScale(domain: 0...100)
                .chartYAxis {
                    AxisMarks(values: [0.0, 20.0, 50.0, 80.0, 100.0]) { v in
                        AxisGridLine()
                        AxisValueLabel { Text("\(Int(v.as(Double.self) ?? 0))%") }
                    }
                }
                .frame(height: 180)
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(t.cardBG))
            }
        }
    }

    @ViewBuilder
    private var capacityChart: some View {
        let points = capacityPoints
        if points.count >= 3 {
            let t = theme.tokens
            VStack(alignment: .leading, spacing: 8) {
                TMSectionHeader(title: "Estimated capacity per charge", systemImage: "battery.100percent.bolt")
                Chart {
                    ForEach(points) { p in
                        PointMark(x: .value("Date", p.date), y: .value("kWh", p.kWh))
                            .symbolSize(18)
                            .foregroundStyle(t.accent.opacity(0.6))
                    }
                    if let first = points.first, let last = points.last, let trend = trendLine(points) {
                        LineMark(x: .value("Date", first.date), y: .value("kWh", trend.0), series: .value("s", "trend"))
                            .foregroundStyle(t.textSecondary)
                            .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
                        LineMark(x: .value("Date", last.date), y: .value("kWh", trend.1), series: .value("s", "trend"))
                            .foregroundStyle(t.textSecondary)
                            .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 180)
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(t.cardBG))
                Text("Each dot is energy added ÷ battery % gained, for charges of 20% or more. The dashed line is the trend.")
                    .font(.caption2)
                    .foregroundStyle(t.textSecondary)
                    .padding(.horizontal, 4)
            }
        }
    }

    /// Least-squares fit; returns the fitted values at the first and last point.
    private func trendLine(_ points: [CapacityPoint]) -> (Double, Double)? {
        guard let t0 = points.first?.date, points.count >= 3 else { return nil }
        let xs = points.map { $0.date.timeIntervalSince(t0) / 86_400 }
        let ys = points.map(\.kWh)
        let n = Double(points.count)
        let mx = xs.reduce(0, +) / n, my = ys.reduce(0, +) / n
        let sxx = zip(xs, xs).map { ($0 - mx) * ($1 - mx) }.reduce(0, +)
        guard sxx > 0 else { return nil }
        let sxy = zip(xs, ys).map { ($0 - mx) * ($1 - my) }.reduce(0, +)
        let slope = sxy / sxx
        let intercept = my - slope * mx
        return (intercept, intercept + slope * (xs.last ?? 0))
    }

    @ViewBuilder
    private var chargingHabits: some View {
        let ends = store.charges.compactMap(\.endSoc)
        if !ends.isEmpty {
            let t = theme.tokens
            let avgEnd = ends.reduce(0, +) / Double(ends.count)
            let starts = store.charges.compactMap(\.startSoc)
            let avgStart = starts.isEmpty ? nil : starts.reduce(0, +) / Double(starts.count)
            let above90 = Double(ends.filter { $0 > 90 }.count) / Double(ends.count)
            let summary = TMPeriodSummary(drives: [], charges: store.charges, parked: [], settings: prefs.costSettings)
            VStack(alignment: .leading, spacing: 8) {
                TMSectionHeader(title: "Charging habits", systemImage: "hand.thumbsup")
                TMTileGrid(columns: 2) {
                    TMMetricTile(title: "Typical range", value: "\(TMFormat.percent(avgStart)) → \(TMFormat.percent(avgEnd))", systemImage: "arrow.up.right")
                    TMMetricTile(title: "Charges above 90%", value: String(format: "%.0f%%", above90 * 100), systemImage: "exclamationmark.circle",
                                 tint: above90 > 0.25 ? t.warning : nil)
                    TMMetricTile(title: "DC fast charging", value: summary.dcShare.map { String(format: "%.0f%%", $0 * 100) } ?? "—", systemImage: "bolt.circle", caption: "of energy added")
                    TMMetricTile(title: "Sessions", value: "\(store.charges.count)", systemImage: "number")
                }
                Text(habitTip(avgEnd: avgEnd, above90: above90, dcShare: summary.dcShare ?? 0))
                    .font(.footnote)
                    .foregroundStyle(t.textSecondary)
                    .padding(.horizontal, 4)
            }
        }
    }

    private func habitTip(avgEnd: Double, above90: Double, dcShare: Double) -> String {
        if above90 > 0.25 { return "You often charge above 90%. For daily driving, a limit of 80% is gentler on NCA/NMC packs. LFP packs are the exception: Tesla recommends 100% at least weekly." }
        if dcShare > 0.5 { return "Most of your energy comes from DC fast charging. That's fine for road trips, but slower AC charging at home is cheaper and gentler on the pack." }
        return "Your charging habits look battery-friendly."
    }
}

// MARK: - Timeline & vampire drain

@MainActor
struct TeslaMateTimelineView: View {
    @Environment(\.brandTheme) private var theme
    @ObservedObject private var store = TeslaMateStore.shared
    @State private var filter: Filter = .all

    enum Filter: String, CaseIterable, Identifiable {
        case all = "All", drives = "Drives", charges = "Charges", parked = "Parked"
        var id: String { rawValue }
    }

    private var miles: Bool { store.prefersMiles }

    private var events: [TMTimelineEvent] {
        TMTimelineBuilder.build(drives: store.drives, charges: store.charges)
    }

    var body: some View {
        let all = events
        let parked = all.filter { $0.kind == .parked }
        let shown = all.filter {
            switch filter {
            case .all: return true
            case .drives: return $0.kind == .drive
            case .charges: return $0.kind == .charge
            case .parked: return $0.kind == .parked
            }
        }
        return List {
            Section {
                vampireSummary(parked)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                Picker("Show", selection: $filter) {
                    ForEach(Filter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 0, trailing: 0))
            }
            ForEach(TMDayGroup.make(Array(shown.prefix(600))) { $0.start }) { group in
                Section(group.day.tmDayTitle) {
                    ForEach(group.items) { event in
                        eventRow(event)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(theme.tokens.screenBG.ignoresSafeArea())
        .navigationTitle("Timeline")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await store.refresh() }
    }

    private func vampireSummary(_ parked: [TMTimelineEvent]) -> some View {
        let t = theme.tokens
        let rates = parked.compactMap(\.drainPercentPerDay).filter { $0 >= 0 }
        let hours = parked.map(\.duration).reduce(0, +) / 3600
        let drained = parked.compactMap(\.drainPercent).filter { $0 > 0 }.reduce(0, +)
        let perDay = hours >= 6 ? drained / (hours / 24) : nil
        let worst = parked.filter { $0.duration >= 4 * 3600 }.max { ($0.drainPercentPerDay ?? 0) < ($1.drainPercentPerDay ?? 0) }
        let capacity = store.batteryHealth?.currentCapacityKWh ?? 75
        return VStack(alignment: .leading, spacing: 8) {
            TMSectionHeader(title: "Vampire drain", systemImage: "moon.zzz")
            TMTileGrid(columns: 3) {
                TMMetricTile(title: "Per day", value: perDay.map { String(format: "%.1f%%", $0) } ?? "—", systemImage: "drop",
                             caption: perDay.map { String(format: "≈ %.1f kWh", $0 / 100 * capacity) },
                             tint: (perDay ?? 0) > 2 ? t.warning : nil)
                TMMetricTile(title: "Parked", value: TMFormat.duration(minutes: hours * 60), systemImage: "parkingsign.circle")
                TMMetricTile(title: "Lost", value: String(format: "%.0f%%", drained), systemImage: "battery.25percent",
                             caption: rates.isEmpty ? nil : "\(rates.count) stops")
            }
            if let worst, let rate = worst.drainPercentPerDay, rate > 1 {
                Text("Worst: \(String(format: "%.1f%%/day", rate)) at \(worst.title) on \(worst.start.formatted(date: .abbreviated, time: .omitted)). Sentry Mode, cabin overheat protection, and third-party apps that wake the car are the usual causes.")
                    .font(.caption)
                    .foregroundStyle(t.textSecondary)
                    .padding(.horizontal, 4)
            }
        }
    }

    @ViewBuilder
    private func eventRow(_ e: TMTimelineEvent) -> some View {
        switch e.kind {
        case .drive:
            if let drive = store.drives.first(where: { $0.id == e.driveID }) {
                NavigationLink { TeslaMateDriveDetailView(drive: drive) } label: {
                    row(icon: "car.fill", tint: .blue, title: e.title,
                        detail: "\(e.start.tmTime) · \(TMFormat.duration(e.duration)) · \(TMFormat.distance(drive.distanceKm, miles: miles))",
                        trailing: socText(e))
                }
            }
        case .charge:
            if let charge = store.charges.first(where: { $0.id == e.chargeID }) {
                NavigationLink { TeslaMateChargeDetailView(charge: charge) } label: {
                    row(icon: "bolt.fill", tint: theme.tokens.success, title: e.title,
                        detail: "\(e.start.tmTime) · \(TMFormat.duration(e.duration)) · \(TMFormat.energy(charge.energyAdded))",
                        trailing: socText(e))
                }
            }
        case .parked:
            let rate = e.drainPercentPerDay
            row(icon: "parkingsign", tint: .purple, title: e.title,
                detail: "\(e.start.tmTime) · \(TMFormat.duration(e.duration))" + (rate.map { String(format: " · %.1f%%/day", $0) } ?? ""),
                trailing: e.drainPercent.map { $0 > 0 ? String(format: "−%.0f%%", $0) : "0%" } ?? "",
                trailingTint: (rate ?? 0) > 2 ? theme.tokens.warning : nil)
        }
    }

    private func socText(_ e: TMTimelineEvent) -> String {
        guard let s = e.startSoc, let end = e.endSoc else { return "" }
        return "\(Int(s))→\(Int(end))%"
    }

    private func row(icon: String, tint: Color, title: String, detail: String, trailing: String, trailingTint: Color? = nil) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(Circle().fill(tint.opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.medium)).lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(theme.tokens.textSecondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            Text(trailing)
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(trailingTint ?? theme.tokens.textSecondary)
        }
    }
}

// MARK: - Period summary

@MainActor
struct TeslaMatePeriodSummaryView: View {
    @Environment(\.brandTheme) private var theme
    @ScaledMetric(relativeTo: .largeTitle) private var heroSize: CGFloat = 40
    @ObservedObject private var store = TeslaMateStore.shared
    private let prefs = TMPrefs()
    @State private var period: TMPeriod = .month
    @State private var chart: ChartKind = .distance

    enum ChartKind: String, CaseIterable, Identifiable {
        case distance = "Distance", energy = "Energy"
        var id: String { rawValue }
    }

    private var miles: Bool { store.prefersMiles }

    private func summary(offset: Int) -> TMPeriodSummary {
        let end = Date().addingTimeInterval(-Double(period.days * offset) * 86_400)
        let start = end.addingTimeInterval(-Double(period.days) * 86_400)
        let inRange: (Date?) -> Bool = { d in
            guard let d else { return false }
            return d >= start && d < end
        }
        let parked = TMTimelineBuilder.build(drives: store.drives, charges: store.charges)
            .filter { $0.kind == .parked && inRange($0.start) }
        return TMPeriodSummary(
            drives: store.drives.filter { inRange($0.start) },
            charges: store.charges.filter { inRange($0.start) },
            parked: parked,
            settings: prefs.costSettings
        )
    }

    var body: some View {
        let s = summary(offset: 0)
        let prev = summary(offset: 1)
        let hasPrev = period.days * 2 <= store.historyDays && (prev.driveCount > 0 || prev.chargeCount > 0)
        let t = theme.tokens
        return TMScreen {
            Picker("Period", selection: $period) {
                ForEach(TMPeriod.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            if period.days > store.historyDays {
                TMMessageCard(title: "Only \(store.historyDays) days loaded", message: "Load more history in Connection settings to see the full \(period.title.lowercased()).", systemImage: "clock.badge.exclamationmark", tint: t.warning)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(period.title).font(.caption.weight(.semibold)).foregroundStyle(t.textSecondary).textCase(.uppercase)
                HStack(alignment: .firstTextBaseline) {
                    Text(TMFormat.currency(s.gasSavings))
                        .font(.system(size: heroSize, weight: .bold, design: .rounded))
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .foregroundStyle(s.gasSavings >= 0 ? t.success : t.danger)
                    Text(s.gasSavings >= 0 ? "saved vs gas" : "more than gas").font(.subheadline).foregroundStyle(t.textSecondary)
                }
                Text("\(TMFormat.currency(s.driveElectricityCost)) of electricity instead of \(TMFormat.currency(s.gasEquivalentCost)) of gas at \(String(format: "%.0f", prefs.iceMPG)) MPG.")
                    .font(.footnote)
                    .foregroundStyle(t.textSecondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(t.cardBG))

            TMSectionHeader(title: "Driving", systemImage: "car")
            TMTileGrid(columns: 2) {
                TMMetricTile(title: "Distance", value: TMFormat.distance(s.distanceKm, miles: miles, digits: 0), systemImage: "road.lanes",
                             caption: hasPrev ? delta(s.distanceKm, prev.distanceKm) : nil)
                TMMetricTile(title: "Drives", value: "\(s.driveCount)", systemImage: "number", caption: "\(TMFormat.duration(minutes: s.drivingMinutes)) behind the wheel")
                TMMetricTile(title: "Energy used", value: TMFormat.energy(s.energyUsedKWh, digits: 0), systemImage: "bolt.fill",
                             caption: hasPrev ? delta(s.energyUsedKWh, prev.energyUsedKWh) : nil)
                TMMetricTile(title: "Efficiency", value: TMFormat.consumption(s.averageWhPerKm, miles: miles), systemImage: "leaf",
                             caption: hasPrev ? prev.averageWhPerKm.map { "was \(TMFormat.consumption($0, miles: miles))" } : nil)
                TMMetricTile(title: "Longest drive", value: TMFormat.distance(s.longestDriveKm, miles: miles, digits: 0), systemImage: "arrow.left.and.right")
                TMMetricTile(title: "Top speed", value: TMFormat.speed(s.maxSpeedKmh, miles: miles), systemImage: "speedometer")
            }

            TMSectionHeader(title: "Charging", systemImage: "bolt.car")
            TMTileGrid(columns: 2) {
                TMMetricTile(title: "Energy added", value: TMFormat.energy(s.energyAddedKWh, digits: 0), systemImage: "battery.100percent.bolt", caption: "\(s.chargeCount) sessions")
                TMMetricTile(title: "Charging cost", value: TMFormat.currency(s.chargingCost), systemImage: "dollarsign.circle",
                             caption: s.hasEstimatedCosts ? "incl. home-rate estimates" : (hasPrev ? delta(s.chargingCost, prev.chargingCost) : nil))
                TMMetricTile(title: "Avg cost / kWh", value: TMFormat.currency(s.costPerKWh), systemImage: "gauge.with.dots.needle.50percent")
                TMMetricTile(title: "DC share", value: s.dcShare.map { String(format: "%.0f%%", $0 * 100) } ?? "—", systemImage: "bolt.circle")
                TMMetricTile(title: "Time charging", value: TMFormat.duration(minutes: s.chargingMinutes), systemImage: "clock")
                TMMetricTile(title: "Vampire drain", value: s.vampireDrainPerDay.map { String(format: "%.1f%%/day", $0) } ?? "—", systemImage: "moon.zzz",
                             caption: String(format: "%.0f h parked", s.parkedHours))
            }

            dailyChart(s)
        }
        .navigationTitle("Summary")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await store.refresh() }
    }

    private func delta(_ now: Double, _ before: Double) -> String? {
        guard before > 0 else { return nil }
        let change = (now - before) / before * 100
        return String(format: "%@%.0f%% vs previous", change >= 0 ? "+" : "−", abs(change))
    }

    @ViewBuilder
    private func dailyChart(_ s: TMPeriodSummary) -> some View {
        let buckets = s.dailyBuckets()
        if buckets.count >= 2 && period != .day {
            let t = theme.tokens
            VStack(alignment: .leading, spacing: 12) {
                Picker("Chart", selection: $chart) {
                    ForEach(ChartKind.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                Chart(buckets) { b in
                    switch chart {
                    case .distance:
                        BarMark(x: .value("Day", b.day, unit: .day), y: .value(miles ? "mi" : "km", miles ? b.distanceKm / TMFormat.kmPerMile : b.distanceKm))
                            .foregroundStyle(Color.blue.gradient)
                    case .energy:
                        BarMark(x: .value("Day", b.day, unit: .day), y: .value("kWh", b.energyAddedKWh))
                            .foregroundStyle(by: .value("Type", "Charged"))
                        BarMark(x: .value("Day", b.day, unit: .day), y: .value("kWh", -b.energyUsedKWh))
                            .foregroundStyle(by: .value("Type", "Used"))
                    }
                }
                .chartForegroundStyleScale(["Charged": t.success, "Used": t.accent])
                .frame(height: 200)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(t.cardBG))
        }
    }
}

// MARK: - Costs by location

@MainActor
struct TeslaMateGeofenceCostView: View {
    @Environment(\.brandTheme) private var theme
    @ObservedObject private var store = TeslaMateStore.shared
    private let prefs = TMPrefs()

    private struct Place: Identifiable {
        let name: String
        let charges: [TMCharge]
        let summary: TMPeriodSummary
        var id: String { name }
    }

    private var places: [Place] {
        Dictionary(grouping: store.charges) { $0.address ?? "Unknown" }
            .map { name, charges in
                Place(name: name, charges: charges, summary: TMPeriodSummary(drives: [], charges: charges, parked: [], settings: prefs.costSettings))
            }
            .sorted { $0.summary.chargingCost > $1.summary.chargingCost }
    }

    var body: some View {
        let list = places
        let t = theme.tokens
        return TMScreen {
            if list.isEmpty {
                TMMessageCard(title: "No charging data", message: "Charges appear here grouped by TeslaMate geofence or address.", systemImage: "mappin.slash")
            } else {
                Chart(list.prefix(8)) { p in
                    SectorMark(angle: .value("kWh", p.summary.energyAddedKWh), innerRadius: .ratio(0.6), angularInset: 1.5)
                        .foregroundStyle(by: .value("Place", p.name))
                        .cornerRadius(4)
                }
                .chartLegend(position: .bottom, spacing: 12)
                .frame(height: 240)
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(t.cardBG))

                ForEach(list) { p in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(p.name).font(.headline).foregroundStyle(t.textPrimary).lineLimit(1)
                            Spacer()
                            Text(TMFormat.currency(p.summary.chargingCost)).font(.headline).monospacedDigit()
                        }
                        HStack(spacing: 12) {
                            Label("\(p.charges.count)", systemImage: "number")
                            Label(TMFormat.energy(p.summary.energyAddedKWh, digits: 0), systemImage: "bolt.fill")
                            Label(p.summary.costPerKWh.map { "\(TMFormat.currency($0))/kWh" } ?? "—", systemImage: "gauge.with.dots.needle.50percent")
                        }
                        .font(.caption)
                        .foregroundStyle(t.textSecondary)
                        if p.summary.hasEstimatedCosts {
                            Text("Some sessions have no cost in TeslaMate. They're estimated at your home rate. Set a cost for this geofence in TeslaMate for exact numbers.")
                                .font(.caption2)
                                .foregroundStyle(t.textSecondary)
                        }
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(t.cardBG))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(t.border, lineWidth: 1))
                }
            }
        }
        .navigationTitle("Costs by location")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Software updates

@MainActor
struct TeslaMateUpdatesView: View {
    @Environment(\.brandTheme) private var theme
    @ObservedObject private var store = TeslaMateStore.shared

    var body: some View {
        let t = theme.tokens
        let updates = store.updates
        return TMScreen {
            if let s = store.status {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Current version").font(.caption).foregroundStyle(t.textSecondary)
                    Text(s.version ?? updates.first?.version ?? "—").font(.title2.weight(.bold)).monospacedDigit()
                    if s.updateAvailable == true {
                        BrandBadge("Update \(s.updateVersion ?? "") available", style: .success)
                    } else {
                        Text("Up to date").font(.footnote).foregroundStyle(t.textSecondary)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(t.cardBG))
            }

            if updates.isEmpty {
                TMMessageCard(title: "No update history", message: store.unsupported.contains("updates") ? "This TeslaMateApi build doesn't expose update history." : "TeslaMate hasn't recorded any software updates yet.", systemImage: "arrow.down.app")
            } else {
                TMSectionHeader(title: "History", systemImage: "clock.arrow.circlepath")
                ForEach(Array(updates.enumerated()), id: \.element.id) { index, u in
                    let nextStart = index > 0 ? updates[index - 1].start : Date()
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: index == 0 ? "checkmark.seal.fill" : "arrow.down.circle")
                            .foregroundStyle(index == 0 ? t.success : t.textSecondary)
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(u.version).font(.subheadline.weight(.semibold)).monospacedDigit()
                            Text(u.start?.formatted(date: .abbreviated, time: .shortened) ?? "—")
                                .font(.caption).foregroundStyle(t.textSecondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 4) {
                            if let m = u.installMinutes {
                                Text("\(Int(m.rounded())) min install").font(.caption)
                            }
                            if let s = u.start, let n = nextStart {
                                Text("\(max(0, Int(n.timeIntervalSince(s) / 86_400))) days on version").font(.caption2).foregroundStyle(t.textSecondary)
                            }
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(t.cardBG))
                }
            }
        }
        .navigationTitle("Software updates")
        .navigationBarTitleDisplayMode(.inline)
    }
}
