//
//  RivianOrderTracker.swift
//  KWh Gas Companion
//
//  Track your own Rivian order from placed to delivered. Entered by hand and
//  kept on the device; there is no Rivian account link.
//

import Foundation
import SwiftUI
import Combine

// MARK: - Model

enum RivianModel: String, CaseIterable, Identifiable, Codable, Hashable {
    case r1t = "R1T"
    case r1s = "R1S"
    case r2 = "R2"
    case r3 = "R3"

    var id: String { rawValue }
    var title: String { rawValue }
}

enum RivianOrderStage: Int, CaseIterable, Identifiable, Codable, Hashable {
    case orderPlaced
    case inProduction
    case vinAssigned
    case inTransit
    case deliveryScheduled
    case delivered

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .orderPlaced:       return "Order placed"
        case .inProduction:      return "In production"
        case .vinAssigned:       return "VIN assigned"
        case .inTransit:         return "In transit"
        case .deliveryScheduled: return "Delivery scheduled"
        case .delivered:         return "Delivered"
        }
    }
}

struct RivianOrder: Identifiable, Codable, Hashable {
    var id = UUID()
    var model: RivianModel = .r2
    var trim: String = ""
    var orderDate: Date = Date()
    var vin: String = ""
    var stage: RivianOrderStage = .orderPlaced
    var deliveryDate: Date?
    var notes: String = ""

    /// VIN with spaces removed and letters upper-cased.
    var normalizedVIN: String {
        vin.filter { !$0.isWhitespace }.uppercased()
    }

    /// A VIN has 17 letters and digits and never uses I, O or Q.
    var hasValidVIN: Bool {
        let value = normalizedVIN
        guard value.count == 17 else { return false }
        let banned = Set("IOQ")
        return value.allSatisfy { ($0.isLetter || $0.isNumber) && $0.isASCII && !banned.contains($0) }
    }

    /// 0...1 position on the stage ladder.
    var progress: Double {
        let last = RivianOrderStage.allCases.count - 1
        guard last > 0 else { return 0 }
        return Double(stage.rawValue) / Double(last)
    }

    /// Whole days from `now` to the delivery date. Negative once the date has passed.
    /// Nil when delivered or when no date is set.
    func daysUntilDelivery(from now: Date = Date(), calendar: Calendar = .current) -> Int? {
        guard stage != .delivered, let deliveryDate else { return nil }
        let start = calendar.startOfDay(for: now)
        let end = calendar.startOfDay(for: deliveryDate)
        return calendar.dateComponents([.day], from: start, to: end).day
    }
}

// MARK: - Store

@MainActor
final class RivianOrderStore: ObservableObject {
    @Published private(set) var orders: [RivianOrder] = []

    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults = .standard, key: String = "rivian.orders.v1") {
        self.defaults = defaults
        self.key = key
        self.orders = RivianLocalStorage.load([RivianOrder].self, key: key, from: defaults) ?? []
    }

    func upsert(_ order: RivianOrder) {
        if let index = orders.firstIndex(where: { $0.id == order.id }) {
            orders[index] = order
        } else {
            orders.append(order)
        }
        persist()
    }

    func delete(ids: [UUID]) {
        orders.removeAll { ids.contains($0.id) }
        persist()
    }

    private func persist() {
        RivianLocalStorage.save(orders, key: key, to: defaults)
    }
}

// MARK: - Views

struct RivianOrderTrackerView: View {
    @StateObject private var store = RivianOrderStore()
    @State private var editing: RivianOrder?

    var body: some View {
        List {
            if store.orders.isEmpty {
                Section {
                    Text("Add your Rivian order and update its stage as it moves. Enter the VIN when you get it, and the delivery date once it is set.")
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                ForEach(store.orders) { order in
                    Button {
                        editing = order
                    } label: {
                        orderRow(order)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                }
                .onDelete { offsets in
                    store.delete(ids: offsets.map { store.orders[$0].id })
                }
            }
        }
        .navigationTitle("Rivian Order Tracker")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    editing = RivianOrder()
                } label: {
                    Label("Add order", systemImage: "plus")
                }
            }
        }
        .sheet(item: $editing) { order in
            RivianOrderEditor(initial: order) { saved in
                store.upsert(saved)
            }
        }
    }

    @ViewBuilder
    private func orderRow(_ order: RivianOrder) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(order.model.title) \(order.trim)".trimmingCharacters(in: .whitespaces))
                    .font(.headline)
                Spacer()
                Text(order.stage.title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: order.progress)
            if let days = order.daysUntilDelivery() {
                Text(countdownText(days))
                    .font(.subheadline)
            }
            if !order.normalizedVIN.isEmpty {
                Text(order.hasValidVIN ? order.normalizedVIN : "\(order.normalizedVIN) (check the VIN)")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private func countdownText(_ days: Int) -> String {
        switch days {
        case 0:  return "Delivery is today"
        case 1:  return "Delivery is tomorrow"
        case 2...: return "Delivery in \(days) days"
        case -1: return "Delivery date was yesterday"
        default: return "Delivery date was \(-days) days ago"
        }
    }
}

private struct RivianOrderEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: RivianOrder
    private let onSave: (RivianOrder) -> Void

    init(initial: RivianOrder, onSave: @escaping (RivianOrder) -> Void) {
        _draft = State(initialValue: initial)
        self.onSave = onSave
    }

    private var hasDeliveryDate: Binding<Bool> {
        Binding(
            get: { draft.deliveryDate != nil },
            set: { draft.deliveryDate = $0 ? (draft.deliveryDate ?? Date()) : nil }
        )
    }

    private var deliveryDate: Binding<Date> {
        Binding(
            get: { draft.deliveryDate ?? Date() },
            set: { draft.deliveryDate = $0 }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Vehicle") {
                    Picker("Model", selection: $draft.model) {
                        ForEach(RivianModel.allCases) { model in
                            Text(model.title).tag(model)
                        }
                    }
                    TextField("Trim (optional)", text: $draft.trim)
                    DatePicker("Order date", selection: $draft.orderDate, displayedComponents: .date)
                }
                Section {
                    TextField("VIN (optional)", text: $draft.vin)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.characters)
                    if !draft.normalizedVIN.isEmpty && !draft.hasValidVIN {
                        Text("A VIN has 17 letters and digits and never uses I, O or Q.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("VIN")
                }
                Section("Progress") {
                    Picker("Stage", selection: $draft.stage) {
                        ForEach(RivianOrderStage.allCases) { stage in
                            Text(stage.title).tag(stage)
                        }
                    }
                    Toggle("Delivery date set", isOn: hasDeliveryDate)
                    if draft.deliveryDate != nil {
                        DatePicker("Delivery date", selection: deliveryDate, displayedComponents: .date)
                    }
                }
                Section("Notes") {
                    TextField("Optional", text: $draft.notes, axis: .vertical)
                }
            }
            .navigationTitle("Rivian order")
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
                }
            }
        }
    }
}
