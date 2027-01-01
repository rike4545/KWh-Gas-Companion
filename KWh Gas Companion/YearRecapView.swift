//
//  YearRecapView.swift
//  KWh Gas Companion
//
//  Opens the yearly recap: pick a year, play it, or read the numbers.
//

import SwiftUI

@MainActor
struct YearRecapView: View {
    @EnvironmentObject private var entriesStore: EntriesStore
    @EnvironmentObject private var teslaFiStore: TeslaFiSessionStore
    @EnvironmentObject private var profileStore: ProfileStore
    @StateObject private var teslaFiUnlock = TeslaFiEntitlementStore.shared
    @StateObject private var tripStore = TeslaFiTripStore(persistToDisk: true)
    @Environment(\.appThemeBox) private var themeBox

    @AppStorage("defaultCurrencyCode") private var currency = Locale.current.currency?.identifier ?? "USD"
    // Shared with the gas converter, so the figures agree across the app.
    @AppStorage("gasToKwh.lastGasPrice") private var gasPrice: Double = 0
    @AppStorage("gasToKwh.lastMPG") private var mpg: Double = 30

    @State private var input = RecapInput()
    @State private var year: Int?
    @State private var typedMiles: Double = 0
    @State private var isPlaying = false
    @State private var isPlayingSample = false
    @State private var showReceipt = false

    private var theme: any AppThemeSpec { themeBox.base }
    private var years: [Int] { YearRecap.years(in: input) }
    private var shownYear: Int { year ?? YearRecap.defaultYear(in: input) }

    private var recap: YearRecap? { make(shownYear) }
    private var style: RecapStyle { RecapStyle(currency: currency, isSample: false, vehicle: profileStore.selectedVehicle) }

    private func make(_ year: Int) -> YearRecap? {
        YearRecap.make(year: year, input: input, typedMiles: Self.savedMiles(year), mpg: mpg, gasPrice: gasPrice)
    }

    private func pastYears(before year: Int) -> [YearRecap] {
        years.filter { $0 < year }.prefix(3).compactMap(make)
    }

