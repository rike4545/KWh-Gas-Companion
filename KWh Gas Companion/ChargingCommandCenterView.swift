import SwiftUI

/// A charging-only projection shared by the dashboard hub and Sparky.
struct ChargingMonthForecast {
    let home: Double
    let publicCharging: Double
    let dcFast: Double
    let entryCount: Int
    let energyKWh: Double
    let importedCount: Int
    let daysElapsed: Int
    let daysInMonth: Int

    var spent: Double { home + publicCharging + dcFast }
    var projected: Double { spent / Double(max(1, daysElapsed)) * Double(daysInMonth) }

    static func make(entries: [ExpenseEntry], sessions: [TeslaFiSession], now: Date = .now, calendar: Calendar = .current) -> Self {
        let interval = calendar.dateInterval(of: .month, for: now)
        let start = interval?.start ?? now
        let end = min(now, interval?.end ?? now)
        let logged = entries.filter {
            $0.isEnergyEffective && $0.date >= start && $0.date <= end &&
            $0.amount.isFinite && $0.amount >= 0
        }
        var home = 0.0, publicCharging = 0.0, dcFast = 0.0
        var energyKWh = 0.0
        for entry in logged {
            if let kWh = entry.energyAddedKWh, kWh.isFinite, kWh > 0 { energyKWh += kWh }
            let label = (entry.category + " " + (entry.chargeType ?? "") + " " + (entry.location ?? "")).lowercased()
            if entry.charging?.isSupercharger == true || label.contains("supercharg") || label.contains("dcfc") || label.contains("fast") {
                dcFast += entry.amount
            } else if label.contains("home") {
                home += entry.amount
            } else {
                publicCharging += entry.amount
            }
        }
        // Imported sessions that match a manual entry represent the same charge.
        // A time and energy tolerance handles rounded CSV timestamps and kWh.
        let uniqueImported = sessions.filter { session in
            guard session.startDate >= start, session.startDate <= end,
                  let cost = session.cost, cost.isFinite, cost >= 0 else { return false }
            return !logged.contains { entry in
                let time = entry.charging?.startDate ?? entry.date
                let closeInTime = abs(time.timeIntervalSince(session.startDate)) < 15 * 60 ||
                    abs(entry.date.timeIntervalSince(session.endDate)) < 15 * 60
                let closeInEnergy = entry.energyAddedKWh.map {
                    $0.isFinite && abs($0 - session.energyAddedKWh) <= max(0.5, session.energyAddedKWh * 0.03)
                } ?? false
                return closeInTime && closeInEnergy
            }
        }
        for session in uniqueImported {
            if session.energyAddedKWh.isFinite && session.energyAddedKWh > 0 { energyKWh += session.energyAddedKWh }
            let label = (session.location ?? "").lowercased()
            if label.contains("supercharg") || label.contains("dcfc") || label.contains("electrify") || label.contains("evgo") {
                dcFast += session.cost ?? 0
            } else if label.contains("home") {
                home += session.cost ?? 0
            } else {
                publicCharging += session.cost ?? 0
            }
        }
        let elapsed = max(1, calendar.dateComponents([.day], from: start, to: now).day.map { $0 + 1 } ?? 1)
        let days = calendar.range(of: .day, in: .month, for: now)?.count ?? 30
        return .init(home: home, publicCharging: publicCharging, dcFast: dcFast,
                     entryCount: logged.count, energyKWh: energyKWh, importedCount: uniqueImported.count,
                     daysElapsed: elapsed, daysInMonth: days)
    }
}

/// Fuel-only comparison over the same estimated distance. Payment and insurance are excluded.
struct MonthlyFuelComparison {
    let estimatedMiles: Double
    let gasolineCost: Double
    let evChargingCost: Double
    let gasolineGallons: Double

    var savings: Double { gasolineCost - evChargingCost }
    var breakEvenRatePerKWh: Double { gasolineCost / (estimatedMiles > 0 ? estimatedMiles : 1) }

    static func make(kWh: Double, evCost: Double, gasPrice: Double, mpg: Double, kWhPer100Miles: Double) -> Self? {
        guard kWh.isFinite, kWh > 0, evCost.isFinite, evCost >= 0,
              gasPrice.isFinite, gasPrice >= 0, mpg.isFinite, mpg > 0,
              kWhPer100Miles.isFinite, kWhPer100Miles > 0 else { return nil }
        let miles = kWh * 100 / kWhPer100Miles
        let gallons = miles / mpg
        return Self(estimatedMiles: miles, gasolineCost: gallons * gasPrice,
                    evChargingCost: evCost, gasolineGallons: gallons)
    }
}

