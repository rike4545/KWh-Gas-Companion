//
//  ServiceBookView.swift
//  KWh Gas Companion
//
//  What service is next, and a service history to hand over when you sell.
//  Uses the same records as Tire & Maintenance Tracker and DIY Service Vault.
//

import SwiftUI
import UIKit

@MainActor
struct ServiceBookView: View {
    @EnvironmentObject private var entriesStore: EntriesStore
    @EnvironmentObject private var profileStore: ProfileStore
    @StateObject private var store = MaintenanceStore()
    @StateObject private var vault = DIYServiceVaultStore()
    @Environment(\.appThemeBox) private var themeBox

    @AppStorage("defaultCurrencyCode") private var currency = Locale.current.currency?.identifier ?? "USD"
    /// 0 until someone types one. The log's own reading is used when it is higher.
    @AppStorage("serviceBook.typedOdometer") private var typedOdometer: Double = 0

    @State private var showAdd = false
    @State private var finishing: ServiceDue?
    @State private var file: RecapFile?

    private var theme: any AppThemeSpec { themeBox.base }
    private var odometer: Double? {
        let logged = LatestOdometer.miles(entries: entriesStore.entries, vehicle: profileStore.selectedVehicle)
        return [logged, typedOdometer > 0 ? typedOdometer : nil].compactMap { $0 }.max()
    }
    private var plan: [ServiceDue] { ServiceDue.plan(records: store.items, odometer: odometer) }

    var body: some View {
        let plan = plan
        ScrollView {
            VStack(spacing: 14) {
                hero(plan.first)
                odometerCard
                if plan.count > 1 {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Other reminders").font(.headline)
                        ForEach(plan.dropFirst()) { due in
                            reminderRow(due)
                            if due.id != plan.last?.id { Divider() }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .themedCard()
                }
                history
            }
            .padding(16)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .background(Rectangle().fill(theme.screenBackground).ignoresSafeArea())
        .navigationTitle("Service")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: { Label("Log a service", systemImage: "plus") }
            }
        }
        .onAppear { store.load(); vault.load() }
        .sheet(isPresented: $showAdd) {
            MaintenanceEditorView(mileage: odometer ?? 0) { store.items.insert($0, at: 0) }
        }
        .sheet(item: $finishing) { due in
            MaintenanceEditorView(mileage: odometer ?? 0, repeating: due.record) { store.items.insert($0, at: 0) }
        }
        .sheet(item: $file) { ShareSheet(items: [$0.url]) }
    }

    // MARK: - Hero

