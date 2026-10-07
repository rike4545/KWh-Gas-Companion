//
//  TeslaMateChargesView.swift
//  KWh Gas Companion
//
//  Charging history grouped by day, and a charge detail screen with the
//  charge curve (power vs. state of charge), voltage/current, AC vs DC,
//  charging efficiency, and cost per kWh.
//

import SwiftUI
import MapKit
import Charts

@MainActor
struct TeslaMateChargesView: View {
    @Environment(\.brandTheme) private var theme
    @ObservedObject private var store = TeslaMateStore.shared
    private let prefs = TMPrefs()
    @State private var search = ""
    @State private var filter: Filter = .all
    @State private var selectedDay: Date?
    @State private var showCalendar = true

    enum Filter: String, CaseIterable, Identifiable {
        case all = "All", ac = "AC", dc = "DC"
        var id: String { rawValue }
    }

    private var filtered: [TMCharge] {
        store.charges.filter { c in
            let typeOK: Bool
            switch filter {
            case .all: typeOK = true
            case .ac: typeOK = !c.likelyDC
            case .dc: typeOK = c.likelyDC
            }
            let dayOK = selectedDay.map { day in c.start.map { Calendar.current.isDate($0, inSameDayAs: day) } ?? false } ?? true
            return typeOK && dayOK && (search.isEmpty || (c.address ?? "").localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        List {
            Section {
                Picker("Type", selection: $filter) {
                    ForEach(Filter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                let summary = TMPeriodSummary(drives: [], charges: filtered, parked: [], settings: prefs.costSettings)
                TMTileGrid(columns: 3) {
                    TMMetricTile(title: "Added", value: TMFormat.energy(summary.energyAddedKWh, digits: 0), systemImage: "bolt.fill", swatch: .ochre)
                    TMMetricTile(title: "Cost", value: TMFormat.currency(summary.chargingCost), systemImage: "dollarsign.circle",
                                 caption: summary.hasEstimatedCosts ? "incl. estimates" : nil, swatch: .clay)
                    TMMetricTile(title: "Avg / kWh", value: TMFormat.currency(summary.costPerKWh), systemImage: "gauge.with.dots.needle.50percent", swatch: .slate)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 4, trailing: 0))
            }

            if !store.charges.isEmpty {
                Section {
                    if showCalendar {
                        TMChargeCalendar(charges: store.charges, selectedDay: $selectedDay)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                    }
                } header: {
                    HStack {
                        Text("Calendar")
                        Spacer()
                        Button(showCalendar ? "Hide" : "Show") {
                            withAnimation(.snappy) { showCalendar.toggle() }
                        }
                        .font(.caption.weight(.semibold))
                        .textCase(nil)
                    }
                }
            }

            if filtered.isEmpty {
                Section {
                    TMMessageCard(title: "No charging sessions", message: store.charges.isEmpty ? "Charges TeslaMate recorded in the last \(store.historyDays) days show up here." : "Nothing matches this filter.", systemImage: "bolt.slash")
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            ForEach(TMDayGroup.make(filtered) { $0.start }) { group in
                Section {
                    ForEach(group.items) { charge in
                        NavigationLink {
                            TeslaMateChargeDetailView(charge: charge)
                        } label: {
                            row(charge)
                        }
                    }
                } header: {
                    HStack {
                        Text(group.day.tmDayTitle)
                        Spacer()
                        Text(TMFormat.energy(group.items.compactMap(\.energyAdded).reduce(0, +)))
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(theme.tokens.screenBG.ignoresSafeArea())
        .searchable(text: $search, prompt: "Search locations")
        .navigationTitle("Charging")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await store.refresh() }
    }

    private func row(_ c: TMCharge) -> some View {
        let t = theme.tokens
        return HStack(spacing: 12) {
            Image(systemName: c.likelyDC ? "bolt.circle.fill" : "powerplug.fill")
                .font(.title3)
                .foregroundStyle(c.likelyDC ? t.accent : t.success)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(c.address ?? "Unknown location").font(.subheadline.weight(.medium)).lineLimit(1)
                HStack(spacing: 6) {
                    Text(c.start?.tmTime ?? "—")
                    Text("·")
                    Text(TMFormat.duration(minutes: c.durationMin))
                    if let s = c.startSoc, let e = c.endSoc {
                        Text("·")
                        Text("\(Int(s))→\(Int(e))%")
                    }
                }
                .font(.caption)
                .foregroundStyle(t.textSecondary)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 3) {
                Text(TMFormat.energy(c.energyAdded)).font(.subheadline.weight(.semibold)).monospacedDigit()
                Text(c.cost.map { TMFormat.currency($0) } ?? "no cost")
                    .font(.caption)
                    .foregroundStyle(c.cost == nil ? t.textTertiary : t.textSecondary)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Charge detail

@MainActor
struct TeslaMateChargeDetailView: View {
    @Environment(\.brandTheme) private var theme
    @ObservedObject private var store = TeslaMateStore.shared
    private let prefs = TMPrefs()
    let charge: TMCharge

    @State private var detail: TMCharge?
    @State private var points: [TMChargePoint] = []
    @State private var loading = true
    @State private var loadError: String?
    @State private var chart: ChartKind = .curve

    enum ChartKind: String, CaseIterable, Identifiable {
        case curve = "Charge curve", power = "Power", electrical = "Volts & amps"
        var id: String { rawValue }
    }

    private var c: TMCharge { detail ?? charge }
    private var fahrenheit: Bool { store.prefersFahrenheit }
    private var miles: Bool { store.prefersMiles }

    var body: some View {
        TMScreen {
            header
            if let coordinate = c.coordinate {
                Map(initialPosition: .region(MKCoordinateRegion(center: coordinate, latitudinalMeters: 600, longitudinalMeters: 600)), interactionModes: []) {
                    Marker(c.address ?? "Charger", systemImage: c.likelyDC ? "bolt.fill" : "powerplug.fill", coordinate: coordinate)
                }
                .frame(height: 130)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .allowsHitTesting(false)
            }
            statsGrid
            chartCard
            if loadError != nil || (!loading && points.isEmpty) {
                TMMessageCard(title: "No charge curve", message: loadError ?? "TeslaMate didn't record detailed samples for this session.", systemImage: "chart.xyaxis.line")
            }
        }
        .navigationTitle(c.start?.tmShortDateTime ?? "Charge")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do {
                let (d, p) = try await store.chargeDetail(charge.id)
                if var d {
                    // The list endpoint carries cost and address; keep them if the detail omits them.
                    d.cost = d.cost ?? charge.cost
                    d.address = d.address ?? charge.address
                    detail = d
                }
                points = p
            } catch let error as TeslaMateAPIError {
                loadError = error.errorDescription
            } catch {
                loadError = error.localizedDescription
            }
            loading = false
        }
    }

    private var header: some View {
        let t = theme.tokens
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(c.address ?? "Unknown location").font(.title3.weight(.bold)).foregroundStyle(t.textPrimary)
                if let s = c.start, let e = c.end {
                    Text("\(s.tmShortDateTime) – \(e.tmTime)").font(.caption).foregroundStyle(t.textSecondary)
                }
            }
            Spacer()
            BrandBadge(c.likelyDC ? (c.fastChargerBrand.map { "DC · \($0)" } ?? "DC fast") : "AC", style: c.likelyDC ? .accent : .success)
        }
    }

    private var statsGrid: some View {
        let peak = points.compactMap(\.powerKW).max() ?? c.maxPowerKW
        let costPerKWh = c.costPerKWh
        return VStack(alignment: .leading, spacing: 10) {
            if let s = c.startSoc, let e = c.endSoc {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("\(Int(s))%").font(.headline)
                        Spacer()
                        Text("+\(Int(e - s))%").font(.caption.weight(.semibold)).foregroundStyle(theme.tokens.success)
                        Spacer()
                        Text("\(Int(e))%").font(.headline)
                    }
                    TMBatteryBar(level: e, charging: true, height: 10)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.tokens.cardBG))
            }
            TMTileGrid(columns: 3) {
                TMMetricTile(title: "Added", value: TMFormat.energy(c.energyAdded), systemImage: "battery.100percent.bolt")
                TMMetricTile(title: "From grid", value: TMFormat.energy(c.energyUsed), systemImage: "powerplug")
                TMMetricTile(title: "Efficiency", value: c.efficiency.map { String(format: "%.0f%%", $0 * 100) } ?? "—", systemImage: "arrow.triangle.2.circlepath",
                             caption: c.efficiency.map { String(format: "%.1f kWh lost", (c.energyUsed ?? 0) * (1 - $0)) })
                TMMetricTile(title: "Cost", value: c.cost.map { TMFormat.currency($0) } ?? TMFormat.currency(prefs.costSettings.electricityCost(kWh: c.energyUsed ?? c.energyAdded ?? 0)),
                             systemImage: "dollarsign.circle", caption: c.cost == nil ? "estimated at home rate" : costPerKWh.map { "\(TMFormat.currency($0))/kWh" })
                TMMetricTile(title: "Duration", value: TMFormat.duration(minutes: c.durationMin), systemImage: "clock")
                TMMetricTile(title: "Peak power", value: peak.map { String(format: "%.0f kW", $0) } ?? "—", systemImage: "bolt.fill",
                             caption: c.averagePowerKW.map { String(format: "avg %.1f kW", $0) })
                TMMetricTile(title: "Range added", value: TMFormat.distance(c.rangeAddedKm, miles: miles, digits: 0), systemImage: "arrow.right")
                TMMetricTile(title: "Outside", value: TMFormat.temperature(c.outsideTempC ?? points.compactMap(\.outsideTempC).first, fahrenheit: fahrenheit), systemImage: "thermometer.medium",
                             caption: points.contains(where: { $0.batteryHeaterOn == true }) ? "Battery heater ran" : nil)
                TMMetricTile(title: "Connector", value: points.compactMap(\.cable).first ?? points.compactMap(\.fastChargerType).first ?? "—", systemImage: "cable.connector",
                             caption: points.compactMap(\.phases).max().map { "\(Int($0))-phase" })
            }
        }
    }

    @ViewBuilder
    private var chartCard: some View {
        let samples = points.filter { $0.powerKW != nil }
        if samples.count >= 2 {
            let t = theme.tokens
            VStack(alignment: .leading, spacing: 10) {
                Picker("Chart", selection: $chart) {
                    ForEach(ChartKind.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                switch chart {
                case .curve:
                    Chart(samples) { p in
                        if let level = p.batteryLevel, let kw = p.powerKW {
                            LineMark(x: .value("Battery %", level), y: .value("kW", kw))
                                .interpolationMethod(.monotone)
                                .foregroundStyle(t.accent)
                            PointMark(x: .value("Battery %", level), y: .value("kW", kw))
                                .symbolSize(12)
                                .foregroundStyle(t.accent.opacity(0.5))
                        }
                    }
                    .chartXAxisLabel("State of charge (%)")
                    .chartYAxisLabel("kW")
                    .frame(height: 220)
                case .power:
                    Chart(samples) { p in
                        if let date = p.date, let kw = p.powerKW {
                            AreaMark(x: .value("Time", date), y: .value("kW", kw))
                                .foregroundStyle(t.success.opacity(0.25).gradient)
                            LineMark(x: .value("Time", date), y: .value("kW", kw))
                                .foregroundStyle(t.success)
                        }
                    }
                    .chartYAxisLabel("kW")
                    .frame(height: 220)
                case .electrical:
                    Chart {
                        ForEach(samples) { p in
                            if let date = p.date, let v = p.voltage {
                                LineMark(x: .value("Time", date), y: .value("Value", v), series: .value("Series", "Volts"))
                                    .foregroundStyle(by: .value("Series", "Volts"))
                            }
                            if let date = p.date, let a = p.current {
                                LineMark(x: .value("Time", date), y: .value("Value", a), series: .value("Series", "Amps"))
                                    .foregroundStyle(by: .value("Series", "Amps"))
                            }
                        }
                    }
                    .chartForegroundStyleScale(["Volts": Color.blue, "Amps": Color.orange])
                    .frame(height: 220)
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(t.cardBG))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(t.border, lineWidth: 1))
        } else if loading {
            ProgressView("Loading charge curve…")
                .frame(maxWidth: .infinity)
                .padding()
        }
    }
}

// MARK: - Charging calendar

/// Month calendar with a dot on every day the car charged (terracotta for DC
/// fast charging, sage for AC). Tapping a day filters the list to that day.
struct TMChargeCalendar: View {
    @Environment(\.brandTheme) private var theme
    let charges: [TMCharge]
    @Binding var selectedDay: Date?
    @State private var month: Date = Calendar.current.tmStartOfMonth(for: Date())

    private var calendar: Calendar { .current }

    private var chargesByDay: [Date: [TMCharge]] {
        Dictionary(grouping: charges.filter { $0.start != nil }) { calendar.startOfDay(for: $0.start!) }
    }

    /// Leading blanks (nil) followed by each day of the month.
    private var cells: [Date?] {
        guard let range = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let firstWeekday = calendar.component(.weekday, from: month)
        let leading = (firstWeekday - calendar.firstWeekday + 7) % 7
        let days: [Date?] = range.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: month) }
        return Array(repeating: nil, count: leading) + days
    }

    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let shift = calendar.firstWeekday - 1
        return Array(symbols[shift...] + symbols[..<shift])
    }

    var body: some View {
        let t = theme.tokens
        let byDay = chargesByDay
        VStack(spacing: 10) {
            HStack {
                Button { shiftMonth(-1) } label: {
                    Image(systemName: "chevron.left").frame(width: 36, height: 36)
                }
                .accessibilityLabel("Previous month")
                Spacer()
                Text(month.formatted(.dateTime.month(.wide).year()))
                    .font(.headline)
                    .foregroundStyle(t.textPrimary)
                Spacer()
                Button { shiftMonth(1) } label: {
                    Image(systemName: "chevron.right").frame(width: 36, height: 36)
                }
                .disabled(month >= calendar.tmStartOfMonth(for: Date()))
                .accessibilityLabel("Next month")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(t.accent)

            let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(t.textTertiary)
                        .frame(maxWidth: .infinity)
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayCell(day, charges: byDay[day] ?? [])
                    } else {
                        Color.clear.frame(height: 40)
                    }
                }
            }

            HStack(spacing: 14) {
                legend(color: SproutPalette.sage, label: "AC")
                legend(color: SproutPalette.terracotta, label: "DC fast")
                Spacer()
                if selectedDay != nil {
                    Button("Show all") { selectedDay = nil }
                        .font(.caption.weight(.semibold))
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(t.cardBG))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(t.border, lineWidth: 1))
    }

    private func dayCell(_ day: Date, charges: [TMCharge]) -> some View {
        let t = theme.tokens
        let isSelected = selectedDay.map { calendar.isDate($0, inSameDayAs: day) } ?? false
        let isToday = calendar.isDateInToday(day)
        let hasAC = charges.contains { !$0.likelyDC }
        let hasDC = charges.contains { $0.likelyDC }
        return Button {
            guard !charges.isEmpty else { return }
            selectedDay = isSelected ? nil : day
        } label: {
            VStack(spacing: 3) {
                Text("\(calendar.component(.day, from: day))")
                    .font(.footnote.weight(isToday ? .bold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? Color.white : (charges.isEmpty ? t.textTertiary : t.textPrimary))
                HStack(spacing: 3) {
                    if hasAC { Circle().fill(isSelected ? Color.white : SproutPalette.sage).frame(width: 5, height: 5) }
                    if hasDC { Circle().fill(isSelected ? Color.white : SproutPalette.terracotta).frame(width: 5, height: 5) }
                }
                .frame(height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? t.accent : (isToday ? t.accent.opacity(0.1) : Color.clear))
            )
        }
        .buttonStyle(.plain)
        .disabled(charges.isEmpty)
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
        .accessibilityValue(charges.isEmpty ? "No charging" : "\(charges.count) charging session\(charges.count == 1 ? "" : "s")")
    }

    private func legend(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label).font(.caption).foregroundStyle(theme.tokens.textSecondary)
        }
    }

    private func shiftMonth(_ delta: Int) {
        if let next = calendar.date(byAdding: .month, value: delta, to: month) {
            month = calendar.tmStartOfMonth(for: next)
        }
    }
}

private extension Calendar {
    func tmStartOfMonth(for date: Date) -> Date {
        self.date(from: dateComponents([.year, .month], from: date)) ?? startOfDay(for: date)
    }
}
