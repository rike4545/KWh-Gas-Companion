//
//  MonthlyCostsView.swift
//  KWh Gas Companion
//
//  What the car costs month by month, per month and per mile.
//

import SwiftUI

extension CostGroup {
    var tint: Color {
        switch self {
        case .charging: return Color(hex: "#B8F04A")
        case .service:  return Color(hex: "#FF9A62")
        case .payments: return Color(hex: "#7FC8FF")
        case .other:    return Color(hex: "#D5DCE6")
        }
    }
}

@MainActor
struct MonthlyCostsView: View {
    @EnvironmentObject private var entriesStore: EntriesStore
    @EnvironmentObject private var profileStore: ProfileStore
    @StateObject private var serviceStore = MaintenanceStore()
    @Environment(\.appThemeBox) private var themeBox

    @AppStorage("defaultCurrencyCode") private var currency = Locale.current.currency?.identifier ?? "USD"
    @AppStorage("costs.monthCount") private var monthCount = 6
    @State private var report = CostReport(months: [])
    @State private var selected: Date?

    private var theme: any AppThemeSpec { themeBox.base }
    private var month: CostMonth? { report.months.first { $0.start == selected } }
    private var totals: [CostGroup: Double] { month?.totals ?? report.totals }
    private var total: Double { month?.total ?? report.total }
    private var groups: [CostGroup] { CostGroup.allCases.filter { (totals[$0] ?? 0) > 0 }.sorted { (totals[$0] ?? 0) > (totals[$1] ?? 0) } }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                hero
                HStack(spacing: 12) {
                    tile("Per month", money(report.total / Double(max(1, report.months.count))),
                         "\(money(report.total)) ÷ \(report.months.count) months")
                    if let rate = report.costPerMile {
                        tile("Per mile", rate.formatted(.currency(code: currency).precision(.fractionLength(2...3))),
                             "All costs, \(Int(report.miles ?? 0).formatted()) mi")
                    } else {
                        tile("Per mile", "—", "Add odometer readings to your charges")
                    }
                }
                whereItWent
            }
            .padding(16)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .background(Rectangle().fill(theme.screenBackground).ignoresSafeArea())
        .navigationTitle("Costs")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Range", selection: $monthCount) {
                        Text("Last 3 months").tag(3)
                        Text("Last 6 months").tag(6)
                        Text("Last 12 months").tag(12)
                    }
                } label: {
                    Label("Last \(monthCount) months", systemImage: "calendar")
                }
            }
        }
        .onAppear { serviceStore.load(); reload() }
        .onChange(of: monthCount) { _, _ in reload() }
        .onChange(of: entriesStore.entries.count) { _, _ in reload() }
    }

    private func reload() {
        report = CostReport.make(entries: entriesStore.entries, service: serviceStore.items, months: monthCount)
        selected = nil
    }

    private func money(_ value: Double) -> String {
        value.formatted(.currency(code: currency).precision(.fractionLength(value >= 1_000 ? 0 : 2)))
    }

    // MARK: - Hero

    private var hero: some View {
        ZStack(alignment: .topLeading) {
            RoadScenery(palette: .forest, horizon: 0.5, roadHeight: 30, seed: 9)
            LinearGradient(colors: [.black.opacity(0.5), .black.opacity(0.28)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 2) {
                Text(month.map { $0.start.formatted(.dateTime.month(.wide).year()) } ?? "Last \(report.months.count) months")
                    .font(.subheadline.weight(.semibold))
                Text(money(total)).font(.roadFigure(44)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                Text(month == nil ? "Tap a month to see it alone" : "Tap it again for the whole range")
                    .font(.caption.weight(.medium)).opacity(0.9)
                bars.padding(.top, 14)
            }
            .padding(18)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .frame(height: 356)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .clipShape(RoundedRectangle(cornerRadius: theme.corner + 6, style: .continuous))
    }

    private var bars: some View {
        let most = max(report.months.map(\.total).max() ?? 1, 1)
        return GeometryReader { geo in
            HStack(alignment: .bottom, spacing: report.months.count > 6 ? 6 : 14) {
                ForEach(report.months) { item in
                    Button { selected = selected == item.start ? nil : item.start } label: {
                        VStack(spacing: 6) {
                            Spacer(minLength: 0)
                            battery(item, full: geo.size.height - 34, most: most)
                            Text(item.start.formatted(.dateTime.month(report.months.count > 6 ? .narrow : .abbreviated)))
                                .font(.caption.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .opacity(selected == nil || selected == item.start ? 1 : 0.45)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.start.formatted(.dateTime.month(.wide).year()))
                    .accessibilityValue(money(item.total))
                    .accessibilityAddTraits(selected == item.start ? .isSelected : [])
                }
            }
        }
    }

    /// A battery standing on end: the cell is the month's total, banded by what it went on.
    private func battery(_ item: CostMonth, full: CGFloat, most: Double) -> some View {
        VStack(spacing: 2) {
            if item.total > 0 { Capsule().fill(.white.opacity(0.85)).frame(width: 12, height: 4) }
            VStack(spacing: 1.5) {
                ForEach(CostGroup.allCases.reversed()) { group in
                    if let value = item.totals[group], value > 0 {
                        Rectangle().fill(group.tint).frame(height: max(2, full * CGFloat(value / most) - 1.5))
                    }
                }
            }
            .frame(maxWidth: 38)
            .frame(minHeight: 4)
            .background(.white.opacity(0.25))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(alignment: .leading) {
                Capsule().fill(.white.opacity(0.35)).frame(width: 3).padding(.vertical, 6).padding(.leading, 5)
            }
        }
    }

    // MARK: - Cards

    private func tile(_ label: String, _ value: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            Text(value).font(.title2.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(note).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
        .accessibilityElement(children: .combine)
    }

    private func bandWidth(_ group: CostGroup, in width: CGFloat) -> CGFloat {
        let gaps = CGFloat(groups.count - 1) * 3
        let share = CGFloat((totals[group] ?? 0) / max(total, 0.01))
        return max(3, (width - gaps) * share)
    }

    private var whereItWent: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Where it went").font(.headline)
            if groups.isEmpty {
                Text("No costs saved for this time. Log a charge or an expense and it shows up here.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                GeometryReader { geo in
                    HStack(spacing: 3) {
                        ForEach(groups) { group in
                            Rectangle().fill(group.tint)
                                .frame(width: bandWidth(group, in: geo.size.width))
                        }
                    }
                    .frame(width: geo.size.width, alignment: .leading)
                    .clipShape(Capsule())
                }
                .frame(height: 14)
                .accessibilityHidden(true)

                ForEach(groups) { group in
                    HStack(spacing: 12) {
                        Image(systemName: group.icon)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.black)
                            .frame(width: 34, height: 34)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(group.tint))
                            .accessibilityHidden(true)
                        Text(group.title).font(.subheadline.weight(.semibold))
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(money(totals[group] ?? 0)).font(.subheadline.weight(.semibold))
                            Text(((totals[group] ?? 0) / max(total, 0.01)).formatted(.percent.precision(.fractionLength(0))))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }
}
