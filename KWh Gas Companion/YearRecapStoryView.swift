//
//  YearRecapStoryView.swift
//  KWh Gas Companion
//
//  The full-screen recap: one card at a time, each with a picture to share.
//

import SwiftUI

// MARK: - Cards

enum RecapCard: String, Identifiable, Hashable {
    case intro, first, energy, places, stops, guess, months, miles, gas, status, timeMachine, summary

    var id: String { rawValue }

    /// Only the cards this year has something to say on.
    static func cards(for recap: YearRecap, pastYears: [YearRecap]) -> [RecapCard] {
        var cards: [RecapCard] = [.intro, .first, .energy, .places]
        if recap.topSites.count >= 2 { cards.append(.stops) }
        if recap.activeMonths.count >= 3 { cards.append(.guess) }
        if recap.activeMonths.count >= 2 { cards.append(.months) }
        if recap.miles != nil { cards.append(.miles) }
        if recap.gas != nil { cards.append(.gas) }
        cards.append(.status)
        if !pastYears.isEmpty { cards.append(.timeMachine) }
        return cards + [.summary]
    }

    var palette: RoadPalette {
        switch self {
        case .intro, .gas:              return .dawn
        case .first, .miles:            return .day
        case .energy, .timeMachine:     return .night
        case .places, .months:          return .forest
        case .stops, .status:           return .dusk
        case .guess, .summary:          return .desert
        }
    }
}

struct RecapStyle {
    var currency: String
    var isSample: Bool
    var vehicle: VehicleProfile?

    func money(_ value: Double, digits: Int = 2) -> String {
        value.formatted(.currency(code: currency).precision(.fractionLength(digits)))
    }
    /// Cents matter in small totals and only clutter large ones.
    func total(_ value: Double) -> String { money(value, digits: abs(value) >= 1_000 ? 0 : 2) }
    func number(_ value: Double, _ digits: Int = 0) -> String {
        value.formatted(.number.precision(.fractionLength(digits)))
    }
    func percent(_ value: Double) -> String { value.formatted(.percent.precision(.fractionLength(0))) }
    func month(_ number: Int, short: Bool = false) -> String {
        let names = (short ? Calendar.current.shortMonthSymbols : Calendar.current.monthSymbols)
        return names.indices.contains(number - 1) ? names[number - 1] : "\(number)"
    }
}

extension RecapSource {
    var tint: Color {
        switch self {
        case .home:         return Color(hex: "#B8F04A")
        case .work:         return Color(hex: "#5AD7FF")
        case .supercharger: return Color(hex: "#FF6B5E")
        case .fast:         return Color(hex: "#FFC247")
        case .other:        return Color(hex: "#D5DCE6")
        }
    }
}

// MARK: - One card

struct RecapCardView: View {
    let card: RecapCard
    let recap: YearRecap
    let pastYears: [YearRecap]
    let style: RecapStyle
    /// Counts up as the card plays. Shared pictures use 1.
    var travel: Double = 1
    var guess: Int? = nil
    var onGuess: ((Int) -> Void)? = nil

    private let lime = Color(hex: "#B8F04A")