@MainActor
struct ChargingCommandCenterView: View {
    @EnvironmentObject private var entriesStore: EntriesStore
    @EnvironmentObject private var teslaFiStore: TeslaFiSessionStore
    @EnvironmentObject private var profileStore: ProfileStore
    @AppStorage("defaultCurrencyCode") private var currency = Locale.current.currency?.identifier ?? "USD"
    @AppStorage("budget_supercharging") private var dcBudget = 0.0
    @AppStorage("evgas.monthlyChargingBudget") private var monthlyChargingBudget = 0.0
    @AppStorage("evgas.gasPricePerGallon") private var gasPricePerGallon = 3.80
    @AppStorage("evgas.iceMPG") private var iceMPG = 28.0
    @AppStorage("evgas.kwhPer100Miles") private var kWhPer100Miles = 28.0
    @AppStorage("charging.quickPreset.location") private var savedLocation = ""
    @AppStorage("charging.quickPreset.rate") private var savedRate = 0.0
    @AppStorage("charging.quickPreset.kind") private var savedKind = "Public"
    @State private var location = ""
    @State private var rate = ""
    @State private var energy = ""
    @State private var kind = "Public"
    @State private var editing: ExpenseEntry?
    @State private var saveMessage: String?

    private var forecast: ChargingMonthForecast {
        ChargingMonthForecast.make(entries: entriesStore.entries, sessions: teslaFiStore.sessions)
    }
    private var amount: Double? {
        guard let kWh = Double(energy), let price = Double(rate),
              kWh.isFinite, price.isFinite, kWh > 0, price >= 0 else { return nil }
        return kWh * price
    }
    private func money(_ value: Double) -> String {
        value.formatted(.currency(code: currency))
    }

