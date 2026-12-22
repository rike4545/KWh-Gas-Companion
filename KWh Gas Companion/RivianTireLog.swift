//
//  RivianTireLog.swift
//  KWh Gas Companion
//
//  Compare efficiency across tire sets from your own odometer and energy
//  numbers. Everything is entered by the owner and stored on the device.
//

import Foundation
import SwiftUI
import Combine

// MARK: - Local storage helper

/// Tiny JSON-in-UserDefaults helper shared by the Rivian owner tools.
enum RivianLocalStorage {
    static func load<T: Decodable>(_ type: T.Type, key: String, from defaults: UserDefaults) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    static func save<T: Encodable>(_ value: T, key: String, to defaults: UserDefaults) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }
}

// MARK: - Model

struct RivianTireSet: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var size: String
    /// Odometer when this set was mounted.
    var startOdometer: Double
    /// Latest odometer reading while this set is on the vehicle.
    var currentOdometer: Double
    /// Energy used over those miles, in kWh (from your charge log or the vehicle).
    var kWhUsed: Double
    var notes: String = ""

    var miles: Double { max(0, currentOdometer - startOdometer) }

    var milesPerKWh: Double? {
        guard kWhUsed > 0, miles > 0 else { return nil }
        return miles / kWhUsed
    }
}

enum RivianTireStats {
    /// Sets with fewer miles than this are too noisy to rank.
    static let minimumMiles: Double = 100

    /// Sets with enough data, most efficient first.
    static func ranked(_ sets: [RivianTireSet]) -> [RivianTireSet] {
        sets
            .filter { $0.miles >= minimumMiles && $0.milesPerKWh != nil }
            .sorted { ($0.milesPerKWh ?? 0) > ($1.milesPerKWh ?? 0) }
    }

    /// How much better (+) or worse (-) `value` is than `best`, as a percentage of `best`.
    static func percentVersusBest(best: Double, value: Double) -> Double {
        guard best > 0 else { return 0 }
        return (value - best) / best * 100
    }
}

// MARK: - Store

@MainActor
final class RivianTireLogStore: ObservableObject {
    @Published private(set) var sets: [RivianTireSet] = []

    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults = .standard, key: String = "rivian.tireLog.v1") {
        self.defaults = defaults
        self.key = key
        self.sets = RivianLocalStorage.load([RivianTireSet].self, key: key, from: defaults) ?? []
    }

    func upsert(_ set: RivianTireSet) {
        if let index = sets.firstIndex(where: { $0.id == set.id }) {
            sets[index] = set
        } else {
            sets.append(set)
        }
        persist()
    }

    func delete(ids: [UUID]) {
        sets.removeAll { ids.contains($0.id) }
        persist()
    }

    private func persist() {
        RivianLocalStorage.save(sets, key: key, to: defaults)
    }
}

// MARK: - Views

struct RivianTireLogView: View {
    @StateObject private var store = RivianTireLogStore()
    @State private var editing: RivianTireSet?

    private var ranked: [RivianTireSet] { RivianTireStats.ranked(store.sets) }
    private var unranked: [RivianTireSet] {
        let rankedIDs = Set(ranked.map(\.id))
        return store.sets.filter { !rankedIDs.contains($0.id) }
    }

    var body: some View {
        List {
            if store.sets.isEmpty {
                Section {
                    Text("Add each tire set you run, with its odometer range and the energy you used. You'll see which set gets the most miles per kWh.")
                        .foregroundStyle(.secondary)
                }
            }

            if !ranked.isEmpty {
                Section {
                    ForEach(ranked) { set in
                        row(set, best: ranked.first?.milesPerKWh)
                    }
                    .onDelete { offsets in
                        store.delete(ids: offsets.map { ranked[$0].id })
                    }
                } header: {
                    Text("Most efficient first")
                } footer: {
                    Text("Ranked once a set has at least \(Int(RivianTireStats.minimumMiles)) miles and energy recorded. Weather, load and driving style affect the result.")
                }
            }

            if !unranked.isEmpty {
                Section {
                    ForEach(unranked) { set in
                        row(set, best: nil)
                    }
                    .onDelete { offsets in
                        store.delete(ids: offsets.map { unranked[$0].id })
                    }
                } header: {
                    Text("Not enough data yet")
                }
            }
        }
        .navigationTitle("Tire Efficiency Log")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    editing = RivianTireSet(name: "", size: "", startOdometer: 0, currentOdometer: 0, kWhUsed: 0)
                } label: {
                    Label("Add tire set", systemImage: "plus")
                }
            }
        }
        .sheet(item: $editing) { set in
            RivianTireSetEditor(initial: set) { saved in
                store.upsert(saved)
            }
        }
    }

    @ViewBuilder
    private func row(_ set: RivianTireSet, best: Double?) -> some View {
        Button {
            editing = set
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(set.name.isEmpty ? "Untitled set" : set.name)
                        .font(.headline)
                    Spacer()
                    if let value = set.milesPerKWh {
                        Text(String(format: "%.2f mi/kWh", value))
                            .font(.headline)
                            .monospacedDigit()
                    }
                }
                Text(detailLine(for: set))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let best, let value = set.milesPerKWh, value < best {
                    let diff = RivianTireStats.percentVersusBest(best: best, value: value)
                    Text(String(format: "%.1f%% vs best set", diff))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private func detailLine(for set: RivianTireSet) -> String {
        var parts: [String] = []
        if !set.size.isEmpty { parts.append(set.size) }
        parts.append(String(format: "%.0f mi", set.miles))
        if set.kWhUsed > 0 { parts.append(String(format: "%.0f kWh", set.kWhUsed)) }
        return parts.joined(separator: " · ")
    }
}

private struct RivianTireSetEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: RivianTireSet
    private let onSave: (RivianTireSet) -> Void

    init(initial: RivianTireSet, onSave: @escaping (RivianTireSet) -> Void) {
        _draft = State(initialValue: initial)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Tires") {
                    TextField("Name (for example, Winter set)", text: $draft.name)
                    TextField("Size (for example, 275/65R18)", text: $draft.size)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.characters)
                }
                Section {
                    TextField("Odometer when mounted", value: $draft.startOdometer, format: .number)
                        .keyboardType(.decimalPad)
                    TextField("Odometer now", value: $draft.currentOdometer, format: .number)
                        .keyboardType(.decimalPad)
                    TextField("Energy used (kWh)", value: $draft.kWhUsed, format: .number)
                        .keyboardType(.decimalPad)
                } header: {
                    Text("Miles and energy")
                } footer: {
                    Text("Use the same period for miles and energy, for example the kWh from your charge log since you mounted this set.")
                }
                Section("Notes") {
                    TextField("Optional", text: $draft.notes, axis: .vertical)
                }
            }
            .navigationTitle(draft.name.isEmpty ? "Tire set" : draft.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(draft)
                        dismiss()
                    }
                    .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