    var body: some View {
        ZStack(alignment: .bottom) {
            RoadScenery(palette: card.palette, horizon: 0.74, roadHeight: 62, bottomInset: 26,
                        seed: recap.year + card.rawValue.count, travel: travel)
            // Keeps the words readable over every sky.
            LinearGradient(colors: [.black.opacity(0.46), .black.opacity(0.30), .clear], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)

            RoadCar(vehicle: style.vehicle, width: 176)
                .padding(.bottom, 44)
                .offset(x: -46 + CGFloat(min(travel, 1)) * 60)

            VStack(alignment: .leading, spacing: 14) {
                content
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 24)
            .padding(.top, 92)
            .padding(.bottom, 158)

            footer
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Image(systemName: "bolt.fill")
            Text("My EV Companion")
            Spacer()
            if style.isSample {
                Text("SAMPLE").padding(.horizontal, 8).padding(.vertical, 2).background(Capsule().fill(.white.opacity(0.25)))
            } else {
                Text("\(String(recap.year)) Recap")
            }
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        switch card {
        case .intro:       intro
        case .first:       first
        case .energy:      energy
        case .places:      places
        case .stops:       stops
        case .guess:       guessing
        case .months:      months
        case .miles:       miles
        case .gas:         gas
        case .status:      status
        case .timeMachine: timeMachine
        case .summary:     summary
        }
    }

    @ViewBuilder
    private var intro: some View {
        kicker("Your year on the road")
        figure(String(recap.year), size: 84)
        line("You plugged in \(recap.charges) time\(recap.charges == 1 ? "" : "s"). Here's where it took you.")
    }

    @ViewBuilder
    private var first: some View {
        kicker("It started with one plug")
        figure(recap.first.date.formatted(.dateTime.month(.abbreviated).day()), size: 62)
        line("Your first charge of \(String(recap.year)): \(style.number(recap.first.kWh, 1)) kWh\(recap.first.site.map { " at \($0)" } ?? "").")
        pill("Biggest of the year: \(style.number(recap.biggest.kWh, 1)) kWh on \(recap.biggest.date.formatted(.dateTime.month(.abbreviated).day()))", "trophy.fill")
    }

    @ViewBuilder
    private var energy: some View {
        kicker("You charged")
        figure(style.number(recap.kWh), unit: "kWh")
        line("across \(recap.charges) charges, for \(style.total(recap.cost)).")
        if let rate = recap.costPerKWh {
            stat("Average price", "\(style.money(rate, digits: 3)) per kWh")
        }
        if let battery = style.vehicle?.batteryCapacityKWh, battery > 0 {
            stat("That's the same as", "\(style.number(recap.kWh / battery)) full batteries")
        }
        missingCostNote
    }

    @ViewBuilder
    private var places: some View {
        kicker("Where your energy came from")
        if let top = recap.sources.first {
            figure(style.percent(top.share), size: 72)
            line("came from \(top.source == .home ? "home" : top.source == .work ? "work" : top.source.title).")
        }
        RecapShareBar(sources: recap.sources)
        VStack(spacing: 9) {
            ForEach(recap.sources) { total in
                HStack(spacing: 10) {
                    Image(systemName: total.source.icon).frame(width: 22).foregroundStyle(total.source.tint)
                    Text(total.source.title).fontWeight(.semibold)
                    Spacer()
                    Text("\(style.number(total.kWh)) kWh").monospacedDigit()
                    Text(style.total(total.cost)).monospacedDigit().frame(width: 84, alignment: .trailing)
                }
                .font(.subheadline)
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder
    private var stops: some View {
        kicker("Your top stops")
        VStack(spacing: 10) {
            ForEach(Array(recap.topSites.enumerated()), id: \.element.id) { index, site in
                HStack(spacing: 14) {
                    Text("\(index + 1)").font(.roadFigure(index == 0 ? 34 : 22)).frame(width: 40)
                        .foregroundStyle(index == 0 ? lime : .white)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(site.name).font(index == 0 ? .title3.bold() : .headline).lineLimit(1)
                        Text("\(site.charges) charge\(site.charges == 1 ? "" : "s") · \(style.number(site.kWh)) kWh")
                            .font(.caption).opacity(0.85)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, index == 0 ? 12 : 8)
                .padding(.trailing, 12)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(index == 0 ? 0.20 : 0.11)))
                .accessibilityElement(children: .combine)
            }
        }
        if recap.siteCount > recap.topSites.count {
            line("Out of \(recap.siteCount) places in all.")
        }
    }

    @ViewBuilder
    private var guessing: some View {
        kicker("Take a guess")
        Text("Which month did you charge the most?").font(.title.bold()).fixedSize(horizontal: false, vertical: true)
        VStack(spacing: 10) {
            ForEach(Self.choices(for: recap), id: \.self) { month in
                let isAnswer = month == recap.busiestMonth
                Button { onGuess?(month) } label: {
                    HStack {
                        Text(style.month(month)).font(.headline)
                        Spacer()
                        if guess != nil {
                            Text("\(style.number(recap.months[month - 1].kWh)) kWh").monospacedDigit()
                            Image(systemName: isAnswer ? "checkmark.circle.fill" : guess == month ? "xmark.circle.fill" : "circle")
                                .accessibilityLabel(isAnswer ? "Most energy" : "")
                        }
                    }
                    .padding(16)
                    .foregroundStyle(guess != nil && isAnswer ? Color.black : .white)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(guess != nil && isAnswer ? AnyShapeStyle(lime) : AnyShapeStyle(.white.opacity(0.18))))
                }
                .buttonStyle(.plain)
                .disabled(guess != nil || onGuess == nil)
            }
        }
        if let guess {
            line(guess == recap.busiestMonth ? "You got it." : "It was \(style.month(recap.busiestMonth)).")
        }
    }

    /// The answer and two other months, always in calendar order.
    static func choices(for recap: YearRecap) -> [Int] {
        let others = recap.activeMonths.filter { $0.month != recap.busiestMonth }.sorted { $0.kWh > $1.kWh }.map(\.month)
        let picks = others.count > 2 ? [others[0], others[others.count / 2]] : others
        return ([recap.busiestMonth] + picks).sorted()
    }

    @ViewBuilder
    private var months: some View {
        let busiest = recap.months[recap.busiestMonth - 1]
        kicker("Month by month")
        figure(style.month(recap.busiestMonth), size: 46)
        line("was your biggest month: \(style.number(busiest.kWh)) kWh for \(style.total(busiest.cost)).")
        RecapMonthBars(months: recap.months, style: style)
            .frame(height: 176)
        HStack(spacing: 12) {
            ForEach(recap.sources) { total in
                HStack(spacing: 5) {
                    Circle().fill(total.source.tint).frame(width: 8, height: 8)
                    Text(total.source.title).lineLimit(1)
                }
            }
        }
        .font(.caption2.weight(.medium))
        .minimumScaleFactor(0.7)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var miles: some View {
        if let miles = recap.miles {
            kicker("You drove")
            figure(style.number(miles), unit: "miles")
            if let laps = recap.lapsOfEarth {
                line(laps >= 1 ? "That's \(style.number(laps, 1)) times around the Earth."
                               : "That's \(style.percent(laps)) of the way around the Earth.")
            }
            if let rate = recap.milesPerKWh { stat("Efficiency", "\(style.number(rate, 2)) mi per kWh") }
            if let rate = recap.costPerMile { stat("Energy cost", "\(style.money(rate, digits: 3)) per mile") }
            if let cost = recap.projectedCost(miles: 100_000) { stat("100,000 miles at this rate", style.total(cost)) }
        }
    }

    @ViewBuilder
    private var gas: some View {
        if let gas = recap.gas {
            kicker(gas.saved >= 0 ? "Next to a gas car, you kept" : "Next to a gas car, you paid")
            figure(style.money(abs(gas.saved), digits: 0))
            line(gas.saved >= 0 ? "in your pocket." : "more. Fast charging adds up.")
            VStack(spacing: 10) {
                comparison("Electric", recap.cost, gas.cost, lime)
                comparison("Gas", gas.cost, recap.cost, Color(hex: "#FF8A5C"))
            }
            Text("Same miles at \(style.number(gas.mpg)) mpg and \(style.money(gas.pricePerGallon)) a gallon: \(style.number(gas.gallons)) gallons.")
                .font(.caption).opacity(0.85)
            missingCostNote
        }
    }

    @ViewBuilder
    private var status: some View {
        kicker("Your \(String(recap.year)) charging status")
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: recap.status.icon).font(.system(size: 62, weight: .semibold)).foregroundStyle(lime)
            Text(recap.status.title).font(.roadFigure(38)).minimumScaleFactor(0.6).fixedSize(horizontal: false, vertical: true)
            Text(recap.statusReason).font(.title3.weight(.medium)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(.white.opacity(0.15)))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.4), lineWidth: 1))
    }

    @ViewBuilder
    private var timeMachine: some View {
        kicker("Time machine")
        Text("How \(String(recap.year)) compares").font(.title.bold())
        let all = ([recap] + pastYears).prefix(4)
        let most = all.map(\.kWh).max() ?? 1
        VStack(alignment: .leading, spacing: 16) {
            ForEach(Array(all), id: \.year) { year in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(String(year.year)).font(.roadFigure(20))
                        Spacer()
                        Text("\(style.number(year.kWh)) kWh · \(style.total(year.cost))").font(.subheadline).monospacedDigit()
                    }
                    GeometryReader { geo in
                        Capsule().fill(year.year == recap.year ? lime : .white.opacity(0.45))
                            .frame(width: max(8, geo.size.width * year.kWh / most))
                    }
                    .frame(height: 10)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder
    private var summary: some View {
        kicker("\(String(recap.year)) in one picture")
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            tile("Charged", "\(style.number(recap.kWh)) kWh")
            tile("Spent", style.total(recap.cost))
            if let miles = recap.miles { tile("Driven", "\(style.number(miles)) mi") }
            if let rate = recap.milesPerKWh { tile("Efficiency", "\(style.number(rate, 2)) mi/kWh") }
            if let rate = recap.costPerKWh { tile("Per kWh", style.money(rate, digits: 3)) }
            if let rate = recap.costPerMile { tile("Per mile", style.money(rate, digits: 3)) }
            if let gas = recap.gas, gas.saved > 0 { tile("Saved vs gas", style.money(gas.saved, digits: 0)) }
            tile("Status", recap.status.title)
        }
        RecapShareBar(sources: recap.sources)
        HStack(spacing: 12) {
            ForEach(recap.sources.prefix(4)) { total in
                Text("\(total.source.title) \(style.percent(total.share))").foregroundStyle(total.source.tint)
            }
        }
        .font(.caption.weight(.semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }

    // MARK: Pieces

    private func kicker(_ text: String) -> some View {
        Text(text).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
    }

    private func line(_ text: String) -> some View {
        Text(text).font(.title3.weight(.medium)).fixedSize(horizontal: false, vertical: true)
    }

    private func figure(_ value: String, unit: String? = nil, size: CGFloat = 66) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(value).font(.roadFigure(size)).lineLimit(1).minimumScaleFactor(0.4)
            if let unit { Text(unit).font(.title2.bold()).lineLimit(1).fixedSize() }
        }
        .accessibilityElement(children: .combine)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).opacity(0.9)
            Spacer()
            Text(value).fontWeight(.bold).monospacedDigit()
        }
        .font(.subheadline)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.14)))
        .accessibilityElement(children: .combine)
    }

    private func pill(_ text: String, _ icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.16)))
    }

    private func tile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption.weight(.medium)).opacity(0.85)
            Text(value).font(.title3.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.16)))
        .accessibilityElement(children: .combine)
    }

    private func comparison(_ label: String, _ value: Double, _ other: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(label).fontWeight(.semibold)
                Spacer()
                Text(style.money(value, digits: 0)).fontWeight(.bold).monospacedDigit()
            }
            .font(.subheadline)
            GeometryReader { geo in
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(color)
                    .frame(width: max(8, geo.size.width * value / max(value, other, 1)))
            }
            .frame(height: 22)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var missingCostNote: some View {
        if recap.missingCosts > 0 {
            Text("\(recap.missingCosts) charge\(recap.missingCosts == 1 ? " has" : "s have") no cost saved, so the real total is higher.")
                .font(.caption).opacity(0.85).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Charts

struct RecapShareBar: View {
    let sources: [RecapSourceTotal]

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 3) {
                ForEach(sources) { total in
                    Rectangle().fill(total.source.tint)
                        .frame(width: max(3, (geo.size.width - CGFloat(sources.count - 1) * 3) * total.share))
                }
            }
            .frame(width: geo.size.width, alignment: .leading)
            .clipShape(Capsule())
        }
        .frame(height: 16)
        .accessibilityElement()
        .accessibilityLabel(sources.map { "\($0.source.title) \(Int(($0.share * 100).rounded())) percent" }.joined(separator: ", "))
    }
}

