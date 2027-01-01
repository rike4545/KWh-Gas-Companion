//
//  StateElectricityView.swift
//  KWh Gas Companion
//
//  What charging at home costs in your state, next to what you pay.
//

import SwiftUI

@MainActor
struct StateElectricityView: View {
    @Environment(\.appThemeBox) private var themeBox

    @AppStorage("electricity.homeState") private var stateCode = ""
    @AppStorage("electricity.milesPerYear") private var milesPerYear: Double = 12_000
    @AppStorage("settings.defaultHomeRate") private var homeRate: Double = 0.11
    @AppStorage("defaultHomeRatePerKWh") private var missingCostRate: Double = 0.18
    @AppStorage("settings.efficiencyWhMi") private var efficiencyWhMi: Double = 310
    @State private var search = ""

    private var theme: any AppThemeSpec { themeBox.base }
    private var mine: StateElectricityPrice? { StateElectricity.price(stateCode) }
    private var milesPerKWh: Double { efficiencyWhMi > 0 ? 1_000 / efficiencyWhMi : 3.5 }
    private var ranked: [StateElectricityPrice] { StateElectricity.all.sorted { $0.centsPerKWh < $1.centsPerKWh } }
    private var usesStatePrice: Bool {
        guard let mine else { return false }
        return abs(homeRate - mine.dollarsPerKWh) < 0.000_1 && abs(missingCostRate - mine.dollarsPerKWh) < 0.000_1
    }

    var body: some View {
        List {
            Section {
                hero
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section {
                Picker("Your state", selection: $stateCode) {
                    Text("Choose").tag("")
                    ForEach(StateElectricity.all) { Text($0.name).tag($0.code) }
                }
                HStack {
                    Text("Miles a year")
                    Spacer()
                    TextField("12,000", value: $milesPerYear, format: .number.precision(.fractionLength(0)))
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .frame(width: 110)
                }
            } footer: {
                Text("Costs use \(milesPerKWh.formatted(.number.precision(.fractionLength(1)))) mi/kWh from Settings and allow for 10% lost while charging.")
            }
            .listRowBackground(theme.cardBackground)

            if let mine { yourRate(mine) }

            Section {
                ForEach(matches) { stateRow($0) }
            } header: {
                Text("Every state, lowest first")
            }
            .listRowBackground(theme.cardBackground)

            Section {
                Link("State prices at Home Cost Pulse", destination: mine?.page ?? StateElectricity.site)
                Link("U.S. Energy Information Administration", destination: StateElectricity.source)
            } header: {
                Text("Sources")
            } footer: {
                Text("Average home prices for \(StateElectricity.month), from public EIA figures as listed by Home Cost Pulse. Your plan, utility and time of day can differ a lot. Check your bill for your own price.")
            }
            .listRowBackground(theme.cardBackground)
        }
        .scrollContentBackground(.hidden)
        .background(Rectangle().fill(theme.screenBackground).ignoresSafeArea())
        .navigationTitle("Home Charging by State")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "Find a state")
    }

    private var matches: [StateElectricityPrice] {
        let text = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return ranked }
        return ranked.filter { $0.name.localizedCaseInsensitiveContains(text) || $0.code.caseInsensitiveCompare(text) == .orderedSame }
    }

    private func dollars(_ value: Double?, digits: Int = 2) -> String {
        value.map { $0.formatted(.currency(code: "USD").precision(.fractionLength(digits))) } ?? "—"
    }

    private func cost(_ miles: Double, at rate: Double) -> Double? {
        StateElectricity.cost(miles: miles, milesPerKWh: milesPerKWh, dollarsPerKWh: rate)
    }

    // MARK: - Hero

    private var hero: some View {
        let cents = mine?.centsPerKWh ?? StateElectricity.usAverageCents
        let rate = cents / 100
        return ZStack(alignment: .topLeading) {
            RoadScenery(palette: .dusk, horizon: 0.6, roadHeight: 34, seed: 12)
            LinearGradient(colors: [.black.opacity(0.5), .black.opacity(0.2)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                Text(mine?.name ?? "U.S. average").font(.headline)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(cents.formatted(.number.precision(.fractionLength(1))))¢")
                        .font(.roadFigure(52))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text("per kWh").font(.subheadline.weight(.semibold))
                }
                if mine != nil { Text(comparison(cents)).font(.footnote.weight(.medium)) }
                Spacer()
                HStack(spacing: 24) {
                    figure(dollars(cost(100, at: rate)), "per 100 miles")
                    figure(dollars(cost(milesPerYear, at: rate), digits: 0), "a year")
                }
            }
            .padding(18)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .frame(height: 250)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .clipShape(RoundedRectangle(cornerRadius: theme.corner + 6, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.title2.bold()).monospacedDigit()
            Text(label).font(.caption.weight(.medium))
        }
    }

    private func comparison(_ cents: Double) -> String {
        let share = cents / StateElectricity.usAverageCents - 1
        guard abs(share) >= 0.005 else { return "About the U.S. average" }
        return "\(abs(share).formatted(.percent.precision(.fractionLength(0)))) \(share > 0 ? "above" : "below") the U.S. average"
    }

    // MARK: - Rows

    private func yourRate(_ state: StateElectricityPrice) -> some View {
        Section {
            LabeledContent("Your home price in Settings", value: "\(dollars(homeRate, digits: 3))/kWh")
            LabeledContent("\(state.name) average", value: "\(dollars(state.dollarsPerKWh, digits: 3))/kWh")
            Button {
                homeRate = state.dollarsPerKWh
                missingCostRate = state.dollarsPerKWh
            } label: {
                Label(usesStatePrice ? "Using the State Average" : "Use the State Average",
                      systemImage: usesStatePrice ? "checkmark" : "bolt.fill")
            }
            .disabled(usesStatePrice)
        } footer: {
            Text("Sets your home price in Settings and in Missing Cost Assistant. Charges you already saved don't change.")
        }
        .monospacedDigit()
        .listRowBackground(theme.cardBackground)
    }

    private func stateRow(_ state: StateElectricityPrice) -> some View {
        Button { stateCode = state.code } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text("\(dollars(cost(100, at: state.dollarsPerKWh))) per 100 miles").font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(state.centsPerKWh.formatted(.number.precision(.fractionLength(2))))¢").font(.subheadline).foregroundStyle(.primary)
                if state.code == stateCode { Image(systemName: "checkmark").foregroundStyle(theme.accent).accessibilityHidden(true) }
            }
            .monospacedDigit()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(state.code == stateCode ? .isSelected : [])
    }
}