    private func hero(_ due: ServiceDue?) -> some View {
        ZStack(alignment: .topLeading) {
            RoadScenery(palette: due?.level == .overdue ? .desert : .day, horizon: 0.58, roadHeight: 48, bottomInset: 0, seed: 6)
            LinearGradient(colors: [.black.opacity(0.5), .black.opacity(0.15)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                if let due {
                    HStack {
                        Text(due.record.title).font(.headline)
                        badge(due.level)
                    }
                    let big = headline(due)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(big.0).font(.roadFigure(58)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                        Text(big.1).font(.subheadline.weight(.semibold))
                    }
                    Spacer()
                    ProgressView(value: due.used)
                        .tint(due.level == .later ? Color(hex: "#B8F04A") : Color(hex: "#FFB347"))
                        .accessibilityLabel("Time or distance used")
                    Text("Last done \(due.record.date.formatted(date: .abbreviated, time: .omitted)) at \(Int(due.record.mileage).formatted()) mi")
                        .font(.caption.weight(.medium))
                    Button { finishing = due } label: {
                        Label("Mark as Done", systemImage: "checkmark")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .foregroundStyle(.black)
                            .background(Capsule().fill(.white))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)
                } else {
                    Text("Nothing due").font(.roadFigure(36)).minimumScaleFactor(0.6).lineLimit(1)
                    Text("Log a service with a reminder by miles, months or both, and what's next shows here.")
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Button { showAdd = true } label: {
                        Label("Log a Service", systemImage: "plus")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .foregroundStyle(.black)
                            .background(Capsule().fill(.white))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(18)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .frame(height: 320)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .clipShape(RoundedRectangle(cornerRadius: theme.corner + 6, style: .continuous))
    }

    /// Whichever runs out first leads, by how much of it is used.
    private func headline(_ due: ServiceDue) -> (String, String) {
        let byMiles = due.milesLeft.map { 1 - $0 / max(due.record.reminderMiles, 1) } ?? -1
        if let miles = due.milesLeft, byMiles >= due.used - 0.001 || due.daysLeft == nil || (miles <= 0) {
            return (Int(abs(miles)).formatted(), miles > 0 ? "mi left" : "mi over")
        }
        let days = due.daysLeft ?? 0
        return (abs(days).formatted(), days > 0 ? "day\(days == 1 ? "" : "s") left" : days == 0 ? "due today" : "day\(days == -1 ? "" : "s") over")
    }

    private func badge(_ level: ServiceDue.Level) -> some View {
        let text = level == .overdue ? "Overdue" : level == .soon ? "Soon" : "On track"
        return Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(.black)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(level == .overdue ? Color(hex: "#FF8A7A") : level == .soon ? Color(hex: "#FFC870") : Color(hex: "#B8F04A")))
    }

    // MARK: - Cards

    private var odometerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Odometer").font(.headline)
                Spacer()
                TextField("Miles", value: $typedOdometer, format: .number.precision(.fractionLength(0)))
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .font(.headline)
                    .monospacedDigit()
                    .frame(width: 110)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.07)))
            }
            Text(odometer.map { "Counting from \(Int($0).formatted()) miles, the highest of what you type and what your charges show." }
                 ?? "Type your mileage to get reminders by distance.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .themedCard()
    }

    private func reminderRow(_ due: ServiceDue) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(due.record.title).font(.subheadline.weight(.semibold))
                Text(reminderText(due)).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Done") { finishing = due }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel("Mark \(due.record.title) as done")
        }
    }

    private func reminderText(_ due: ServiceDue) -> String {
        var parts: [String] = []
        if let miles = due.milesLeft { parts.append(miles > 0 ? "in \(Int(miles).formatted()) mi" : "\(Int(-miles).formatted()) mi over") }
        if let date = due.dueDate { parts.append("by \(date.formatted(date: .abbreviated, time: .omitted))") }
        return parts.joined(separator: " or ")
    }

    private var history: some View {
        let items = ServiceHistoryItem.all(records: store.items, vault: vault.items, entries: entriesStore.entries)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Service history").font(.headline)
                Spacer()
                if !items.isEmpty {
                    Button { export(items) } label: { Label("PDF", systemImage: "square.and.arrow.up") }
                        .font(.subheadline.weight(.semibold))
                        .accessibilityLabel("Share service history as a PDF")
                }
            }
            if items.isEmpty {
                Text("Nothing logged yet.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(items.prefix(20)) { item in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).font(.subheadline.weight(.semibold))
                        Text(item.subtitle).font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if item.cost > 0 { Text(item.cost, format: .currency(code: currency)).font(.subheadline).monospacedDigit() }
                }
                .accessibilityElement(children: .combine)
            }
            if items.count > 20 {
                Text("\(items.count - 20) more in the PDF.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private func export(_ items: [ServiceHistoryItem]) {
        let data = ServiceHistoryPDF.make(items: items, vehicle: profileStore.selectedVehicle, odometer: odometer, currency: currency)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Service History.pdf")
        do {
            try data.write(to: url, options: .atomic)
            file = RecapFile(url: url)
        } catch {
            file = nil
        }
    }
}

// MARK: - History

struct ServiceHistoryItem: Identifiable, Equatable {
    var id: UUID
    var date: Date
    var title: String
    var mileage: Double?
    var cost: Double
    var notes: String
    var parts: [String]

