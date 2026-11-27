import Foundation
import Testing
@testable import KWh_Gas_Companion

/// Reference values: the published JavaTC 13.6 example coil (230.24 kHz, 17.388 mH Ldc, wire 1063.4 ft,
/// DC resistance 27.07 ohm, aspect ratio 4.81, topload 23.287 pF) and exact electrostatics.
struct TeslaCoilPhysicsTests {

    // MARK: Building blocks

    @Test func ellipticKMatchesKnownValues() {
        #expect(abs(TeslaCoilPhysics.ellipticK(0) - Double.pi / 2) < 1e-12)
        #expect(abs(TeslaCoilPhysics.ellipticK(0.5) - 1.854074677301372) < 1e-10)
        #expect(abs(TeslaCoilPhysics.ellipticK(0.9) - 2.578092113348173) < 1e-9)
        // K(k = 0.9) is the same function at the parameter m = k^2 = 0.81.
        #expect(abs(TeslaCoilPhysics.ellipticK(0.81) - 2.280549138422770) < 1e-9)
    }

    @Test func gaussLegendreIntegratesPolynomialsExactly() {
        for n in [8, 16] {
            let rule = TeslaCoilPhysics.gaussLegendre(n)
            #expect(abs(rule.w.reduce(0, +) - 1) < 1e-12)
            // Integral of x^4 on [0, 1] is 1/5.
            var sum = 0.0
            for k in 0..<n { sum += rule.w[k] * pow(rule.x[k], 4) }
            #expect(abs(sum - 0.2) < 1e-12)
        }
    }

    @Test func linearSolverSolvesAKnownSystem() {
        let solution = TeslaCoilPhysics.solveLinear([[2, 1], [1, 3]], [3, 5])
        #expect(solution != nil)
        #expect(abs((solution?[0] ?? 0) - 0.8) < 1e-12)
        #expect(abs((solution?[1] ?? 0) - 1.4) < 1e-12)
    }

    // MARK: Capacitance solver

    @Test func sphereCapacitanceMatchesTheExactResult() throws {
        let radiusInches = 6.0
        let exact = 4 * Double.pi * TeslaCoilPhysics.eps0 * radiusInches * 0.0254
        let outline = TeslaCoilPhysics.sphereOutline(diameter: 12, centerZ: 6)
        let solved = try #require(TeslaCoilPhysics.capacitance(outline: outline))
        #expect(abs(solved / exact - 1) < 0.003)
    }

    @Test func sphereOverGroundMatchesTheImageEstimate() throws {
        // First-image estimate: C = 4 pi eps0 R / (1 - R / (2 h)); good to a fraction of a percent far from the plane.
        let radius = 6.0
        let height = 30.0
        let estimate = 4 * Double.pi * TeslaCoilPhysics.eps0 * radius * 0.0254 / (1 - radius / (2 * height))
        let outline = TeslaCoilPhysics.sphereOutline(diameter: 12, centerZ: height)
        let solved = try #require(TeslaCoilPhysics.capacitance(outline: outline, groundZ: 0))
        #expect(abs(solved / estimate - 1) < 0.005)
    }

    @Test func exampleToroidCapacitance() throws {
        let outline = TeslaCoilPhysics.torusOutline(majorDiameter: 14.75, minorDiameter: 6.25, centerZ: 48.8085)
        let free = try #require(TeslaCoilPhysics.capacitance(outline: outline)) * 1e12
        let ground = try #require(TeslaCoilPhysics.capacitance(outline: outline, groundZ: 0)) * 1e12
        #expect(abs(free - 23.59) < 0.1)     // JavaTC's closed-form estimate for this toroid is 23.287 pF
        #expect(abs(ground - 25.78) < 0.1)
        #expect(ground > free)               // a nearby ground plane always adds capacitance
    }

    // MARK: Resonance model

    @Test func resonanceSatisfiesItsEquation() {
        let l = 17.294e-3
        let cs = 8.675e-12
        let ct = 23.287e-12
        let f = TeslaCoilPhysics.resonantFrequency(inductance: l, selfCapacitance: cs, toploadCapacitance: ct)
        let theta = 2 * Double.pi * f * (l * cs).squareRoot()
        #expect(abs(theta * tan(theta) - cs / ct) < 1e-9)
    }

