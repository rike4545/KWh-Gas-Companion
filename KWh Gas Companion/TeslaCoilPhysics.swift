//
//  TeslaCoilPhysics.swift
//  KWh Gas Companion
//
//  Original Tesla coil secondary / topload calculator, written from the standard published physics.
//  It is not derived from any other program's source code.
//
//    Inductance        Wheeler's single-layer solenoid formula.
//    Self-capacitance  Medhurst's empirical formula for a helical coil.
//    Topload           Sphere or toroid capacitance from an axisymmetric boundary-element solve of
//                      ring charges (optionally above a grounded plane, by the method of images).
//                      Checked against the exact sphere result 4 pi eps0 R.
//    Resonance         Uniform transmission-line model of the winding loaded by the topload:
//                      theta * tan(theta) = Cs / Ctop, with f = theta / (2 pi sqrt(Ls Cs)).
//
//  Accuracy: on the JavaTC 13.6 example coil this agrees with JavaTC's published values to about 2.6%
//  (frequency, with and without a ground plane), 0.5% (inductance), 0.8% (DC resistance), and exactly
//  (wire length). It is an analytic estimate, not a finite-element model: it ignores the primary and
//  nearby objects. Always measure a real coil.
//

import Foundation

// MARK: - Inputs and results

struct TeslaCoilInputs: Equatable, Codable, Sendable {

    enum Topload: String, Codable, CaseIterable, Identifiable, Sendable {
        case toroid, sphere, direct

        var id: String { rawValue }

        var title: String {
            switch self {
            case .toroid: return "Toroid"
            case .sphere: return "Sphere"
            case .direct: return "Known pF"
            }
        }
    }

    // Secondary winding, in inches. `diameter` is the winding's wire-centerline diameter.
    var turns: Double = 895
    var diameter: Double = 4.5385
    var height: Double = 21.8085
    var wireDiameter: Double = 0.020101

    // Topload, in inches (diameters) or picofarads.
    var topload: Topload = .toroid
    var toroidMajor: Double = 14.75
    var toroidMinor: Double = 6.25
    var sphereDiameter: Double = 12
    var directPF: Double = 20
    /// Height of the topload's center above the top of the winding.
    var toploadClearance: Double = 4

    /// Height of the bottom of the winding above the ground plane (floor).
    var baseHeight: Double = 23

    // Primary tuning helper.
    var tankCapacitorUF: Double = 0.0188

    /// The JavaTC 13.6 example coil: the reference this calculator is checked against.
    static let javaTCExample = TeslaCoilInputs()
}

struct TeslaCoilResults: Equatable, Sendable {
    var turnsPerInch: Double
    var wireSpacing: Double          // inches, center to center
    var aspectRatio: Double          // height / diameter
    var wireLengthFeet: Double
    var wireLengthMeters: Double
    var dcResistance: Double         // ohms, copper at 20 C
    var inductanceH: Double
    var selfCapacitancePF: Double
    var toploadPFFree: Double
    var toploadPFOverGround: Double? // nil for a known-pF topload or when the topload would touch the floor
    var resonantHzFree: Double
    var resonantHzOverGround: Double?
    var reactanceOhms: Double        // omega * L at the free-space frequency
    var primaryInductanceMicroH: Double?
    var warnings: [String]

    /// Frequency used for tuning help: the middle of the free-space and over-ground estimates.
    var tuningHz: Double {
        guard let ground = resonantHzOverGround else { return resonantHzFree }
        return (resonantHzFree + ground) / 2
    }
}

// MARK: - Calculator

enum TeslaCoilCalculator {

    private static let copperResistivity = 1.724e-8   // ohm metre at 20 C
    private static let inch = 0.0254                  // metres

    /// A plain-language problem with the inputs, or nil when they can be calculated.
    static func validationMessage(_ i: TeslaCoilInputs) -> String? {
        if !(i.turns >= 1) { return "Enter at least one turn." }
        if !(i.diameter > 0) || !(i.height > 0) { return "Enter a winding diameter and height above zero." }
        if !(i.wireDiameter > 0) { return "Enter the wire diameter." }
        if !(i.baseHeight >= 0) || !(i.toploadClearance >= 0) { return "Heights cannot be negative." }
        switch i.topload {
        case .toroid:
            if !(i.toroidMinor > 0) || !(i.toroidMajor > i.toroidMinor) {
                return "The toroid's major diameter must be larger than its minor (tube) diameter."
            }
        case .sphere:
            if !(i.sphereDiameter > 0) { return "Enter the sphere diameter." }
        case .direct:
            if !(i.directPF > 0) { return "Enter the topload capacitance in picofarads." }
        }
        return nil
    }