    private var sample: YearRecap? {
        YearRecap.make(year: shownYear, input: .sample(year: shownYear), mpg: 30, gasPrice: 3.25)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                cover
                if let recap {
                    if years.count > 1 { yearPicker }
                    numbersRow(recap)
                    assumptions(recap)
                } else {
                    emptyCard
                }
            }
            .padding(16)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(Rectangle().fill(theme.screenBackground).ignoresSafeArea())
        .navigationTitle("\(String(shownYear)) Recap")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: reload)
        .task { await teslaFiUnlock.load(); reload() }
        .onChange(of: entriesStore.entries.count) { _, _ in reload() }
        .onChange(of: teslaFiStore.sessionCount) { _, _ in reload() }
        .onChange(of: shownYear) { _, new in typedMiles = Self.savedMiles(new) ?? 0 }
        .onChange(of: typedMiles) { _, new in Self.saveMiles(new, year: shownYear) }
        .fullScreenCover(isPresented: $isPlaying) {
            if let recap {
                YearRecapStoryView(recap: recap, pastYears: pastYears(before: recap.year), style: style)
            }
        }
        .fullScreenCover(isPresented: $isPlayingSample) {
            if let sample {
                YearRecapStoryView(recap: sample, pastYears: [],
                                   style: RecapStyle(currency: currency, isSample: true, vehicle: profileStore.selectedVehicle))
            }
        }
        .navigationDestination(isPresented: $showReceipt) {
            if let recap { YearRecapReceiptView(recap: recap, style: style) }
        }
    }

    // MARK: - Cover

    private var cover: some View {
        ZStack(alignment: .topLeading) {
            RoadScenery(palette: .dusk, horizon: 0.6, roadHeight: 50, bottomInset: 12, seed: shownYear)
            LinearGradient(colors: [.black.opacity(0.4), .clear], startPoint: .top, endPoint: .center)
            RoadCar(vehicle: profileStore.selectedVehicle, width: 170)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, 14)
                .padding(.bottom, 24)
            VStack(alignment: .leading, spacing: 4) {
                Text("Your year on the road").font(.headline)
                Text(String(shownYear)).font(.roadFigure(64)).minimumScaleFactor(0.5).lineLimit(1)
                Button {
                    if recap == nil { isPlayingSample = true } else { isPlaying = true }
                } label: {
                    Label(recap == nil ? "See a Sample" : "Play Recap", systemImage: "play.fill")
                        .font(.headline)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 48)
                        .foregroundStyle(.black)
                        .background(Capsule().fill(Color(hex: "#B8F04A")))
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
            .foregroundStyle(.white)
            .padding(20)
        }
        .frame(height: 330)
        .clipShape(RoundedRectangle(cornerRadius: theme.corner + 8, style: .continuous))
    }

    private var yearPicker: some View {
        Picker("Year", selection: Binding(get: { shownYear }, set: { year = $0 })) {
            ForEach(years.prefix(5), id: \.self) { Text(String($0)).tag($0) }
        }
        .pickerStyle(.segmented)
    }

    private func numbersRow(_ recap: YearRecap) -> some View {
        Button { showReceipt = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "list.bullet.rectangle").font(.title3).foregroundStyle(theme.accent.readableTint)
                VStack(alignment: .leading, spacing: 3) {
                    Text("See the Numbers").font(.headline)
                    Text("\(style.number(recap.kWh)) kWh · \(style.total(recap.cost)) · month by month")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .themedCard()
    }

    private func assumptions(_ recap: YearRecap) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Miles and gas").font(.headline)
            field("Miles driven in \(String(shownYear))", value: $typedMiles, digits: 0)
            Text(milesNote(recap)).font(.footnote).foregroundStyle(.secondary)
            Divider()
            field("Gas price per gallon", value: $gasPrice, digits: 2)
            field("Gas car mpg", value: $mpg, digits: 0)
            Text("Add a gas price to see what the same miles would have cost at the pump.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .themedCard()
    }

    private func milesNote(_ recap: YearRecap) -> String {
        if recap.milesAreTyped { return "Using the miles you typed. Set it to 0 to go back to your odometer readings." }
        if let miles = recap.miles { return "Your odometer readings show \(style.number(miles)) miles. Type a number to use yours instead." }
        return "No odometer readings for this year. Type your miles to see efficiency and cost per mile."
    }

    private func field(_ label: String, value: Binding<Double>, digits: Int) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField(label, value: value, format: .number.precision(.fractionLength(0...digits)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 100)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.07)))
        }
        .font(.subheadline)
    }

    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Nothing logged for \(String(shownYear)) yet").font(.headline)
            Text("Log a charge or import your history and your recap builds itself. Until then, play the sample to see how it looks.")
                .font(.subheadline).foregroundStyle(.secondary)
            NavigationLink("Import charging history") { ChargingImportHubView() }
                .font(.subheadline.weight(.semibold))
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    // MARK: - Data

    private func reload() {
        input = RecapInput.make(
            entries: entriesStore.entries,
            sessions: teslaFiUnlock.hasTeslaFiUnlock ? teslaFiStore.sessions : [],
            trips: teslaFiUnlock.hasTeslaFiUnlock ? tripStore.trips : []
        )
        typedMiles = Self.savedMiles(shownYear) ?? 0
    }

    private static func milesKey(_ year: Int) -> String { "recap.typedMiles.\(year)" }

    private static func savedMiles(_ year: Int) -> Double? {
        let value = UserDefaults.standard.double(forKey: milesKey(year))
        return value > 0 ? value : nil
    }

    private static func saveMiles(_ miles: Double, year: Int) {
        UserDefaults.standard.set(miles.isFinite ? max(0, miles) : 0, forKey: milesKey(year))
    }
}

// MARK: - The numbers

/// Every figure behind the recap, laid out like a cost spreadsheet.
struct YearRecapReceiptView: View {
    let recap: YearRecap
    let style: RecapStyle

    @State private var file: RecapFile?

