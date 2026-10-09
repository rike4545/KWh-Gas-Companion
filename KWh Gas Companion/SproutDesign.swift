//
//  SproutDesign.swift
//  KWh Gas Companion
//
//  "Sprout" design language: warm muted card colours, a calm sage focus colour,
//  and pixel art used only as an accent (the Sparky mascot). Cards, buttons and
//  text stay smooth and modern.
//

import SwiftUI

// MARK: - Palette

enum SproutPalette {
    static let surfaceLight = Color(hex: "#F7F3EA")
    static let surfaceDark = Color(hex: "#1F2120")
    static let ink = Color(hex: "#2A2A28")
    static let inkSecondary = Color(hex: "#6E6A62")
    static let offWhite = Color(hex: "#F7F3EA")
    static let terracotta = Color(hex: "#D9774B")
    static let sage = Color(hex: "#7FA283")
    static let sageDeep = Color(hex: "#4F6E55")
    static let sunshine = Color(hex: "#F2C94C")

    /// Muted card colours. Give neighbouring cards different swatches so a grid
    /// reads as lively without any one colour shouting.
    enum Swatch: Int, CaseIterable, Hashable {
        case clay, lavender, slate, moss, ochre

        func fill(_ scheme: ColorScheme) -> Color {
            switch (self, scheme == .dark) {
            case (.clay, false):     return Color(hex: "#C98E80")
            case (.lavender, false): return Color(hex: "#A194B8")
            case (.slate, false):    return Color(hex: "#7E9AB2")
            case (.moss, false):     return Color(hex: "#9BA36F")
            case (.ochre, false):    return Color(hex: "#D4B478")
            case (.clay, true):      return Color(hex: "#6F4A42")
            case (.lavender, true):  return Color(hex: "#564D6B")
            case (.slate, true):     return Color(hex: "#3F5466")
            case (.moss, true):      return Color(hex: "#555B3C")
            case (.ochre, true):     return Color(hex: "#76633D")
            }
        }

        /// Swatch for the n-th card in a grid, cycling through the palette.
        static func cycling(_ index: Int) -> Swatch {
            allCases[((index % allCases.count) + allCases.count) % allCases.count]
        }
    }

    static func textOnSwatch(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? offWhite : ink
    }

    static func secondaryTextOnSwatch(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? offWhite.opacity(0.72) : ink.opacity(0.68)
    }

    /// Calm full-screen colour used by focus screens (deeper sage in dark mode).
    static func focus(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? sageDeep : sage
    }

    /// Text on `focus`. Off-white on light sage is only 2.6:1, so light mode uses
    /// ink (5.1:1); dark mode keeps off-white on deep sage (5.1:1). Use it opaque:
    /// even 0.85 opacity drops it to about 4.0:1 / 4.2:1, below AA for small text,
    /// so show hierarchy with size and weight instead.
    static func onFocus(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? offWhite : ink
    }
}

extension BrandTheme {
    /// True when the user picked the Sprout look, which turns on coloured cards.
    var usesSproutCards: Bool { style == .sprout }
}

// MARK: - Pixel sprite

/// Renders a small pixel-art sprite from rows of characters, one character per
/// pixel. Unknown characters and "." are transparent.
struct PixelSprite: View {
    let rows: [String]
    let palette: [Character: Color]

    var body: some View {
        let width = rows.map(\.count).max() ?? 1
        let height = max(rows.count, 1)
        Canvas { context, size in
            let px = min(size.width / CGFloat(width), size.height / CGFloat(height))
            let originX = (size.width - px * CGFloat(width)) / 2
            let originY = (size.height - px * CGFloat(height)) / 2
            for (y, row) in rows.enumerated() {
                for (x, char) in row.enumerated() {
                    guard let color = palette[char] else { continue }
                    // Slight overlap hides hairline seams between neighbouring pixels.
                    let rect = CGRect(x: originX + CGFloat(x) * px,
                                      y: originY + CGFloat(y) * px,
                                      width: px + 0.5, height: px + 0.5)
                    context.fill(Path(rect), with: .color(color))
                }
            }
        }
        .aspectRatio(CGFloat(width) / CGFloat(height), contentMode: .fit)
        .accessibilityHidden(true)
    }
}

// MARK: - Sparky mascot

enum SparkyMood: String, CaseIterable, Hashable {
    case idle, happy, charging, sleepy, low, driving

