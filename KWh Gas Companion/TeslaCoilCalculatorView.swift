//
//  TeslaCoilCalculatorView.swift
//  KWh Gas Companion
//
//  Tesla coil (the resonant transformer, not the car) secondary, topload and resonance calculator.
//  Inputs on the left and results on the right on iPad; one column on iPhone. The physics lives in
//  TeslaCoilPhysics.swift. Inputs are saved on the device.
//

import SwiftUI

@MainActor
struct TeslaCoilCalculatorView: View {

    @Environment(\.appThemeBox) private var themeBox
    @Environment(\.brandTheme) private var brandTheme
    @Environment(\.horizontalSizeClass) private var sizeClass

    @AppStorage("teslaCoil.inputs.v1") private var storedInputs = ""
    @State private var inputs = TeslaCoilInputs.javaTCExample
    @State private var outcome: Outcome = .calculating
    @State private var didLoad = false

    private enum Outcome: Equatable {
        case calculating
        case invalid(String)
        case ready(TeslaCoilResults)
    }

    private var theme: any AppThemeSpec { themeBox.base }
    private var isWide: Bool { sizeClass == .regular }

    // MARK: Body

    var body: some View {
        ScrollView {
            if isWide {
                HStack(alignment: .top, spacing: 20) {
                    VStack(spacing: 14) { inputCards }
                        .frame(width: 380)
                    VStack(spacing: 14) {
                        diagramCard
                        resultCards
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .padding(.bottom, 28)
            } else {
                VStack(spacing: 14) {
                    diagramCard
                    inputCards
                    resultCards
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
        }
        .navigationTitle("Tesla Coil Calculator")
        .navigationBarTitleDisplayMode(.inline)
        .background(Rectangle().fill(theme.screenBackground).ignoresSafeArea())
        .onAppear { loadSavedInputs() }
        .onChange(of: inputs) { _, newValue in save(newValue) }
        .task(id: inputs) { await recalculate() }
    }

    // MARK: Persistence and calculation

    private func loadSavedInputs() {
        guard !didLoad else { return }
        didLoad = true
        if let data = storedInputs.data(using: .utf8),
           let saved = try? JSONDecoder().decode(TeslaCoilInputs.self, from: data) {
            inputs = saved
        }
    }

    private func save(_ value: TeslaCoilInputs) {
        if let data = try? JSONEncoder().encode(value), let text = String(data: data, encoding: .utf8) {
            storedInputs = text
        }
    }

    private func recalculate() async {
        let snapshot = inputs
        if let message = TeslaCoilCalculator.validationMessage(snapshot) {
            outcome = .invalid(message)
            return
        }
        // Wait for typing to settle; a newer edit cancels this task.
        try? await Task.sleep(for: .milliseconds(250))
        if Task.isCancelled { return }
        let result = await Task.detached(priority: .userInitiated) {
            TeslaCoilCalculator.analyze(snapshot)
        }.value
        if Task.isCancelled { return }
        if let result {
            outcome = .ready(result)
        } else {
            outcome = .invalid("Those dimensions could not be solved. Check the topload size and the heights.")
        }
    }

    // MARK: Diagram

    private var diagramCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            TeslaSectionLabel("Geometry")
            TeslaCoilDiagram(
                inputs: inputs,
                windingColor: theme.accent,
                strokeColor: brandTheme.tokens.textSecondary,
                groundColor: theme.separator
            )
            .frame(height: isWide ? 380 : 300)
            Text("Cross-section to scale, mirrored about the axis.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    // MARK: Inputs

    @ViewBuilder
    private var inputCards: some View {
        secondaryCard
        toploadCard
    }

    private var secondaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            TeslaSectionLabel("Secondary winding")
            numberField("Turns", unit: "", value: $inputs.turns)
            numberField("Winding diameter", unit: "in", value: $inputs.diameter)
            numberField("Winding height", unit: "in", value: $inputs.height)
            numberField("Wire diameter", unit: "in", value: $inputs.wireDiameter)
            numberField("Winding base above ground", unit: "in", value: $inputs.baseHeight)
            Text("Use the diameter through the center of the wire.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private var toploadCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            TeslaSectionLabel("Topload")
            Picker("Topload", selection: $inputs.topload) {
                ForEach(TeslaCoilInputs.Topload.allCases) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .pickerStyle(.segmented)

            switch inputs.topload {
            case .toroid:
                numberField("Major diameter", unit: "in", value: $inputs.toroidMajor)
                numberField("Minor (tube) diameter", unit: "in", value: $inputs.toroidMinor)
            case .sphere:
                numberField("Diameter", unit: "in", value: $inputs.sphereDiameter)
            case .direct:
                numberField("Capacitance", unit: "pF", value: $inputs.directPF)
            }
            numberField("Center above winding top", unit: "in", value: $inputs.toploadClearance)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private func numberField(_ title: String, unit: String, value: Binding<Double>) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
            Spacer(minLength: 8)
            TextField("0", value: value, format: .number.precision(.fractionLength(0...5)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .textFieldStyle(.roundedBorder)
                .frame(width: 110)
            Text(unit)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(width: 28, alignment: .leading)
        }
    }

    // MARK: Results

    @ViewBuilder
    private var resultCards: some View {
        switch outcome {
        case .calculating:
            ProgressView("Calculating…")
                .frame(maxWidth: .infinity)
                .themedCard()
        case .invalid(let message):
            Text(message)
                .font(.subheadline)
                .foregroundStyle(brandTheme.tokens.danger)
                .frame(maxWidth: .infinity, alignment: .leading)
                .themedCard()
        case .ready(let results):
            resultsContent(results)
        }
    }

    @ViewBuilder
    private func resultsContent(_ r: TeslaCoilResults) -> some View {
        if !r.warnings.isEmpty {
            warningsCard(r.warnings)
        }
        resonanceCard(r)
        secondaryResultsCard(r)
        toploadResultsCard(r)
        primaryCard(r)
        aboutCard
    }

    private func warningsCard(_ warnings: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(warnings, id: \.self) { warning in
                Label(warning, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(brandTheme.tokens.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private func resonanceCard(_ r: TeslaCoilResults) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("RESONANT FREQUENCY")
                .font(.caption.weight(.semibold))
                .tracking(1.2)
                .foregroundStyle(.secondary)

            Text("\(Self.kilohertz(r.resonantHzFree)) kHz")
                .font(.system(.largeTitle, weight: .semibold))
                .monospacedDigit()
            Text("Topload in free space")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if let ground = r.resonantHzOverGround {
                Text("\(Self.kilohertz(ground)) kHz")
                    .font(.system(.title2, weight: .semibold))
                    .monospacedDigit()
                    .padding(.top, 4)
                Text("With a ground plane at floor level")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Text("An estimate: on the JavaTC example coil it lands within about 3 percent. Real coils also shift with the primary, nearby objects and the topload's position, so measure yours.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private func secondaryResultsCard(_ r: TeslaCoilResults) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TeslaSectionLabel("Secondary")
            row("Inductance", "\(Self.number(r.inductanceH * 1e3, 3)) mH")
            row("Self-capacitance", "\(Self.number(r.selfCapacitancePF, 2)) pF")
            row("Reactance at resonance", "\(Self.number(r.reactanceOhms, 0)) Ω")
            row("Aspect ratio (height / diameter)", Self.number(r.aspectRatio, 2))
            row("Turns per inch", Self.number(r.turnsPerInch, 1))
            row("Turn spacing", "\(Self.number(r.wireSpacing, 4)) in")
            row("Wire length", "\(Self.number(r.wireLengthFeet, 1)) ft (\(Self.number(r.wireLengthMeters, 1)) m)")
            row("DC resistance (copper)", "\(Self.number(r.dcResistance, 1)) Ω")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private func toploadResultsCard(_ r: TeslaCoilResults) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TeslaSectionLabel("Topload capacitance")
            row("Free space", "\(Self.number(r.toploadPFFree, 2)) pF")
            if let ground = r.toploadPFOverGround {
                row("Over a ground plane", "\(Self.number(ground, 2)) pF")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private func primaryCard(_ r: TeslaCoilResults) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TeslaSectionLabel("Primary tuning")
            numberField("Tank capacitor", unit: "µF", value: $inputs.tankCapacitorUF)
            if let lp = r.primaryInductanceMicroH {
                row("Primary inductance to tune", "\(Self.number(lp, 1)) µH")
                Text("Tuned to the middle of the frequency estimates above (\(Self.kilohertz(r.tuningHz)) kHz). Include the lead inductance in this figure.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            TeslaSectionLabel("About these numbers")
            Text("Inductance uses Wheeler's formula and self-capacitance uses Medhurst's. The topload is solved as ring charges (a boundary-element calculation), which reproduces the exact sphere result. Resonance treats the winding as a uniform transmission line loaded by the topload. This is an analytic estimate, not a finite-element model, and it leaves out the primary.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Checked against the published JavaTC 13.6 example coil: inductance within 0.5 percent, wire length exact, DC resistance within 1 percent, frequency within about 3 percent.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Tesla coils run at lethal voltages and radiate radio-frequency energy. This calculator is not a design review or a safety check.")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(brandTheme.tokens.warning)
                .fixedSize(horizontal: false, vertical: true)
            Button("Load the JavaTC example coil") {
                inputs = TeslaCoilInputs.javaTCExample
            }
            .buttonStyle(.bordered)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
    }

    // MARK: Formatting

    private static func number(_ value: Double, _ digits: Int) -> String {
        value.formatted(.number.precision(.fractionLength(digits)))
    }

    private static func kilohertz(_ hertz: Double) -> String {
        number(hertz / 1000, 1)
    }
}

// MARK: - Diagram

/// To-scale (r, z) cross-section: ground line, winding, topload and the lead between them.
private struct TeslaCoilDiagram: View {

    let inputs: TeslaCoilInputs
    let windingColor: Color
    let strokeColor: Color
    let groundColor: Color

    var body: some View {
        Canvas { context, size in
            draw(&context, size: size)
        }
        .accessibilityElement()
        .accessibilityLabel("Cross-section of the coil and topload to scale")
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize) {
        let radius = inputs.diameter / 2
        let base = inputs.baseHeight
        let top = base + inputs.height
        let centerZ = top + inputs.toploadClearance

        // Horizontal reach and half-height of the topload, in inches.
        let reach: Double
        let half: Double
        switch inputs.topload {
        case .toroid:
            reach = inputs.toroidMajor / 2 + inputs.toroidMinor / 2
            half = inputs.toroidMinor / 2
        case .sphere:
            reach = inputs.sphereDiameter / 2
            half = inputs.sphereDiameter / 2
        case .direct:
            reach = 2
            half = 2
        }

        let maxX = max(radius, reach) * 1.12
        let maxZ = max(centerZ + half, 1)
        let scale = max(0.01, min((size.width - 24) / (2 * maxX), (size.height - 36) / maxZ))
        let midX = size.width / 2
        let floorY = size.height - 18

        func point(_ x: Double, _ z: Double) -> CGPoint {
            CGPoint(x: midX + x * scale, y: floorY - z * scale)
        }

        // Ground.
        var ground = Path()
        ground.move(to: CGPoint(x: 8, y: floorY))
        ground.addLine(to: CGPoint(x: size.width - 8, y: floorY))
        context.stroke(ground, with: .color(groundColor), lineWidth: 2)

        // Winding.
        let windingRect = CGRect(
            x: midX - radius * scale,
            y: point(0, top).y,
            width: 2 * radius * scale,
            height: max(1, inputs.height * scale)
        )
        context.fill(Path(windingRect), with: .color(windingColor.opacity(0.14)))
        context.stroke(Path(windingRect), with: .color(windingColor), lineWidth: 2)

        // Lead from the top of the winding to the topload.
        var lead = Path()
        lead.move(to: point(0, top))
        lead.addLine(to: point(0, centerZ))
        context.stroke(lead, with: .color(windingColor), lineWidth: 1.5)

        // Topload.
        switch inputs.topload {
        case .toroid:
            let ringRadius = inputs.toroidMajor / 2
            for side in [-1.0, 1.0] {
                let c = point(side * ringRadius, centerZ)
                let rect = CGRect(x: c.x - half * scale, y: c.y - half * scale, width: 2 * half * scale, height: 2 * half * scale)
                context.stroke(Path(ellipseIn: rect), with: .color(strokeColor), lineWidth: 2)
            }
        case .sphere:
            let c = point(0, centerZ)
            let rect = CGRect(x: c.x - half * scale, y: c.y - half * scale, width: 2 * half * scale, height: 2 * half * scale)
            context.stroke(Path(ellipseIn: rect), with: .color(strokeColor), lineWidth: 2)
        case .direct:
            let c = point(0, centerZ)
            let rect = CGRect(x: c.x - half * scale, y: c.y - half * scale, width: 2 * half * scale, height: 2 * half * scale)
            context.stroke(Path(ellipseIn: rect), with: .color(strokeColor), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            context.draw(Text("C").font(.caption).foregroundStyle(strokeColor), at: c)
        }

        // Labels.
        let heightLabel = String(format: "%.1f in", inputs.height)
        context.draw(
            Text(heightLabel).font(.caption2).foregroundStyle(strokeColor),
            at: CGPoint(x: midX + radius * scale + 6, y: point(0, (base + top) / 2).y),
            anchor: .leading
        )
        let diameterLabel = String(format: "%.2f in dia", inputs.diameter)
        context.draw(
            Text(diameterLabel).font(.caption2).foregroundStyle(strokeColor),
            at: CGPoint(x: midX, y: point(0, base).y + 4),
            anchor: .top
        )
    }
}