    static func analyze(_ i: TeslaCoilInputs) -> TeslaCoilResults? {
        guard validationMessage(i) == nil else { return nil }

        var warnings: [String] = []
        let radius = i.diameter / 2
        let pitch = i.height / i.turns

        if i.wireDiameter > pitch {
            warnings.append("The wire is thicker than the turn spacing, so these turns would overlap. Check the turn count and wire size.")
        }
        if i.height < 0.8 * radius {
            warnings.append("This is a short, wide winding. The inductance and capacitance formulas are less accurate below a height of 0.8 times the radius.")
        }

        // Wheeler: L(uH) = r^2 N^2 / (9 r + 10 h), inches.
        let inductanceUH = radius * radius * i.turns * i.turns / (9 * radius + 10 * i.height)
        let inductance = inductanceUH * 1e-6

        // Medhurst: Cs(pF) = 0.29 h + 0.41 r + 1.94 sqrt(r^3 / h), inches.
        let selfCapPF = 0.29 * i.height + 0.41 * radius + 1.94 * (radius * radius * radius / i.height).squareRoot()

        // Wire length: each turn is the circumference, tilted by the pitch.
        let turnLength = hypot(Double.pi * i.diameter, pitch)
        let wireInches = i.turns * turnLength
        let wireMeters = wireInches * inch
        let wireArea = Double.pi / 4 * (i.wireDiameter * inch) * (i.wireDiameter * inch)
        let resistance = copperResistivity * wireMeters / wireArea

        // Topload capacitance, free and (when it makes sense) over the ground plane.
        let centerZ = i.baseHeight + i.height + i.toploadClearance
        var freePF = 0.0
        var groundPF: Double?

        switch i.topload {
        case .direct:
            freePF = i.directPF
        case .sphere:
            let outline = TeslaCoilPhysics.sphereOutline(diameter: i.sphereDiameter, centerZ: centerZ)
            guard let free = TeslaCoilPhysics.capacitance(outline: outline) else { return nil }
            freePF = free * 1e12
            if centerZ - i.sphereDiameter / 2 > 0.01,
               let over = TeslaCoilPhysics.capacitance(outline: outline, groundZ: 0) {
                groundPF = over * 1e12
            }
        case .toroid:
            let outline = TeslaCoilPhysics.torusOutline(majorDiameter: i.toroidMajor, minorDiameter: i.toroidMinor, centerZ: centerZ)
            guard let free = TeslaCoilPhysics.capacitance(outline: outline) else { return nil }
            freePF = free * 1e12
            if centerZ - i.toroidMinor / 2 > 0.01,
               let over = TeslaCoilPhysics.capacitance(outline: outline, groundZ: 0) {
                groundPF = over * 1e12
            }
        }

        let selfCap = selfCapPF * 1e-12
        let fFree = TeslaCoilPhysics.resonantFrequency(inductance: inductance, selfCapacitance: selfCap, toploadCapacitance: freePF * 1e-12)
        let fGround = groundPF.map {
            TeslaCoilPhysics.resonantFrequency(inductance: inductance, selfCapacitance: selfCap, toploadCapacitance: $0 * 1e-12)
        }

        var result = TeslaCoilResults(
            turnsPerInch: i.turns / i.height,
            wireSpacing: pitch,
            aspectRatio: i.height / i.diameter,
            wireLengthFeet: wireInches / 12,
            wireLengthMeters: wireMeters,
            dcResistance: resistance,
            inductanceH: inductance,
            selfCapacitancePF: selfCapPF,
            toploadPFFree: freePF,
            toploadPFOverGround: groundPF,
            resonantHzFree: fFree,
            resonantHzOverGround: fGround,
            reactanceOhms: 2 * Double.pi * fFree * inductance,
            primaryInductanceMicroH: nil,
            warnings: warnings
        )

        if i.tankCapacitorUF > 0 {
            let omega = 2 * Double.pi * result.tuningHz
            result.primaryInductanceMicroH = 1 / (omega * omega * i.tankCapacitorUF * 1e-6) * 1e6
        }
        return result
    }
}

// MARK: - Numerical building blocks

enum TeslaCoilPhysics {

