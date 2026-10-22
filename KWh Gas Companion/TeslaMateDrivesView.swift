//
//  TeslaMateDrivesView.swift
//  KWh Gas Companion
//
//  Drive history grouped by day, and a drive detail screen with the route
//  map, speed / power / elevation / battery charts, and a per-drive cost and
//  gas-savings calculator.
//

import SwiftUI
import MapKit
import Charts

@MainActor
struct TeslaMateDrivesView: View {
    @Environment(\.brandTheme) private var theme
    @ObservedObject private var store = TeslaMateStore.shared
    @ObservedObject private var tagStore = TMTripTagStore.shared
    private let prefs = TMPrefs()
    @State private var search = ""
    @State private var minDistanceKm: Double = 0
    @State private var tagFilter: TMTripTag?

    private var miles: Bool { store.prefersMiles }

    private var filtered: [TMDrive] {
        store.drives.filter { d in
            (d.distanceKm ?? 0) >= minDistanceKm &&
            (tagFilter == nil || tagStore.tag(for: d.id) == tagFilter) &&
            (search.isEmpty
                || (d.startAddress ?? "").localizedCaseInsensitiveContains(search)
                || (d.endAddress ?? "").localizedCaseInsensitiveContains(search))
        }
    }

    private var grouped: [TMDayGroup<TMDrive>] {
        TMDayGroup.make(filtered) { $0.start }
    }