    @Test func resonanceReducesToTheKnownLimits() {
        let l = 10e-3
        // No topload: a quarter-wave line, f = 1 / (4 sqrt(L Cs)).
        let cs = 10e-12
        let quarterWave = 1 / (4 * (l * cs).squareRoot())
        let unloaded = TeslaCoilPhysics.resonantFrequency(inductance: l, selfCapacitance: cs, toploadCapacitance: 0)
        #expect(abs(unloaded / quarterWave - 1) < 1e-9)

        // Tiny self-capacitance: a plain LC circuit, f = 1 / (2 pi sqrt(L Ct)).
        let ct = 30e-12
        let lc = 1 / (2 * Double.pi * (l * ct).squareRoot())
        let lumped = TeslaCoilPhysics.resonantFrequency(inductance: l, selfCapacitance: 1e-18, toploadCapacitance: ct)
        #expect(abs(lumped / lc - 1) < 1e-3)
    }

    // MARK: The JavaTC example coil end to end

    @Test func exampleCoilAgreesWithJavaTC() throws {
        let r = try #require(TeslaCoilCalculator.analyze(TeslaCoilInputs.javaTCExample))

        #expect(abs(r.aspectRatio - 4.81) < 0.02)
        #expect(abs(r.wireLengthFeet - 1063.4) < 0.5)
        #expect(abs(r.dcResistance / 27.0736 - 1) < 0.015)
        #expect(abs(r.inductanceH / 17.388e-3 - 1) < 0.01)          // JavaTC Ldc
        #expect(abs(r.selfCapacitancePF - 8.675) < 0.05)

        // Frequency: within 4% of JavaTC both without and with the ground plane; the two estimates bracket it.
        let javaTC = 230.24e3
        #expect(abs(r.resonantHzFree / javaTC - 1) < 0.04)
        let ground = try #require(r.resonantHzOverGround)
        #expect(abs(ground / javaTC - 1) < 0.04)
        #expect(ground < javaTC && javaTC < r.resonantHzFree)
    }

    @Test func primaryTuningIsConsistentWithTheFrequency() throws {
        let r = try #require(TeslaCoilCalculator.analyze(TeslaCoilInputs.javaTCExample))
        let lp = try #require(r.primaryInductanceMicroH)
        let omega = 2 * Double.pi * r.tuningHz
        #expect(abs(omega * omega * (lp * 1e-6) * 0.0188e-6 - 1) < 1e-9)
    }

    @Test func knownPicofaradToploadSkipsTheGroundVariant() throws {
        var inputs = TeslaCoilInputs.javaTCExample
        inputs.topload = .direct
        inputs.directPF = 23.287
        let r = try #require(TeslaCoilCalculator.analyze(inputs))
        #expect(r.toploadPFOverGround == nil)
        #expect(r.resonantHzOverGround == nil)
        #expect(abs(r.toploadPFFree - 23.287) < 1e-9)
    }

    // MARK: Validation

    @Test func invalidInputsAreRejectedWithAMessage() {
        var inputs = TeslaCoilInputs.javaTCExample
        inputs.turns = 0
        #expect(TeslaCoilCalculator.analyze(inputs) == nil)
        #expect(TeslaCoilCalculator.validationMessage(inputs) != nil)

        inputs = TeslaCoilInputs.javaTCExample
        inputs.toroidMinor = 20          // tube wider than the ring
        #expect(TeslaCoilCalculator.analyze(inputs) == nil)
        #expect(TeslaCoilCalculator.validationMessage(inputs)?.contains("toroid") == true)

        inputs = TeslaCoilInputs.javaTCExample
        inputs.height = -1
        #expect(TeslaCoilCalculator.validationMessage(inputs) != nil)
    }

    @Test func thickWireWarnsAboutOverlap() throws {
        var inputs = TeslaCoilInputs.javaTCExample
        inputs.wireDiameter = 0.05      // spacing is about 0.0244 in
        let r = try #require(TeslaCoilCalculator.analyze(inputs))
        #expect(r.warnings.contains { $0.contains("thicker") })
    }

    @Test func inputsSurviveSavingAndLoading() throws {
        var inputs = TeslaCoilInputs.javaTCExample
        inputs.topload = .sphere
        inputs.sphereDiameter = 9.5
        let data = try JSONEncoder().encode(inputs)
        #expect(try JSONDecoder().decode(TeslaCoilInputs.self, from: data) == inputs)
    }
}