    static let eps0 = 8.8541878128e-12   // F/m
    private static let inch = 0.0254

    /// Complete elliptic integral of the first kind K(m), parameter m = k^2, by arithmetic-geometric mean.
    static func ellipticK(_ m: Double) -> Double {
        var a = 1.0
        var b = (1.0 - min(max(m, 0.0), 1.0 - 1e-15)).squareRoot()
        for _ in 0..<40 {
            let next = (a + b) / 2
            b = (a * b).squareRoot()
            a = next
            if abs(a - b) < 1e-15 * a { break }
        }
        return Double.pi / (2 * a)
    }

    /// Gauss-Legendre nodes and weights, mapped to [0, 1].
    static func gaussLegendre(_ n: Int) -> (x: [Double], w: [Double]) {
        var x = [Double](repeating: 0, count: n)
        var w = [Double](repeating: 0, count: n)
        let count = Double(n)
        for i in 0..<((n + 1) / 2) {
            var z = cos(Double.pi * (Double(i) + 0.75) / (count + 0.5))
            var pp = 1.0
            for _ in 0..<100 {
                var p1 = 1.0
                var p2 = 0.0
                for j in 0..<n {
                    let p3 = p2
                    p2 = p1
                    p1 = ((2 * Double(j) + 1) * z * p2 - Double(j) * p3) / Double(j + 1)
                }
                pp = count * (z * p1 - p2) / (z * z - 1)
                let previous = z
                z = previous - p1 / pp
                if abs(z - previous) < 1e-14 { break }
            }
            x[i] = -z
            x[n - 1 - i] = z
            w[i] = 2 / ((1 - z * z) * pp * pp)
            w[n - 1 - i] = w[i]
        }
        return (x.map { ($0 + 1) / 2 }, w.map { $0 / 2 })
    }

    private static let nodes8 = gaussLegendre(8)
    private static let nodes16 = gaussLegendre(16)

    /// Potential at (r, z) of a unit ring of radius a at height z0, in units of 1 / eps0.
    private static func ringKernel(a: Double, z0: Double, r: Double, z: Double) -> Double {
        let dz = z - z0
        let d2 = (a + r) * (a + r) + dz * dz
        let m = 4 * a * r / d2
        return ellipticK(m) / (2 * Double.pi * Double.pi * d2.squareRoot())
    }

    /// Solves a dense linear system by Gaussian elimination with partial pivoting.
    static func solveLinear(_ matrix: [[Double]], _ rhs: [Double]) -> [Double]? {
        let n = rhs.count
        var m = matrix
        var x = rhs
        for col in 0..<n {
            var pivot = col
            var best = abs(m[col][col])
            for row in (col + 1)..<n where abs(m[row][col]) > best {
                best = abs(m[row][col])
                pivot = row
            }
            if best < 1e-300 { return nil }
            if pivot != col {
                m.swapAt(pivot, col)
                x.swapAt(pivot, col)
            }
            let diagonal = m[col][col]
            for row in (col + 1)..<n {
                let factor = m[row][col] / diagonal
                if factor == 0 { continue }
                for k in col..<n { m[row][k] -= factor * m[col][k] }
                x[row] -= factor * x[col]
            }
        }
        var solution = [Double](repeating: 0, count: n)
        for row in stride(from: n - 1, through: 0, by: -1) {
            var sum = x[row]
            for k in (row + 1)..<n { sum -= m[row][k] * solution[k] }
            solution[row] = sum / m[row][row]
        }
        return solution
    }