    var body: some View {
        Form {
            Section("Charging this month") {
                LabeledContent("Home", value: money(forecast.home))
                LabeledContent("Public", value: money(forecast.publicCharging))
                LabeledContent("DC fast charging", value: money(forecast.dcFast))
                LabeledContent("Spent", value: money(forecast.spent))
                if forecast.entryCount + forecast.importedCount > 0 {
                    LabeledContent("Projected month end", value: money(forecast.projected))
                    Text("Run rate through day \(forecast.daysElapsed) of \(forecast.daysInMonth). Based on \(forecast.entryCount) logged entries and \(forecast.importedCount) unmatched imported sessions. A projection, not a bill.")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    Text("Log or import a charge to see a forecast.")
                        .foregroundStyle(.secondary)
                }
                if dcBudget > 0 {
                    LabeledContent("DC budget", value: money(dcBudget))
                    Text(forecast.dcFast > dcBudget ? "DC spend is over budget." : "DC budget remaining: \(money(max(0, dcBudget - forecast.dcFast)))")
                        .font(.footnote)
                }
            }

            Section("Charging budget vs gasoline") {
                monthlyComparison
            }

            Section("Quick charging entry") {
                Picker("Type", selection: $kind) {
                    Text("Home").tag("Home")
                    Text("Public").tag("Public")
                    Text("DC fast").tag("DC fast")
                }
                TextField("Location", text: $location)
                TextField("Energy (kWh)", text: $energy).keyboardType(.decimalPad)
                TextField("Price per kWh", text: $rate).keyboardType(.decimalPad)
                if let amount { LabeledContent("Estimated total", value: money(amount)) }
                Button("Save charge") { saveCharge() }
                    .disabled(amount == nil || location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Save location and rate as preset") {
                    guard let value = Double(rate), value.isFinite, value >= 0,
                          !location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                    savedLocation = location.trimmingCharacters(in: .whitespacesAndNewlines)
                    savedRate = value
                    savedKind = kind
                    saveMessage = "Preset saved."
                }
                .disabled(Double(rate) == nil || location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if !savedLocation.isEmpty {
                    Button("Use \(savedLocation) preset") {
                        location = savedLocation
                        rate = String(savedRate)
                        kind = savedKind
                    }
                }
                if let saveMessage { Text(saveMessage).font(.footnote).foregroundStyle(.secondary) }
            }

            Section("Review charging data") {
                let missing = entriesStore.entries.filter { $0.isEnergyEffective && $0.amount == 0 && ($0.energyAddedKWh ?? 0) > 0 }
                let highRate = entriesStore.entries.filter { $0.isEnergyEffective && ($0.costPerKWh ?? 0) > 2 }
                let imported = teslaFiStore.sessions.filter { $0.cost == nil && $0.energyAddedKWh > 0 }
                let duplicateIDs = duplicateEntries()
                if missing.isEmpty && highRate.isEmpty && imported.isEmpty && duplicateIDs.isEmpty {
                    Label("No obvious issues found", systemImage: "checkmark.circle")
                }
                ForEach(missing) { entry in reviewRow("Missing cost", entry: entry) }
                ForEach(highRate) { entry in reviewRow("Rate above \(money(2))/kWh", entry: entry) }
                ForEach(duplicateIDs) { entry in reviewRow("Possible duplicate", entry: entry) }
                ForEach(imported) { session in
                    Button {
                        editing = ExpenseEntry(date: session.endDate, amount: 0, category: "Charging",
                            energyKWh: session.energyAddedKWh, location: session.location,
                            vehicleName: profileStore.selectedVehicle?.displayName,
                            vehicleID: profileStore.selectedVehicleID, isEnergy: true)
                    } label: {
                        Label("Add cost for \(session.displayLocation)", systemImage: "plus.circle")
                    }
                }
                Text("Review suggestions before changing records. Imported sessions stay intact; adding a matching entry excludes them from the forecast.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Charging")
        .onAppear {
            if location.isEmpty && !savedLocation.isEmpty {
                location = savedLocation
                rate = String(savedRate)
                kind = savedKind
            }
        }
        .sheet(item: $editing) { entry in
            AddEditEntryView(entry: entry, onSave: {
                entriesStore.upsert($0)
                editing = nil
            }, onCancel: { editing = nil })
        }
    }

    @ViewBuilder
    private var monthlyComparison: some View {
        LabeledContent("Monthly charging budget") {
            TextField("Set budget", value: $monthlyChargingBudget,
                      format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 110)
        }
        LabeledContent("Gas price per gallon") {
            TextField("Gas price", value: $gasPricePerGallon,
                      format: .number.precision(.fractionLength(0...3)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 110)
        }
        LabeledContent("Gas vehicle MPG") {
            TextField("MPG", value: $iceMPG, format: .number.precision(.fractionLength(0...1)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 110)
        }
        LabeledContent("EV kWh per 100 miles") {
            TextField("Efficiency", value: $kWhPer100Miles,
                      format: .number.precision(.fractionLength(0...1)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 110)
        }

        if let result = MonthlyFuelComparison.make(
            kWh: forecast.energyKWh, evCost: forecast.spent,
            gasPrice: gasPricePerGallon, mpg: iceMPG, kWhPer100Miles: kWhPer100Miles
        ) {
            LabeledContent("Logged charging", value: money(result.evChargingCost))
            LabeledContent("Gas for same distance", value: money(result.gasolineCost))
            LabeledContent("Estimated distance", value: result.estimatedMiles.formatted(.number.precision(.fractionLength(0))) + " mi")
            LabeledContent(result.savings >= 0 ? "EV fuel savings" : "Gas fuel savings",
                           value: money(abs(result.savings)))
            if monthlyChargingBudget.isFinite && monthlyChargingBudget > 0 {
                LabeledContent("Charging budget remaining",
                               value: money(monthlyChargingBudget - result.evChargingCost))
                LabeledContent("Gas vs charging budget",
                               value: money(result.gasolineCost - monthlyChargingBudget))
            }
            Text("Distance is estimated from logged kWh at your EV efficiency setting. Gas cost uses the same distance, gas price and MPG above. These figures compare fuel only; missing charging costs, charging losses, payment, insurance and maintenance can change the result.")
                .font(.footnote).foregroundStyle(.secondary)
        } else {
            Text("Log a charge with kWh and cost, then enter a positive MPG and EV efficiency to compare this month with gasoline.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func reviewRow(_ title: String, entry: ExpenseEntry) -> some View {
        Button { editing = entry } label: {
            Label("\(title): \(entry.location ?? entry.category)", systemImage: "exclamationmark.circle")
        }
    }

    private func duplicateEntries() -> [ExpenseEntry] {
        var seen = Set<String>()
        return entriesStore.entries.filter { entry in
            guard entry.isEnergyEffective else { return false }
            return !seen.insert(entry.dedupeKey()).inserted
        }
    }

    private func saveCharge() {
        guard let amount, let kWh = Double(energy) else { return }
        let site = location.trimmingCharacters(in: .whitespacesAndNewlines)
        var details = ChargingDetails()
        details.startDate = .now
        details.energyAddedKWh = kWh
        details.siteName = site
        details.pricePerKWh = Double(rate)
        details.isSupercharger = kind == "DC fast"
        details.vehicleName = profileStore.selectedVehicle?.displayName
        let entry = ExpenseEntry.fromCharging(amount: amount, currencyCode: currency,
            category: kind == "Home" ? "Home Charging" : (kind == "DC fast" ? "Fast DCFC" : "Public Charging"),
            location: site, details: details)
        var owned = entry
        owned.vehicleID = profileStore.selectedVehicleID
        if entriesStore.entries.contains(where: { $0.dedupeKey() == owned.dedupeKey() }) {
            saveMessage = "A matching charge already exists. Review it before adding another."
            return
        }
        entriesStore.upsert(owned)
        energy = ""
        saveMessage = "Charge saved."
    }
}