    var subtitle: String {
        var text = date.formatted(date: .abbreviated, time: .omitted)
        if let mileage, mileage > 0 { text += " · \(Int(mileage).formatted()) mi" }
        return text
    }

    /// Records, home jobs and service expenses in one list, newest first.
    static func all(records: [MaintenanceRecord], vault: [DIYServiceEntry], entries: [ExpenseEntry]) -> [ServiceHistoryItem] {
        var items = records.map {
            ServiceHistoryItem(id: $0.id, date: $0.date, title: $0.title, mileage: $0.mileage, cost: $0.cost, notes: $0.notes, parts: [])
        } + vault.map {
            ServiceHistoryItem(id: $0.id, date: $0.date, title: $0.title, mileage: nil, cost: $0.cost, notes: $0.notes, parts: $0.partNumbers)
        }
        for entry in entries where CostGroup.group(for: entry) == .service {
            let isRepeat = items.contains { abs($0.cost - entry.amount) < 0.01 && abs($0.date.timeIntervalSince(entry.date)) < 4 * 86_400 }
            if !isRepeat {
                items.append(ServiceHistoryItem(id: entry.id, date: entry.date, title: entry.location ?? entry.category,
                                                mileage: entry.odometer, cost: entry.amount, notes: entry.notes ?? "", parts: []))
            }
        }
        return items.sorted { $0.date > $1.date }
    }
}

enum ServiceHistoryPDF {
    /// A US Letter service history for a buyer.
    static func make(items: [ServiceHistoryItem], vehicle: VehicleProfile?, odometer: Double?, currency: String) -> Data {
        let page = CGRect(x: 0, y: 0, width: 612, height: 792)
        let margin: CGFloat = 48, width = page.width - 96
        return UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            var y = margin
            func draw(_ text: String, _ font: UIFont, _ color: UIColor = .black, gap: CGFloat = 4) {
                let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
                let height = ceil(string.boundingRect(with: CGSize(width: width, height: 2_000), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height)
                if y + height > page.height - margin { context.beginPage(); y = margin }
                string.draw(with: CGRect(x: margin, y: y, width: width, height: height), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
                y += height + gap
            }
            context.beginPage()
            draw("Service History", .boldSystemFont(ofSize: 24))
            if let vehicle {
                let name = [vehicle.year.map(String.init), vehicle.make, vehicle.model, vehicle.trim].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
                draw(name.isEmpty ? vehicle.displayName : name, .systemFont(ofSize: 14, weight: .semibold))
                if !vehicle.vin.isEmpty { draw("VIN \(vehicle.vin)", .systemFont(ofSize: 11), .darkGray) }
            }
            if let odometer { draw("Odometer \(Int(odometer).formatted()) mi", .systemFont(ofSize: 11), .darkGray) }
            let total = items.reduce(0) { $0 + $1.cost }
            draw("\(items.count) record\(items.count == 1 ? "" : "s"), \(total.formatted(.currency(code: currency))) in all. Kept by the owner in My EV Companion.",
                 .systemFont(ofSize: 11), .darkGray, gap: 16)
            for item in items {
                if y > page.height - margin - 50 { context.beginPage(); y = margin }
                UIColor.lightGray.setFill()
                context.fill(CGRect(x: margin, y: y, width: width, height: 0.5))
                y += 8
                draw(item.title, .systemFont(ofSize: 13, weight: .semibold), gap: 2)
                draw(item.subtitle + (item.cost > 0 ? " · \(item.cost.formatted(.currency(code: currency)))" : ""), .systemFont(ofSize: 11), .darkGray)
                if !item.parts.isEmpty { draw("Parts: \(item.parts.joined(separator: ", "))", .systemFont(ofSize: 11)) }
                if !item.notes.isEmpty { draw(item.notes, .systemFont(ofSize: 11)) }
                y += 6
            }
        }
    }
}