    var body: some View {
        List {
            Section("Totals") {
                row("Charged", "\(style.number(recap.kWh, 1)) kWh")
                row("Charges", "\(recap.charges)")
                row("Total cost", style.money(recap.cost))
                row("Cost per kWh", recap.costPerKWh.map { style.money($0, digits: 3) })
                row("Miles driven", recap.miles.map { style.number($0) })
                row("Miles per kWh", recap.milesPerKWh.map { style.number($0, 2) })
                row("kWh per mile", recap.kWhPerMile.map { style.number($0, 3) })
                row("Cost per mile", recap.costPerMile.map { style.money($0, digits: 4) })
                if recap.missingCosts > 0 {
                    Text("\(recap.missingCosts) charge\(recap.missingCosts == 1 ? " has" : "s have") no cost saved and count as zero here.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }

            Section("By place") {
                ForEach(recap.sources) { total in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Label(total.source.title, systemImage: total.source.icon).fontWeight(.semibold)
                            Spacer()
                            Text(total.share.formatted(.percent.precision(.fractionLength(1)))).monospacedDigit()
                        }
                        Text("\(style.number(total.kWh, 1)) kWh · \(style.money(total.cost)) · \(style.money(total.costPerKWh ?? 0, digits: 3)) per kWh · \(total.charges) charge\(total.charges == 1 ? "" : "s")")
                            .font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            if let gas = recap.gas {
                Section("Same miles on gas") {
                    row("Gas car", "\(style.number(gas.mpg)) mpg at \(style.money(gas.pricePerGallon))")
                    row("Gallons", style.number(gas.gallons, 1))
                    row("Fuel cost", style.money(gas.cost))
                    row(gas.saved >= 0 ? "You saved" : "You paid more", style.money(abs(gas.saved)))
                }
            }

            if recap.costPerMile != nil {
                Section("At this year's rate") {
                    ForEach([10_000.0, 50_000, 100_000, 150_000], id: \.self) { miles in
                        row("\(style.number(miles)) miles", recap.projectedCost(miles: miles).map { style.total($0) })
                    }
                }
            }

            Section("Month by month") {
                ForEach(recap.activeMonths) { month in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(style.month(month.month)).fontWeight(.semibold)
                            Spacer()
                            Text(style.money(month.cost)).fontWeight(.semibold).monospacedDigit()
                        }
                        Text(details(month)).font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                        Text(RecapSource.allCases.compactMap { source in
                            month.kWhBySource[source].map { "\(source.title) \(style.percent($0 / max(month.kWh, 0.001)))" }
                        }.joined(separator: " · "))
                        .font(.footnote).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            if !recap.superchargerVisits.isEmpty {
                Section("Supercharger visits") {
                    ForEach(Array(recap.superchargerVisits.enumerated()), id: \.offset) { _, visit in
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(visit.date.formatted(date: .abbreviated, time: .omitted))
                                if let site = visit.site { Text(site).font(.footnote).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 3) {
                                Text(visit.cost.map { style.money($0) } ?? "No cost saved")
                                Text("\(style.number(visit.kWh, 1)) kWh").font(.footnote).foregroundStyle(.secondary)
                            }
                            .monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .navigationTitle("\(String(recap.year)) Numbers\(style.isSample ? " (Sample)" : "")")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { export() } label: { Label("Share as spreadsheet", systemImage: "square.and.arrow.up") }
            }
        }
        .sheet(item: $file) { ShareSheet(items: [$0.url]) }
    }

    private func details(_ month: RecapMonth) -> String {
        var parts = ["\(style.number(month.kWh, 1)) kWh"]
        if let rate = month.costPerKWh, month.cost > 0 { parts.append("\(style.money(rate, digits: 3)) per kWh") }
        // Typed miles cover the whole year, so months can't be split out.
        if !recap.milesAreTyped, let miles = month.miles { parts.append("\(style.number(miles)) mi") }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func row(_ label: String, _ value: String?) -> some View {
        if let value { LabeledContent(label) { Text(value).monospacedDigit() } }
    }

    private func export() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("EV Recap \(recap.year).csv")
        do {
            try Data(recap.csv().utf8).write(to: url, options: .atomic)
            file = RecapFile(url: url)
        } catch {
            file = nil
        }
    }
}

struct RecapFile: Identifiable {
    let id = UUID()
    let url: URL
}

// MARK: - Dashboard card

/// Shown on the dashboard from December through January.
struct YearRecapPromoCard: View {
    let year: Int
    let vehicle: VehicleProfile?

    @Environment(\.appThemeBox) private var themeBox

    var body: some View {
        NavigationLink { YearRecapView() } label: {
            ZStack(alignment: .leading) {
                RoadScenery(palette: .dusk, horizon: 0.62, roadHeight: 34, bottomInset: 4, seed: year)
                LinearGradient(colors: [.black.opacity(0.55), .black.opacity(0.1)], startPoint: .leading, endPoint: .trailing)
                RoadCar(vehicle: vehicle, width: 118)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(.trailing, 10)
                    .padding(.bottom, 12)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your \(String(year)) Recap").font(.title3.bold())
                    Label("Play", systemImage: "play.fill")
                        .font(.subheadline.weight(.bold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .foregroundStyle(.black)
                        .background(Capsule().fill(Color(hex: "#B8F04A")))
                }
                .foregroundStyle(.white)
                .padding(18)
            }
            .frame(height: 138)
            .clipShape(RoundedRectangle(cornerRadius: themeBox.base.corner + 4, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your \(String(year)) Recap")
        .accessibilityHint("Opens your yearly recap")
        .accessibilityAddTraits(.isButton)
    }
}