/// Twelve batteries, filled by how much you charged and banded by where.
struct RecapMonthBars: View {
    let months: [RecapMonth]
    let style: RecapStyle

    var body: some View {
        let most = max(months.map(\.kWh).max() ?? 1, 1)
        GeometryReader { geo in
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(months) { month in
                    VStack(spacing: 6) {
                        Spacer(minLength: 0)
                        VStack(spacing: 2) {
                            if month.kWh > 0 {
                                Capsule().fill(.white.opacity(0.75)).frame(width: 9, height: 3)
                            }
                            VStack(spacing: 0) {
                                ForEach(RecapSource.allCases.reversed()) { source in
                                    if let kWh = month.kWhBySource[source], kWh > 0 {
                                        Rectangle().fill(source.tint).frame(height: (geo.size.height - 32) * kWh / most)
                                    }
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                            .frame(minHeight: 3)
                        }
                        Text(style.month(month.month, short: true).prefix(1)).font(.caption2.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement()
                    .accessibilityLabel("\(style.month(month.month)): \(style.number(month.kWh)) kilowatt hours")
                }
            }
        }
    }
}

// MARK: - Player

struct YearRecapStoryView: View {
    let recap: YearRecap
    let pastYears: [YearRecap]
    let style: RecapStyle

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var uiSettings: AppUISettings

    @State private var index = 0
    @State private var progress = 0.0
    @State private var isHeld = false
    @State private var touchStart: Date?
    @State private var guess: Int?
    @State private var shared: RecapSharedImage?
    @State private var showReceipt = false

    private let tick = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()
    private let secondsPerCard = 8.0

    private var cards: [RecapCard] { RecapCard.cards(for: recap, pastYears: pastYears) }
    private var card: RecapCard { cards[min(index, cards.count - 1)] }
    /// With motion off, or VoiceOver on, cards wait for the person.
    private var playsItself: Bool { !reduceMotion && !voiceOver && uiSettings.motion == .full }
    private var isPaused: Bool {
        isHeld || shared != nil || showReceipt || scenePhase != .active || (card == .guess && guess == nil) || card == .summary
    }

    var body: some View {
        ZStack(alignment: .top) {
            RecapCardView(card: card, recap: recap, pastYears: pastYears, style: style,
                          travel: playsItself ? progress : 1, guess: guess,
                          onGuess: { month in guess = month; progress = 0 })
                .id(card)
                .transition(.opacity)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .background(.black)
                .contentShape(Rectangle())
                .gesture(touch)
                .accessibilityAction(named: "Next card") { move(1) }
                .accessibilityAction(named: "Previous card") { move(-1) }

            controls
        }
        .background(.black)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onReceive(tick) { _ in
            guard playsItself, !isPaused else {
                if playsItself, !isHeld, card == .summary || card == .guess, progress < 1 { progress = min(1, progress + 1 / (30 * secondsPerCard)) }
                return
            }
            progress += 1 / (30 * secondsPerCard)
            if progress >= 1 { move(1) }
        }
        .sheet(item: $shared) { ShareSheet(items: [$0.image]) }
        .sheet(isPresented: $showReceipt) {
            NavigationStack {
                YearRecapReceiptView(recap: recap, style: style)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showReceipt = false } } }
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(cards.indices, id: \.self) { i in
                    GeometryReader { geo in
                        Capsule().fill(.white.opacity(0.35))
                            .overlay(alignment: .leading) {
                                Capsule().fill(.white)
                                    .frame(width: geo.size.width * (i < index ? 1 : i > index ? 0 : playsItself ? min(progress, 1) : 1))
                            }
                    }
                    .frame(height: 3)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Card \(index + 1) of \(cards.count)")

            HStack(spacing: 8) {
                control("Close", "xmark") { dismiss() }
                Spacer()
                control("See the numbers", "list.bullet.rectangle") { showReceipt = true }
                control("Share this card", "square.and.arrow.up") { share() }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .frame(maxWidth: 560)
    }

    private func control(_ label: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Circle().fill(.black.opacity(0.28)))
        }
        .accessibilityLabel(label)
    }

    /// Tap the right side for next and the left for back. Hold to pause. Swipe down to close.
    private var touch: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                if touchStart == nil { touchStart = .now }
                isHeld = true
            }
            .onEnded { value in
                let held = Date.now.timeIntervalSince(touchStart ?? .now)
                touchStart = nil
                isHeld = false
                if value.translation.height > 110 { dismiss(); return }
                if abs(value.translation.width) > 50 { move(value.translation.width < 0 ? 1 : -1); return }
                guard held < 0.35 else { return }
                move(value.startLocation.x < 130 ? -1 : 1)
            }
    }

    private func move(_ step: Int) {
        let next = index + step
        guard cards.indices.contains(next) else { return }
        progress = 0
        withAnimation(playsItself ? .easeInOut(duration: 0.3) : nil) { index = next }
    }

    private func share() {
        let picture = RecapCardView(card: card, recap: recap, pastYears: pastYears, style: style, guess: guess)
            .frame(width: 390, height: 694)
        let renderer = ImageRenderer(content: picture)
        renderer.scale = 3
        if let image = renderer.uiImage { shared = RecapSharedImage(image: image) }
    }
}

struct RecapSharedImage: Identifiable {
    let id = UUID()
    let image: UIImage
}