    var body: some View {
        List {
            if store.drives.isEmpty {
                Section {
                    TMMessageCard(title: "No drives yet", message: "Drives TeslaMate recorded in the last \(store.historyDays) days show up here. You can load more history in Connection settings.", systemImage: "road.lanes")
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            if !store.drives.isEmpty {
                Section {
                    TMTagSummaryCard(drives: store.drives, miles: miles, fallbackWhPerKm: prefs.fallbackWhPerKm)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            ForEach(grouped) { group in
                Section {
                    ForEach(group.items) { drive in
                        NavigationLink {
                            TeslaMateDriveDetailView(drive: drive)
                        } label: {
                            row(drive)
                        }
                    }
                } header: {
                    HStack {
                        Text(group.day.tmDayTitle)
                        Spacer()
                        Text(TMFormat.distance(group.items.compactMap(\.distanceKm).reduce(0, +), miles: miles))
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(theme.tokens.screenBG.ignoresSafeArea())
        .searchable(text: $search, prompt: "Search places")
        .navigationTitle("Drives")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await store.refresh() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Label", selection: $tagFilter) {
                        Text("All labels").tag(TMTripTag?.none)
                        ForEach(TMTripTag.allCases) { Text($0.label).tag(TMTripTag?.some($0)) }
                    }
                    Picker("Minimum distance", selection: $minDistanceKm) {
                        Text("All drives").tag(0.0)
                        Text(miles ? "1 mi or more" : "2 km or more").tag(miles ? TMFormat.kmPerMile : 2.0)
                        Text(miles ? "10 mi or more" : "15 km or more").tag(miles ? 10 * TMFormat.kmPerMile : 15.0)
                        Text(miles ? "50 mi or more" : "80 km or more").tag(miles ? 50 * TMFormat.kmPerMile : 80.0)
                    }
                } label: {
                    Image(systemName: (minDistanceKm > 0 || tagFilter != nil) ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                }
                .accessibilityLabel("Filter drives")
            }
        }
    }

    private func row(_ d: TMDrive) -> some View {
        let t = theme.tokens
        return HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 2) {
                Text(d.start?.tmTime ?? "—").font(.caption.weight(.semibold)).monospacedDigit()
                Text(TMFormat.duration(minutes: d.durationMin)).font(.caption2).foregroundStyle(t.textSecondary)
            }
            .frame(width: 58, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                Text(d.startAddress ?? "Unknown").font(.subheadline.weight(.medium)).lineLimit(1)
                Text("→ " + (d.endAddress ?? "Unknown")).font(.subheadline).foregroundStyle(t.textSecondary).lineLimit(1)
                HStack(spacing: 8) {
                    if let s = d.startSoc, let e = d.endSoc {
                        Label("\(Int(s))→\(Int(e))%", systemImage: "battery.50percent").labelStyle(.titleAndIcon)
                    }
                    Text(TMFormat.consumption(d.consumptionWhKm, miles: miles))
                    if let tag = tagStore.tag(for: d.id) { TMTagBadge(tag: tag) }
                }
                .font(.caption2)
                .foregroundStyle(t.textSecondary)
            }
            Spacer(minLength: 0)
            Text(TMFormat.distance(d.distanceKm, miles: miles))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Drive detail

@MainActor
struct TeslaMateDriveDetailView: View {
    @Environment(\.brandTheme) private var theme
    @ObservedObject private var store = TeslaMateStore.shared
    @ObservedObject private var tagStore = TMTripTagStore.shared
    private let prefs = TMPrefs()
    let drive: TMDrive

    @State private var points: [TMDrivePoint] = []
    @State private var loading = true
    @State private var loadError: String?
    @State private var chart: ChartKind = .speed

    enum ChartKind: String, CaseIterable, Identifiable {
        case speed = "Speed", power = "Power", elevation = "Elevation", battery = "Battery"
        var id: String { rawValue }
    }

    private var miles: Bool { store.prefersMiles }
    private var fahrenheit: Bool { store.prefersFahrenheit }

    var body: some View {
        TMScreen {
            routeMap
            header
            tagPicker
            statsGrid
            costCard
            chartCard
        }
        .navigationTitle(drive.start?.tmShortDateTime ?? "Drive")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do {
                points = try await store.driveDetail(drive.id)
            } catch let error as TeslaMateAPIError {
                loadError = error.errorDescription
            } catch {
                loadError = error.localizedDescription
            }
            loading = false
        }
    }

    // MARK: Map

    @ViewBuilder
    private var routeMap: some View {
        let coords = points.map(\.coordinate)
        ZStack {
            if coords.count >= 2 {
                Map(initialPosition: .automatic) {
                    MapPolyline(coordinates: coords)
                        .stroke(theme.tokens.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                    if let first = coords.first {
                        Annotation("Start", coordinate: first) {
                            Circle().fill(.green).frame(width: 12, height: 12).overlay(Circle().stroke(.white, lineWidth: 2))
                        }
                    }
                    if let last = coords.last {
                        Annotation("End", coordinate: last) {
                            Circle().fill(.red).frame(width: 12, height: 12).overlay(Circle().stroke(.white, lineWidth: 2))
                        }
                    }
                }
                .mapStyle(.standard(pointsOfInterest: .excludingAll))
            } else {
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.tokens.cardBG)
                if loading {
                    ProgressView()
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: "map").font(.title2)
                        Text(loadError ?? "No route recorded for this drive.").font(.footnote).multilineTextAlignment(.center)
                    }
                    .foregroundStyle(theme.tokens.textSecondary)
                    .padding()
                }
            }
        }
        .frame(height: 240)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(theme.tokens.border, lineWidth: 1))
    }

    private var header: some View {
        let t = theme.tokens
        return VStack(alignment: .leading, spacing: 6) {
            Label(drive.startAddress ?? "Unknown", systemImage: "circle.fill")
                .foregroundStyle(t.textPrimary)
                .labelStyle(TMDotLabelStyle(color: .green))
            Label(drive.endAddress ?? "Unknown", systemImage: "circle.fill")
                .foregroundStyle(t.textPrimary)
                .labelStyle(TMDotLabelStyle(color: .red))
            if let s = drive.start, let e = drive.end {
                Text("\(s.tmTime) – \(e.tmTime) · \(TMFormat.duration(minutes: drive.durationMin))")
                    .font(.caption)
                    .foregroundStyle(t.textSecondary)
            }
        }
        .font(.subheadline.weight(.medium))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var tagPicker: some View {
        Picker("Label", selection: Binding(
            get: { tagStore.tag(for: drive.id) },
            set: { tagStore.setTag($0, for: drive.id) }
        )) {
            Text("None").tag(TMTripTag?.none)
            ForEach(TMTripTag.allCases) { Label($0.label, systemImage: $0.systemImage).tag(TMTripTag?.some($0)) }
        }
        .pickerStyle(.segmented)
    }

    private var statsGrid: some View {
        let energy = drive.energy(fallbackWhPerKm: prefs.fallbackWhPerKm)
        return TMTileGrid(columns: 3) {
            TMMetricTile(title: "Distance", value: TMFormat.distance(drive.distanceKm, miles: miles), systemImage: "road.lanes")
            TMMetricTile(title: "Energy", value: TMFormat.energy(energy), systemImage: "bolt.fill")
            TMMetricTile(title: "Efficiency", value: TMFormat.consumption(drive.consumptionWhKm ?? energy.flatMap { e in drive.distanceKm.map { e * 1000 / max($0, 0.1) } }, miles: miles), systemImage: "leaf")
            TMMetricTile(title: "Avg speed", value: TMFormat.speed(drive.speedAvgKmh, miles: miles), systemImage: "speedometer")
            TMMetricTile(title: "Top speed", value: TMFormat.speed(drive.speedMaxKmh, miles: miles), systemImage: "gauge.with.dots.needle.100percent")
            TMMetricTile(title: "Max power", value: drive.powerMaxKW.map { String(format: "%.0f kW", $0) } ?? "—", systemImage: "bolt.horizontal",
                         caption: drive.powerMinKW.map { String(format: "Regen %.0f kW", abs($0)) })
            TMMetricTile(title: "Battery", value: "\(TMFormat.percent(drive.startSoc)) → \(TMFormat.percent(drive.endSoc))", systemImage: "battery.75percent")
            TMMetricTile(title: "Range used", value: TMFormat.distance(drive.rangeUsedKm, miles: miles, digits: 0), systemImage: "arrow.left.and.right",
                         caption: rangeEfficiencyCaption)
            TMMetricTile(title: "Temp", value: TMFormat.temperature(drive.outsideTempC, fahrenheit: fahrenheit), systemImage: "thermometer.medium",
                         caption: drive.insideTempC.map { "Cabin \(TMFormat.temperature($0, fahrenheit: fahrenheit))" })
        }
    }

    /// How far the car went compared to the rated range it used, e.g. "92% of rated".
    private var rangeEfficiencyCaption: String? {
        guard let used = drive.rangeUsedKm, used > 0, let d = drive.distanceKm else { return nil }
        return "\(Int((d / used * 100).rounded()))% of rated"
    }

    // MARK: Cost

    private var costCard: some View {
        let t = theme.tokens
        let energy = drive.energy(fallbackWhPerKm: prefs.fallbackWhPerKm) ?? 0
        let settings = prefs.costSettings
        let electric = settings.electricityCost(kWh: energy)
        let gas = settings.gasCost(km: drive.distanceKm ?? 0)
        return VStack(alignment: .leading, spacing: 12) {
            TMSectionHeader(title: "Cost vs gas", systemImage: "fuelpump")
            HStack(spacing: 12) {
                TMMetricTile(title: "Electricity", value: TMFormat.currency(electric), systemImage: "bolt.fill",
                             caption: String(format: "%.1f kWh × %@", energy, TMFormat.currency(settings.homeRatePerKWh)))
                TMMetricTile(title: "Same trip in gas", value: TMFormat.currency(gas), systemImage: "fuelpump.fill",
                             caption: String(format: "%.0f MPG × %@/gal", settings.iceMPG, TMFormat.currency(settings.gasPricePerGallon)))
            }
            HStack {
                Image(systemName: gas >= electric ? "arrow.down.circle.fill" : "arrow.up.circle.fill")
                    .foregroundStyle(gas >= electric ? t.success : t.danger)
                Text(gas >= electric ? "Saved \(TMFormat.currency(gas - electric)) on this drive" : "Cost \(TMFormat.currency(electric - gas)) more than gas")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(t.textPrimary)
            }
            .padding(.leading, 4)
            Text("Rates are set in Connection settings.")
                .font(.caption2)
                .foregroundStyle(t.textSecondary)
                .padding(.leading, 4)
        }
    }

    // MARK: Charts

    @ViewBuilder
    private var chartCard: some View {
        if points.count >= 2 {
            let t = theme.tokens
            VStack(alignment: .leading, spacing: 12) {
                Picker("Chart", selection: $chart) {
                    ForEach(ChartKind.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                Chart(points) { p in
                    if let date = p.date, let v = value(for: p) {
                        LineMark(x: .value("Time", date), y: .value(chart.rawValue, v))
                            .interpolationMethod(.monotone)
                            .foregroundStyle(color(for: chart))
                        if chart != .power {
                            AreaMark(x: .value("Time", date), y: .value(chart.rawValue, v))
                                .interpolationMethod(.monotone)
                                .foregroundStyle(color(for: chart).opacity(0.15).gradient)
                        }
                    }
                }
                .chartYAxisLabel(unitLabel)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.hour().minute())
                    }
                }
                .frame(height: 200)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(t.cardBG))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(t.border, lineWidth: 1))
        }
    }

    private func value(for p: TMDrivePoint) -> Double? {
        switch chart {
        case .speed: return p.speedKmh.map { miles ? $0 / TMFormat.kmPerMile : $0 }
        case .power: return p.powerKW
        case .elevation: return p.elevation.map { miles ? $0 * 3.28084 : $0 }
        case .battery: return p.batteryLevel
        }
    }

    private var unitLabel: String {
        switch chart {
        case .speed: return miles ? "mph" : "km/h"
        case .power: return "kW"
        case .elevation: return miles ? "ft" : "m"
        case .battery: return "%"
        }
    }

    private func color(for kind: ChartKind) -> Color {
        switch kind {
        case .speed: return .blue
        case .power: return theme.tokens.accent
        case .elevation: return .brown
        case .battery: return .green
        }
    }
}

struct TMDotLabelStyle: LabelStyle {
    let color: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 8, height: 8)
            configuration.title.lineLimit(2)
        }
    }
}