    /// Capacitance in farads of one axisymmetric conductor. `outline` is its half-plane boundary as a
    /// polyline of (r, z) points in inches. With `groundZ`, a grounded plane at that height is included
    /// using image charges. Each segment carries a uniform surface charge, matched at its midpoint.
    static func capacitance(outline: [(r: Double, z: Double)], groundZ: Double? = nil) -> Double? {
        let n = outline.count - 1
        guard n >= 3 else { return nil }

        let rich = nodes16
        let coarse = nodes8
        let midpoints: [(r: Double, z: Double)] = (0..<n).map { i in
            ((outline[i].r + outline[i + 1].r) / 2, (outline[i].z + outline[i + 1].z) / 2)
        }
        let lengths: [Double] = (0..<n).map { i in
            hypot(outline[i + 1].r - outline[i].r, outline[i + 1].z - outline[i].z)
        }

        var matrix = [[Double]](repeating: [Double](repeating: 0, count: n), count: n)
        for j in 0..<n {
            let p0 = outline[j]
            let p1 = outline[j + 1]
            let length = lengths[j]
            for i in 0..<n {
                let target = midpoints[i]
                var value = 0.0

                if i == j {
                    // The kernel has a logarithmic singularity at the midpoint: integrate each half with
                    // s = t^2, which clusters the nodes at the singular end.
                    for half in 0..<2 {
                        for k in 0..<rich.x.count {
                            let t = rich.x[k]
                            let s = t * t
                            let fraction = half == 1 ? 0.5 + 0.5 * s : 0.5 - 0.5 * s
                            let pr = p0.r + (p1.r - p0.r) * fraction
                            let pz = p0.z + (p1.z - p0.z) * fraction
                            let kernel = ringKernel(a: pr, z0: pz, r: target.r, z: target.z)
                            value += kernel * 2 * Double.pi * pr * (length * 0.5) * (2 * t * rich.w[k])
                        }
                    }
                } else {
                    for k in 0..<rich.x.count {
                        let t = rich.x[k]
                        let pr = p0.r + (p1.r - p0.r) * t
                        let pz = p0.z + (p1.z - p0.z) * t
                        let kernel = ringKernel(a: pr, z0: pz, r: target.r, z: target.z)
                        value += kernel * 2 * Double.pi * pr * length * rich.w[k]
                    }
                }

                if let groundZ {
                    var image = 0.0
                    for k in 0..<coarse.x.count {
                        let t = coarse.x[k]
                        let pr = p0.r + (p1.r - p0.r) * t
                        let pz = p0.z + (p1.z - p0.z) * t
                        let mirrored = 2 * groundZ - pz
                        let kernel = ringKernel(a: pr, z0: mirrored, r: target.r, z: target.z)
                        image += kernel * 2 * Double.pi * pr * length * coarse.w[k]
                    }
                    value -= image
                }
                matrix[i][j] = value
            }
        }

        guard let sigma = solveLinear(matrix, [Double](repeating: 1, count: n)) else { return nil }
        var charge = 0.0
        for j in 0..<n {
            charge += sigma[j] * 2 * Double.pi * midpoints[j].r * lengths[j]
        }
        let result = charge * eps0 * inch
        return result.isFinite && result > 0 ? result : nil
    }

    /// Half-circle outline of a sphere (axis to axis) in the (r, z) half-plane.
    static func sphereOutline(diameter: Double, centerZ: Double, segments: Int = 48) -> [(r: Double, z: Double)] {
        let radius = diameter / 2
        return (0...segments).map { i in
            let t = -Double.pi / 2 + Double.pi * Double(i) / Double(segments)
            return (radius * cos(t), centerZ + radius * sin(t))
        }
    }

    /// Cross-section circle of a torus in the (r, z) half-plane. `majorDiameter` is across the ring's
    /// center line and `minorDiameter` is the tube's diameter.
    static func torusOutline(majorDiameter: Double, minorDiameter: Double, centerZ: Double, segments: Int = 64) -> [(r: Double, z: Double)] {
        let ringRadius = majorDiameter / 2
        let tubeRadius = minorDiameter / 2
        return (0...segments).map { i in
            let t = 2 * Double.pi * Double(i) / Double(segments)
            return (ringRadius + tubeRadius * cos(t), centerZ + tubeRadius * sin(t))
        }
    }

    /// Fundamental resonance of a uniform winding (total inductance L, distributed capacitance Cs) with a
    /// topload Ctop on the free end and the other end grounded: theta * tan(theta) = Cs / Ctop,
    /// omega = theta / sqrt(L Cs). Reduces to the quarter-wave line as Ctop -> 0 and to
    /// 1 / sqrt(L Ctop) as Cs -> 0. Returns hertz.
    static func resonantFrequency(inductance: Double, selfCapacitance: Double, toploadCapacitance: Double) -> Double {
        let theta: Double
        if toploadCapacitance <= 0 {
            theta = Double.pi / 2
        } else {
            let ratio = selfCapacitance / toploadCapacitance
            var low = 1e-12
            var high = Double.pi / 2 - 1e-12
            for _ in 0..<80 {
                let mid = (low + high) / 2
                if mid * tan(mid) < ratio { low = mid } else { high = mid }
            }
            theta = (low + high) / 2
        }
        let omega = theta / (inductance * selfCapacitance).squareRoot()
        return omega / (2 * Double.pi)
    }
}
