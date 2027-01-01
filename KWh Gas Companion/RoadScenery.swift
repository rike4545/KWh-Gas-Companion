//
//  RoadScenery.swift
//  KWh Gas Companion
//
//  The landscape behind the recap: sky, mountains, trees and a road, all drawn in
//  code, so it fits any size and adds nothing to the download.
//

import SwiftUI

// MARK: - Palette

struct RoadPalette: Equatable, Sendable {
    var skyTop: Color
    var skyBottom: Color
    var sun: Color
    var far: Color
    var mid: Color
    var near: Color
    var ground: Color
    var road: Color
    var isNight = false

    static let dawn = RoadPalette(
        skyTop: Color(hex: "#26335F"), skyBottom: Color(hex: "#F29C7A"), sun: Color(hex: "#FFE1B0"),
        far: Color(hex: "#8A7B9C"), mid: Color(hex: "#54597F"), near: Color(hex: "#2F3D50"),
        ground: Color(hex: "#3E4C3C"), road: Color(hex: "#34363C"))
    static let day = RoadPalette(
        skyTop: Color(hex: "#15508F"), skyBottom: Color(hex: "#9CCBE8"), sun: Color(hex: "#FFF6D8"),
        far: Color(hex: "#7FA3BF"), mid: Color(hex: "#4B7A86"), near: Color(hex: "#2F5B46"),
        ground: Color(hex: "#54793F"), road: Color(hex: "#45484E"))
    static let dusk = RoadPalette(
        skyTop: Color(hex: "#1A1440"), skyBottom: Color(hex: "#D8577A"), sun: Color(hex: "#FFC08A"),
        far: Color(hex: "#6E4A7F"), mid: Color(hex: "#3F2F5E"), near: Color(hex: "#241F3F"),
        ground: Color(hex: "#2A2B35"), road: Color(hex: "#26262E"))
    static let night = RoadPalette(
        skyTop: Color(hex: "#040816"), skyBottom: Color(hex: "#1D3A5F"), sun: Color(hex: "#E8EEFF"),
        far: Color(hex: "#24405F"), mid: Color(hex: "#162B42"), near: Color(hex: "#0D1B29"),
        ground: Color(hex: "#111E1B"), road: Color(hex: "#1B1D22"), isNight: true)
    static let forest = RoadPalette(
        skyTop: Color(hex: "#062F2E"), skyBottom: Color(hex: "#6FB98F"), sun: Color(hex: "#F3FFD9"),
        far: Color(hex: "#3D7F71"), mid: Color(hex: "#1F574E"), near: Color(hex: "#0E3A33"),
        ground: Color(hex: "#1F4A30"), road: Color(hex: "#2D3434"))
    static let desert = RoadPalette(
        skyTop: Color(hex: "#5B2333"), skyBottom: Color(hex: "#F7B267"), sun: Color(hex: "#FFF0C9"),
        far: Color(hex: "#C9745A"), mid: Color(hex: "#8F4642"), near: Color(hex: "#5A2D34"),
        ground: Color(hex: "#9A6242"), road: Color(hex: "#43383A"))

    /// Matches the sky outside.
    static func now(_ date: Date = .now, calendar: Calendar = .current) -> RoadPalette {
        switch calendar.component(.hour, from: date) {
        case 5..<9:   return .dawn
        case 9..<17:  return .day
        case 17..<20: return .dusk
        default:      return .night
        }
    }
}

// MARK: - Scene

/// `travel` moves the scene sideways, nearer things faster. 0 stands still.
struct RoadScenery: View, Animatable {
    var palette: RoadPalette
    /// Where the land meets the sky, from the top.
    var horizon: CGFloat = 0.62
    var roadHeight: CGFloat = 54
    /// Space under the road, for content that overlaps the scene.
    var bottomInset: CGFloat = 0
    var seed: Int = 1
    var travel: Double = 0

    var animatableData: Double {
        get { travel }
        set { travel = newValue }
    }

    var body: some View {
        Canvas(opaque: true, rendersAsynchronously: false) { context, size in
            let roadTop = size.height - bottomInset - roadHeight
            let line = min(size.height * horizon, roadTop - 10)
            drawSky(context, size, line)
            drawRidge(context, size, base: line + 10, height: size.height * 0.20, step: 46, speed: 0.15, layer: 1, color: palette.far, snow: true)
            drawRidge(context, size, base: line + 22, height: size.height * 0.12, step: 34, speed: 0.35, layer: 2, color: palette.mid, snow: false)
            drawRidge(context, size, base: line + 34, height: size.height * 0.06, step: 26, speed: 0.6, layer: 3, color: palette.near, snow: false)
            drawGround(context, size, from: line + 30, roadTop: roadTop)
            drawTrees(context, size, base: roadTop - 4)
            drawRoad(context, size, top: roadTop)
        }
        .accessibilityHidden(true)
    }