    var caption: String {
        switch self {
        case .idle:     return "Sparky is keeping an eye on things."
        case .happy:    return "All good. Sparky is happy."
        case .charging: return "Charging. Sparky is buzzing."
        case .sleepy:   return "The car is asleep. So is Sparky."
        case .low:      return "Battery is low. Sparky could use a charge."
        case .driving:  return "On the road. Sparky is along for the ride."
        }
    }

    /// Picks a mood from the car's live TeslaMate status.
    static func from(_ status: TMStatus?) -> SparkyMood {
        guard let status else { return .idle }
        if status.isCharging { return .charging }
        if status.isDriving { return .driving }
        if let level = status.batteryLevel, level < 20 { return .low }
        let state = status.state?.lowercased() ?? ""
        if ["asleep", "offline", "suspended"].contains(state) { return .sleepy }
        if status.pluggedIn == true || status.locked == true { return .happy }
        return .idle
    }
}

/// Sparky, a little battery with a terracotta terminal. Pixel art with a dark
/// 1 px outline; moods change the face, arms, body colour and small effects.
struct SparkyMascot: View {
    var mood: SparkyMood = .idle
    var size: CGFloat = 96

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bob = false

    var body: some View {
        ZStack {
            PixelSprite(rows: Self.rows(for: mood), palette: Self.palette(for: mood))
                .frame(width: size, height: size)
                .offset(y: bob ? -size * 0.03 : size * 0.02)
            effects
        }
        .frame(width: size * 1.3, height: size * 1.15)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: mood == .sleepy ? 2.2 : 1.1).repeatForever(autoreverses: true)) {
                bob = true
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Sparky mascot")
        .accessibilityValue(mood.caption)
    }

    @ViewBuilder
    private var effects: some View {
        switch mood {
        case .charging, .happy:
            ZStack {
                PixelSprite(rows: Self.sparkle, palette: ["y": SproutPalette.sunshine, "o": SproutPalette.ink])
                    .frame(width: size * 0.22)
                    .offset(x: -size * 0.52, y: -size * 0.32)
                PixelSprite(rows: Self.sparkle, palette: ["y": SproutPalette.sunshine, "o": SproutPalette.ink])
                    .frame(width: size * 0.16)
                    .offset(x: size * 0.54, y: -size * 0.12)
                if mood == .charging {
                    PixelSprite(rows: Self.bolt, palette: ["y": SproutPalette.sunshine, "o": SproutPalette.ink])
                        .frame(width: size * 0.24)
                        .offset(x: size * 0.46, y: -size * 0.42)
                        .opacity(bob ? 1 : 0.55)
                }
            }
        case .sleepy:
            Text("z z")
                .font(.system(size: size * 0.16, weight: .heavy, design: .monospaced))
                .foregroundStyle(SproutPalette.inkSecondary)
                .offset(x: size * 0.5, y: -size * 0.45 - (bob ? size * 0.04 : 0))
        case .low:
            PixelSprite(rows: Self.drop, palette: ["b": Color(hex: "#7E9AB2"), "o": SproutPalette.ink])
                .frame(width: size * 0.12)
                .offset(x: size * 0.48, y: -size * 0.28 + (bob ? size * 0.05 : 0))
        case .driving:
            VStack(spacing: size * 0.06) {
                Capsule().frame(width: size * 0.18, height: size * 0.04)
                Capsule().frame(width: size * 0.12, height: size * 0.04)
                Capsule().frame(width: size * 0.18, height: size * 0.04)
            }
            .foregroundStyle(SproutPalette.inkSecondary.opacity(0.7))
            .offset(x: -size * 0.6 - (bob ? size * 0.03 : 0), y: size * 0.05)
        case .idle:
            EmptyView()
        }
    }

    // MARK: Sprite data (16 × 16)

    private static func palette(for mood: SparkyMood) -> [Character: Color] {
        let body: Color
        let shade: Color
        switch mood {
        case .low:
            body = Color(hex: "#D4B478"); shade = Color(hex: "#B8955A")
        case .sleepy:
            body = Color(hex: "#9BB5A0"); shade = Color(hex: "#7C9682")
        default:
            body = Color(hex: "#8DC28F"); shade = Color(hex: "#6E9F72")
        }
        return [
            "o": SproutPalette.ink,
            "e": SproutPalette.ink,
            "b": body,
            "B": shade,
            "w": Color.white.opacity(0.75),
            "c": Color(hex: "#E59A87"),
            "t": SproutPalette.terracotta,
            "y": SproutPalette.sunshine
        ]
    }

    private static let base: [String] = [
        "......oooo......",
        "......otto......",
        "..oooooooooooo..",
        "..owwbbbbbbbbo..",
        "..owbbbbbbbbbo..",
        "..obbbbbbbbbbo..",
        "..obbebbbbebbo..",
        "..obbebbbbebbo..",
        "..obcbbbbbbcbo..",
        "..obbbebbebbbo..",
        "..obbbbeebbbbo..",
        "..obbbbbbbbbbo..",
        "..oBBBBBBBBBBo..",
        "..oooooooooooo..",
        "....oo....oo....",
        "...ooo....ooo..."
    ]

    static func rows(for mood: SparkyMood) -> [String] {
        var grid = base.map { Array($0) }
        func set(_ row: Int, _ col: Int, _ char: Character) { grid[row][col] = char }
        func face(_ row: Int, _ interior: String) {
            // Interior covers columns 3...12 (10 pixels).
            for (offset, char) in interior.enumerated() { set(row, 3 + offset, char) }
        }

        switch mood {
        case .happy, .charging:
            // Arms raised.
            set(4, 1, "o"); set(3, 1, "o"); set(2, 0, "o"); set(4, 14, "o"); set(3, 14, "o"); set(2, 15, "o")
            // Happy eyes (^ ^) and an open smile.
            face(6, "bbebbbbebb")
            face(7, "bebebbebeb")
            face(9, "bbebbbbebb")
            face(10, "bbbeeeebbb")
        case .sleepy:
            // Closed eyes, tiny mouth, arms down.
            face(6, "bbbbbbbbbb")
            face(7, "beebbbbeeb")
            face(9, "bbbbbbbbbb")
            face(10, "bbbbeebbbb")
            set(9, 1, "o"); set(10, 1, "o"); set(9, 14, "o"); set(10, 14, "o")
        case .low:
            // Worried: flat mouth, lower charge shown by the shaded bottom half.
            face(9, "bbbbbbbbbb")
            face(10, "bbbeeeebbb")
            face(11, "BBBBBBBBBB")
            set(9, 1, "o"); set(10, 1, "o"); set(9, 14, "o"); set(10, 14, "o")
        case .driving:
            // Eyes glance right, one arm waving.
            face(6, "bbbebbbbeb")
            face(7, "bbbebbbbeb")
            set(9, 1, "o"); set(10, 1, "o"); set(5, 14, "o"); set(4, 14, "o"); set(3, 15, "o")
        case .idle:
            set(9, 1, "o"); set(10, 1, "o"); set(9, 14, "o"); set(10, 14, "o")
        }
        return grid.map { String($0) }
    }

    private static let sparkle: [String] = [
        "..o..",
        ".oyo.",
        "oyyyo",
        ".oyo.",
        "..o.."
    ]

    private static let bolt: [String] = [
        "...ooo",
        "..oyyo",
        ".oyyo.",
        "oyyyyo",
        "ooyyo.",
        ".oyo..",
        ".oo..."
    ]

    private static let drop: [String] = [
        ".o.",
        "obo",
        "obo",
        ".o."
    ]
}

// MARK: - Progress pips

/// "1 of 3 done" pips: small pixel bolts, filled for completed items.
struct SproutPips: View {
    let done: Int
    let total: Int
    var size: CGFloat = 18
    var emptyColor: Color = Color.white.opacity(0.35)

    var body: some View {
        HStack(spacing: size * 0.35) {
            ForEach(0..<max(total, 0), id: \.self) { index in
                PixelSprite(
                    rows: Self.pip,
                    palette: ["o": SproutPalette.ink, "y": index < done ? SproutPalette.sunshine : emptyColor]
                )
                .frame(width: size, height: size)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(done) of \(total) done")
    }

    private static let pip: [String] = [
        "..oooo",
        ".oyyo.",
        "oyyyoo",
        "ooyyyo",
        ".oyyo.",
        "oyoo..",
        "oo...."
    ]
}

// MARK: - Swatch card background

extension View {
    /// Muted swatch card used by the Sprout look: flat colour, 20 pt corners, no border.
    func sproutSwatchCard(_ swatch: SproutPalette.Swatch, scheme: ColorScheme, cornerRadius: CGFloat = 20) -> some View {
        background(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(swatch.fill(scheme)))
    }
}
