//
//  TeslaAppStyle.swift
//  KWh Gas Companion
//
//  Reusable building blocks borrowed from the Tesla app's visual language:
//  a flat near-black canvas with a faint red floor glow, a hero "stage" with the
//  vehicle name and a battery pill, big titled list rows with grey subtitles,
//  and a row of icon-over-label quick actions.
//
//  Everything here reads colours from the active `AppThemeSpec`, so the other
//  themes (Rivian, Sprout, …) keep working if these views are used under them.
//

import SwiftUI

// MARK: - Floor glow background

/// Faint red light pooling at the top of the screen, like the Tesla app's
/// vehicle page. Dark mode only.
struct TeslaFloorGlow: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        // Light mode gets no glow: it is clipped by the navigation bar and shows as a hard-edged pink band.
        if scheme == .dark {
            RadialGradient(
                colors: [Color(hex: "#E31937").opacity(0.20), .clear],
                center: .top,
                startRadius: 0,
                endRadius: 420
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

// MARK: - Battery pill

/// Battery glyph + percentage, e.g. "▮▮▮▯ 78%". Pass `nil` when the level is unknown.
struct TeslaBatteryPill: View {
    let percent: Int?
    var caption: String? = nil

    @Environment(\.colorScheme) private var scheme

    private var fraction: CGFloat {
        guard let percent else { return 0 }
        return CGFloat(min(max(percent, 0), 100)) / 100
    }

    private var fill: Color {
        guard let percent else { return .secondary }
        return percent <= 20 ? Color(hex: "#E31937") : (scheme == .dark ? .white : Color(hex: "#171A20"))
    }

    var body: some View {
        HStack(spacing: 8) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.primary.opacity(0.16))
                    .frame(width: 30, height: 14)
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(fill)
                    .frame(width: max(2, 26 * fraction), height: 10)
                    .padding(.leading, 2)
            }
            .overlay(alignment: .trailing) {
                RoundedRectangle(cornerRadius: 1, style: .continuous)
                    .fill(Color.primary.opacity(0.3))
                    .frame(width: 2, height: 6)
                    .offset(x: 3)
            }
            .padding(.trailing, 3)

            Text(percent.map { "\($0)%" } ?? "—")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()

            if let caption {
                Text(caption)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(percent.map { "Battery \($0) percent" } ?? "Battery level unknown")
    }
}

// MARK: - Range bar

/// Full-width state-of-charge bar under the hero range figure, like the Tesla app's
/// range readout. Red at 20% and below, green while fast charging, otherwise the
/// primary ink colour so it stays calm on the black canvas.
struct TeslaRangeBar: View {
    let percent: Double
    var isCharging: Bool = false

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var fraction: CGFloat { CGFloat(min(max(percent, 0), 100) / 100) }

    private var fill: Color {
        if percent <= 20 { return Color(hex: "#E31937") }
        if isCharging { return Color(hex: "#30D158") }
        return scheme == .dark ? Color.white.opacity(0.92) : Color(hex: "#171A20")
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(scheme == .dark ? 0.14 : 0.09))
                Capsule()
                    .fill(fill)
                    .frame(width: max(6, geo.size.width * fraction))
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.6), value: fraction)
            }
        }
        .frame(height: 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Battery \(Int(percent.rounded())) percent")
    }
}

// MARK: - Hero stage

/// Vehicle name, battery pill and a status line over a red floor glow.
/// `artwork` is whatever should sit centre-stage (avatar photo, SF Symbol, …).
struct TeslaHeroStage<Artwork: View>: View {
    let title: String
    let status: String
    let batteryPercent: Int?
    let batteryCaption: String?
    @ViewBuilder var artwork: Artwork

    @Environment(\.appThemeBox) private var themeBox
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let theme = themeBox.base
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.title2.weight(.semibold))
                    .lineLimit(2)
                TeslaBatteryPill(percent: batteryPercent, caption: batteryCaption)
                Text(status)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            ZStack {
                if scheme == .dark {
                    Ellipse()
                        .fill(
                            RadialGradient(
                                colors: [Color(hex: "#E31937").opacity(0.42), .clear],
                                center: .center,
                                startRadius: 0,
                                endRadius: 120
                            )
                        )
                        .frame(width: 260, height: 50)
                        .offset(y: 50)
                        .accessibilityHidden(true)
                }

                artwork
                    .frame(maxWidth: .infinity)
            }
            .frame(minHeight: 130)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(theme.spacing + 4)
        .background(
            RoundedRectangle(cornerRadius: theme.corner + 4, style: .continuous)
                .fill(theme.cardBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: theme.corner + 4, style: .continuous)
                        .strokeBorder(theme.separator, lineWidth: 1)
                )
        )
    }
}

// MARK: - List row

/// Tesla-style row: no icon chip, a large title with a grey subtitle underneath,
/// a thin leading glyph and a quiet chevron. Use inside a `NavigationLink` with
/// `.buttonStyle(.plain)`.
struct TeslaListRow: View {
    let title: String
    let subtitle: String
    let systemImage: String
    var showsChevron: Bool = true

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: systemImage)
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(.secondary)
                .frame(width: 28)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(.body, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 8)

            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Quick actions

/// One cell of the quick-action bar: outlined, icon over label.
struct TeslaQuickActionLabel: View {
    let title: String
    let systemImage: String

    @Environment(\.appThemeBox) private var themeBox

    var body: some View {
        let theme = themeBox.base
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(.primary)
            Text(title)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 76)
        .background(
            RoundedRectangle(cornerRadius: theme.corner, style: .continuous)
                .strokeBorder(theme.separator, lineWidth: 1.2)
        )
        .contentShape(RoundedRectangle(cornerRadius: theme.corner, style: .continuous))
    }
}

/// Bare quick action as in the Tesla app (Flash / Honk / Start / Homelink): a thin icon over a
/// small grey label, no circle or outline.
struct TeslaBareActionLabel: View {
    let title: String
    let systemImage: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(.primary)
                .frame(height: 30)
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
    }
}

/// Section label in the Tesla style: small, uppercase, widely tracked.
struct TeslaSectionLabel: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title.uppercased())
            .font(.caption.weight(.semibold))
            .tracking(1.2)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)
    }
}