    private func noise(_ n: Int, _ layer: Int) -> Double {
        let v = sin(Double(n) * 12.9898 + Double(layer * 37 + seed * 101) * 78.233) * 43_758.5453
        return v - v.rounded(.down)
    }

    private func drawSky(_ context: GraphicsContext, _ size: CGSize, _ line: CGFloat) {
        context.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .linearGradient(Gradient(colors: [palette.skyTop, palette.skyBottom]),
                                           startPoint: .zero, endPoint: CGPoint(x: 0, y: line + 24)))
        if palette.isNight {
            for i in 0..<70 {
                let r = 0.5 + noise(i, 9) * 1.1
                let dot = CGRect(x: noise(i, 7) * size.width, y: noise(i, 8) * line * 0.85, width: r * 2, height: r * 2)
                context.fill(Path(ellipseIn: dot), with: .color(.white.opacity(0.25 + noise(i, 10) * 0.6)))
            }
        }
        let center = CGPoint(x: size.width * 0.78, y: line * (palette.isNight ? 0.30 : 0.72))
        let glow: CGFloat = palette.isNight ? 70 : 130
        context.fill(Path(ellipseIn: CGRect(x: center.x - glow, y: center.y - glow, width: glow * 2, height: glow * 2)),
                     with: .radialGradient(Gradient(colors: [palette.sun.opacity(0.55), palette.sun.opacity(0)]),
                                           center: center, startRadius: 0, endRadius: glow))
        let disc: CGFloat = palette.isNight ? 13 : 20
        context.fill(Path(ellipseIn: CGRect(x: center.x - disc, y: center.y - disc, width: disc * 2, height: disc * 2)),
                     with: .color(palette.sun.opacity(0.92)))
    }

    private func drawRidge(
        _ context: GraphicsContext, _ size: CGSize, base: CGFloat, height: CGFloat,
        step: CGFloat, speed: Double, layer: Int, color: Color, snow: Bool
    ) {
        let shift = CGFloat(travel * speed) * size.width
        let firstIndex = Int((shift / step).rounded(.down)) - 1
        let count = Int(size.width / step) + 4
        let points = (0..<count).map { i -> CGPoint in
            let n = firstIndex + i
            // Peaks and dips take turns, so the line reads as mountains.
            let lift = n.isMultiple(of: 2) ? 0.55 + noise(n, layer) * 0.45 : noise(n, layer) * 0.45
            return CGPoint(x: CGFloat(n) * step - shift, y: base - height * lift)
        }
        var path = Path()
        path.move(to: CGPoint(x: points[0].x, y: size.height))
        points.forEach { path.addLine(to: $0) }
        path.addLine(to: CGPoint(x: points[count - 1].x, y: size.height))
        path.closeSubpath()
        context.fill(path, with: .linearGradient(Gradient(colors: [color, color.opacity(0.86)]),
                                                 startPoint: CGPoint(x: 0, y: base - height), endPoint: CGPoint(x: 0, y: base)))
        for i in 1..<(count - 1) where points[i].y < points[i - 1].y && points[i].y < points[i + 1].y {
            let p = points[i], a = points[i - 1], b = points[i + 1]
            func toward(_ q: CGPoint, _ t: CGFloat) -> CGPoint { CGPoint(x: p.x + (q.x - p.x) * t, y: p.y + (q.y - p.y) * t) }
            // The side away from the sun.
            var shade = Path()
            shade.move(to: p)
            shade.addLine(to: a)
            shade.addLine(to: CGPoint(x: p.x - step * 0.12, y: max(a.y, b.y)))
            shade.closeSubpath()
            context.fill(shade, with: .color(.black.opacity(0.13)))
            if snow, base - p.y > height * 0.68 {
                var cap = Path()
                cap.move(to: p)
                cap.addLine(to: toward(a, 0.34))
                cap.addLine(to: CGPoint(x: p.x - step * 0.10, y: p.y + (a.y - p.y) * 0.24))
                cap.addLine(to: CGPoint(x: p.x + step * 0.04, y: p.y + (b.y - p.y) * 0.38))
                cap.addLine(to: toward(b, 0.28))
                cap.closeSubpath()
                context.fill(cap, with: .color(.white.opacity(palette.isNight ? 0.28 : 0.72)))
            }
        }
    }

    private func drawGround(_ context: GraphicsContext, _ size: CGSize, from top: CGFloat, roadTop: CGFloat) {
        var hill = Path()
        hill.move(to: CGPoint(x: 0, y: size.height))
        for x in stride(from: CGFloat(0), through: size.width + 8, by: 8) {
            let wave = sin(Double(x) / 74 + travel * 5 + Double(seed)) * 5 + sin(Double(x) / 31 + travel * 8) * 2
            hill.addLine(to: CGPoint(x: x, y: top + 8 + CGFloat(wave)))
        }
        hill.addLine(to: CGPoint(x: size.width, y: size.height))
        hill.closeSubpath()
        context.fill(hill, with: .linearGradient(Gradient(colors: [palette.ground, palette.ground.opacity(0.7)]),
                                                 startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: size.height)))
    }

    private func drawTrees(_ context: GraphicsContext, _ size: CGSize, base: CGFloat) {
        let step: CGFloat = 23
        let shift = CGFloat(travel) * size.width
        let first = Int((shift / step).rounded(.down)) - 1
        for n in first...(first + Int(size.width / step) + 3) where noise(n, 5) > 0.42 {
            let height = 13 + CGFloat(noise(n, 6)) * 19
            let x = CGFloat(n) * step - shift + CGFloat(noise(n, 4)) * 10
            let y = base - CGFloat(noise(n, 3)) * 9
            for tier in 0..<3 {
                let t = CGFloat(tier)
                let half = height * (0.15 + 0.07 * t)
                let bottom = y - height * (0.56 - 0.24 * t)
                var tree = Path()
                tree.move(to: CGPoint(x: x, y: bottom - height * 0.44))
                tree.addLine(to: CGPoint(x: x - half, y: bottom))
                tree.addLine(to: CGPoint(x: x + half, y: bottom))
                tree.closeSubpath()
                context.fill(tree, with: .color(palette.near.opacity(0.94)))
            }
        }
    }

    private func drawRoad(_ context: GraphicsContext, _ size: CGSize, top: CGFloat) {
        context.fill(Path(CGRect(x: 0, y: top, width: size.width, height: size.height - top)),
                     with: .linearGradient(Gradient(colors: [palette.road, palette.road.opacity(0.9)]),
                                           startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: size.height)))
        context.fill(Path(CGRect(x: 0, y: top + 2, width: size.width, height: 1.5)), with: .color(.white.opacity(0.45)))
        let dash: CGFloat = 30, gap: CGFloat = 24
        let shift = (CGFloat(travel) * size.width * 1.4).truncatingRemainder(dividingBy: dash + gap)
        for x in stride(from: -shift - dash, to: size.width + dash, by: dash + gap) {
            context.fill(Path(roundedRect: CGRect(x: x, y: top + roadHeight * 0.66, width: dash, height: 3), cornerRadius: 1.5),
                         with: .color(Color(hex: "#F4D35E").opacity(0.85)))
        }
    }
}

// MARK: - Car

/// The selected car, facing the way it is driving.
struct RoadCar: View {
    let vehicle: VehicleProfile?
    var width: CGFloat = 170

    var body: some View {
        Group {
            if let vehicle, let cutout = VehicleCutout.image(for: vehicle.id) {
                Image(uiImage: cutout)
                    .resizable()
                    .scaledToFit()
                    .frame(width: width * 0.94, height: width * 0.48, alignment: .bottom)
            } else if let vehicle, let asset = VehicleArtwork.assetName(for: vehicle) {
                // The studio pictures are square with the car across the middle.
                Image(asset)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: width * 0.48)
                    .clipped()
                    .scaleEffect(x: -1)
            } else {
                Image(systemName: "car.side.fill")
                    .resizable()
                    .scaledToFit()
                    .frame(width: width * 0.74)
                    .foregroundStyle(.white)
            }
        }
        .background(alignment: .bottom) {
            Ellipse().fill(.black.opacity(0.42)).frame(width: width * 0.82, height: 9).blur(radius: 4)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Big figures

extension Font {
    /// The wide, heavy figures used over the landscape.
    static func roadFigure(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold).width(.expanded)
    }
}
