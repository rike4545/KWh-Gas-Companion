//
//  RoadDashboardHero.swift
//  KWh Gas Companion
//
//  The dashboard's landscape: your car on the road, with the line above it drawn
//  from your last charges. Drag along the road to compare them.
//

import SwiftUI

struct RoadDashboardHero: View {
    let vehicle: VehicleProfile?
    let status: String
    let batteryPercent: Int?
    let chart: RoadChart
    let currency: String
    var cornerRadius: CGFloat = 22

    @State private var selected: Int?
    @State private var palette = RoadPalette.now()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var uiSettings: AppUISettings
    @ScaledMetric(relativeTo: .largeTitle) private var figureSize: CGFloat = 60

    private let lime = Color(hex: "#B8F04A")
    private let sideInset: CGFloat = 62

    private var index: Int? {
        guard !chart.points.isEmpty else { return nil }
        return min(selected ?? chart.points.count - 1, chart.points.count - 1)
    }
    private var point: RoadChargePoint? { index.map { chart.points[$0] } }
    private var moves: Bool { !reduceMotion && uiSettings.motion != .none }
    private var travel: Double {
        guard let index, chart.points.count > 1 else { return 0 }
        return Double(index) / Double(chart.points.count - 1) * 0.9
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                RoadScenery(palette: palette, horizon: 0.56, roadHeight: 56, bottomInset: 0, seed: 4, travel: travel)
                LinearGradient(colors: [.black.opacity(0.42), .black.opacity(0.12), .clear], startPoint: .top, endPoint: .center)

                if chart.points.count > 1 { line(in: geo.size) }

                RoadCar(vehicle: vehicle, width: 150)
                    .position(x: carX(geo.size.width), y: geo.size.height - 52)

                header
                    .padding(16)

                if let point { caption(point).padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading) }
            }
            .animation(moves ? .spring(duration: 0.45) : nil, value: index)
            .contentShape(Rectangle())
            .simultaneousGesture(drag(width: geo.size.width))
        }
        .frame(height: 356)
        // The picture has a fixed height. Larger text would cover the chart.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .sensoryFeedback(.selection, trigger: selected) { _, _ in uiSettings.haptics != .off }
        .onChange(of: scenePhase) { _, phase in if phase == .active { palette = .now() } }
        .onChange(of: chart) { _, _ in selected = nil }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityValue(point.map(spokenValue) ?? "")
        .accessibilityAdjustableAction { direction in
            guard let index else { return }
            switch direction {
            case .increment: selected = min(index + 1, chart.points.count - 1)
            case .decrement: selected = max(index - 1, 0)
            @unknown default: break
            }
        }
    }

    // MARK: - Words and figures

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                Text(vehicle?.displayName ?? "My EV Companion").font(.title3.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 8)
                if vehicle != nil, let batteryPercent, batteryPercent > 0 { TeslaBatteryPill(percent: batteryPercent) }
            }
            Text(status).font(.footnote.weight(.medium)).opacity(0.9).lineLimit(1)

            if let point, let index {
                Text(title(index)).font(.footnote.weight(.semibold)).padding(.top, 12)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(figure(chart.value(point)))
                        .font(.roadFigure(min(figureSize, 76)))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .contentTransition(moves ? .numericText() : .identity)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(unit).fontWeight(.semibold)
                        if chart.points.count > 1, let average = chart.average {
                            Text("avg \(figure(average))").opacity(0.9)
                        }
                    }
                    .font(.footnote)
                    .monospacedDigit()
                }
            } else {
                Text(vehicle == nil ? "Add a vehicle" : "Ready to roll").font(.roadFigure(30)).padding(.top, 14)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text("Log a charge and your road starts here.").font(.subheadline)
            }
        }
    }

    private func title(_ index: Int) -> String {
        index == chart.points.count - 1 ? "Latest charge" : chart.points[index].date.formatted(.dateTime.month(.abbreviated).day())
    }

    private var unit: String {
        switch chart.metric {
        case .efficiency: return "mi/kWh"
        case .price:      return "per kWh"
        case .energy:     return "kWh"
        }
    }

    private func figure(_ value: Double) -> String {
        switch chart.metric {
        case .efficiency: return value.formatted(.number.precision(.fractionLength(1)))
        case .price:      return value.formatted(.currency(code: currency).precision(.fractionLength(2)))
        case .energy:     return value.formatted(.number.precision(.fractionLength(1)))
        }
    }

    private func caption(_ point: RoadChargePoint) -> some View {
        var parts = ["\(point.kWh.formatted(.number.precision(.fractionLength(0...1)))) kWh"]
        if let cost = point.cost { parts.append(cost.formatted(.currency(code: currency))) }
        if let site = point.site { parts.append(site) }
        return Text(parts.joined(separator: " · "))
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(.black.opacity(0.5)))
    }

    private var spoken: String {
        "\(vehicle?.displayName ?? "My EV Companion"). \(status)\(batteryPercent.map { ". Battery \($0) percent" } ?? "")"
    }

    private func spokenValue(_ point: RoadChargePoint) -> String {
        "\(point.date.formatted(date: .abbreviated, time: .omitted)), \(figure(chart.value(point))) \(unit), \(point.kWh.formatted(.number.precision(.fractionLength(0)))) kilowatt hours"
    }

    // MARK: - Chart

    private func x(_ i: Int, _ width: CGFloat) -> CGFloat {
        guard chart.points.count > 1 else { return width * 0.6 }
        return sideInset + (width - sideInset * 2) * (CGFloat(i) / CGFloat(chart.points.count - 1))
    }

    private func carX(_ width: CGFloat) -> CGFloat {
        guard let index else { return width * 0.62 }
        return min(max(x(index, width), 78), width - 78)
    }

    private func line(in size: CGSize) -> some View {
        let top = size.height * 0.50, bottom = size.height * 0.68
        let spots = chart.points.indices.map { i in
            CGPoint(x: x(i, size.width), y: bottom - (bottom - top) * CGFloat(chart.height(i)))
        }
        return ZStack {
            Path { path in path.addLines(spots) }
                .stroke(.white, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .shadow(color: .black.opacity(0.45), radius: 3, y: 1)
            if let index {
                Path { path in
                    path.move(to: spots[index])
                    path.addLine(to: CGPoint(x: spots[index].x, y: size.height - 84))
                }
                .stroke(.white.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [3, 4]))
            }
            ForEach(spots.indices, id: \.self) { i in
                Circle()
                    .fill(i == index ? lime : .white)
                    .frame(width: i == index ? 15 : 7, height: i == index ? 15 : 7)
                    .overlay { if i == index { Circle().strokeBorder(.white, lineWidth: 2.5) } }
                    .position(spots[i])
            }
            if let best = chart.bestIndex {
                HStack(spacing: 4) {
                    Image(systemName: "flag.fill")
                    Text("Best \(figure(chart.value(chart.points[best])))")
                }
                .font(.caption2.weight(.bold))
                .foregroundStyle(.black)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(Capsule().fill(lime))
                .fixedSize()
                .position(x: min(max(spots[best].x, 52), size.width - 52), y: spots[best].y + (chart.metric == .price ? 20 : -20))
            }
        }
    }

    private func drag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                // Up and down belongs to the scroll view.
                guard chart.points.count > 1, abs(value.translation.width) > abs(value.translation.height) else { return }
                let share = (value.location.x - sideInset) / max(1, width - sideInset * 2)
                let next = Int((share * CGFloat(chart.points.count - 1)).rounded())
                selected = min(max(next, 0), chart.points.count - 1)
            }
    }
}
