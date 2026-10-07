//
//  TeslaMateComponents.swift
//  KWh Gas Companion
//
//  Small brand-aware building blocks shared by the TeslaMate screens.
//

import SwiftUI

// MARK: - Preferences

/// Reads unit and cost preferences once so every TeslaMate screen agrees.
struct TMPrefs: DynamicProperty {
    @AppStorage("teslamate.home_rate") var homeRate: Double = 0.15
    @AppStorage("teslamate.gas_price") var gasPrice: Double = 3.80
    @AppStorage("teslamate.ice_mpg") var iceMPG: Double = 28
    @AppStorage("teslamate.fallback_wh_km") var fallbackWhPerKm: Double = 160

    var costSettings: TMCostSettings {
        TMCostSettings(homeRatePerKWh: homeRate, gasPricePerGallon: gasPrice, iceMPG: iceMPG, fallbackWhPerKm: fallbackWhPerKm)
    }
}

// MARK: - Metric tile

struct TMMetricTile: View {
    @Environment(\.brandTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    let title: String
    let value: String
    var systemImage: String? = nil
    var caption: String? = nil
    var tint: Color? = nil
    /// Muted card colour used when the Sprout look is active. Ignored by other themes.
    var swatch: SproutPalette.Swatch? = nil

    var body: some View {
        let t = theme.tokens
        let colored = theme.usesSproutCards ? swatch : nil
        let primary = colored == nil ? t.textPrimary : SproutPalette.textOnSwatch(scheme)
        let secondary = colored == nil ? t.textSecondary : SproutPalette.secondaryTextOnSwatch(scheme)
        let tertiary = colored == nil ? t.textTertiary : SproutPalette.secondaryTextOnSwatch(scheme)
        let corner: CGFloat = colored == nil ? 14 : 20
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(colored == nil ? (tint ?? t.accent) : primary)
                }
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(secondary)
                    .lineLimit(1)
                if colored != nil, let tint {
                    // Swatch cards keep ink text for contrast; show the status colour as a dot.
                    Circle()
                        .fill(tint)
                        .overlay(Circle().strokeBorder(primary.opacity(0.6), lineWidth: 1))
                        .frame(width: 8, height: 8)
                }
            }
            Text(value)
                .font(.headline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let caption {
                Text(caption)
                    .font(.caption2)
                    .foregroundStyle(tertiary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(colored == nil ? 12 : 14)
        .background(RoundedRectangle(cornerRadius: corner, style: .continuous).fill(colored?.fill(scheme) ?? t.cardBGElevated))
        .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(colored == nil ? t.border : .clear, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

struct TMTileGrid<Content: View>: View {
    var columns: Int = 2
    @ViewBuilder var content: Content

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 10) {
            content
        }
    }
}

// MARK: - Battery bar

/// Horizontal battery gauge with an optional charge-limit marker, Tesla-app style.
struct TMBatteryBar: View {
    @Environment(\.brandTheme) private var theme
    let level: Double
    var limit: Double? = nil
    var charging: Bool = false
    var height: CGFloat = 14

    private var fill: Color {
        if charging { return theme.tokens.success }
        if level <= 10 { return theme.tokens.danger }
        if level <= 20 { return theme.tokens.warning }
        return theme.tokens.success
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(theme.tokens.textTertiary.opacity(0.25))
                Capsule()
                    .fill(fill.gradient)
                    .frame(width: max(height, w * min(1, max(0, level / 100))))
                if let limit {
                    Rectangle()
                        .fill(theme.tokens.textPrimary.opacity(0.7))
                        .frame(width: 2, height: height + 6)
                        .offset(x: w * min(1, limit / 100) - 1)
                }
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel("Battery \(Int(level)) percent" + (limit.map { ", limit \(Int($0)) percent" } ?? ""))
    }
}

// MARK: - Section header with navigation

struct TMSectionHeader: View {
    @Environment(\.brandTheme) private var theme
    let title: String
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.tokens.accent)
            }
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.tokens.textSecondary)
                .textCase(.uppercase)
                .tracking(0.5)
            Spacer()
        }
        .padding(.horizontal, 4)
        .padding(.top, 6)
    }
}

// MARK: - Nav card

struct TMNavCard: View {
    @Environment(\.brandTheme) private var theme
    let title: String
    let subtitle: String
    let systemImage: String
    var tint: Color? = nil

    var body: some View {
        let t = theme.tokens
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(tint ?? t.accent)
                .frame(width: 40, height: 40)
                .background(Circle().fill((tint ?? t.accent).opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(t.textPrimary)
                Text(subtitle).font(.caption).foregroundStyle(t.textSecondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(t.textTertiary)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(t.cardBG))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(t.border, lineWidth: 1))
        .contentShape(Rectangle())
    }
}

// MARK: - Empty / error states

struct TMMessageCard: View {
    @Environment(\.brandTheme) private var theme
    let title: String
    let message: String
    var systemImage: String = "info.circle"
    var tint: Color? = nil

    var body: some View {
        let t = theme.tokens
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(tint ?? t.accent)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(t.textPrimary)
                Text(message).font(.footnote).foregroundStyle(t.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill((tint ?? t.accent).opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder((tint ?? t.accent).opacity(0.25), lineWidth: 1))
    }
}

struct TMErrorBanner: View {
    @Environment(\.brandTheme) private var theme
    let error: TeslaMateAPIError
    var onDiagnose: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TMMessageCard(
                title: error.errorDescription ?? "Connection problem",
                message: error.recoverySuggestion ?? "Pull to refresh, or run diagnostics.",
                systemImage: "exclamationmark.triangle.fill",
                tint: theme.tokens.warning
            )
            if let onDiagnose {
                Button(action: onDiagnose) {
                    Label("Run connection diagnostics", systemImage: "stethoscope")
                        .font(.footnote.weight(.semibold))
                }
                .padding(.leading, 4)
            }
        }
    }
}

// MARK: - Screen scaffold

/// Brand background + padded scroll content used by every TeslaMate screen.
struct TMScreen<Content: View>: View {
    @Environment(\.brandTheme) private var theme
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                content
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(theme.tokens.screenBG.ignoresSafeArea())
    }
}

// MARK: - Row helpers

extension Date {
    var tmShortDateTime: String { formatted(.dateTime.month(.abbreviated).day().hour().minute()) }
    var tmTime: String { formatted(date: .omitted, time: .shortened) }
    var tmDayTitle: String {
        if Calendar.current.isDateInToday(self) { return "Today" }
        if Calendar.current.isDateInYesterday(self) { return "Yesterday" }
        return formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }
}

// MARK: - Day grouping

struct TMDayGroup<Item>: Identifiable {
    let day: Date
    let items: [Item]
    var id: Date { day }

    /// Groups items by calendar day, newest day first.
    static func make(_ items: [Item], date: (Item) -> Date?) -> [TMDayGroup<Item>] {
        let groups = Dictionary(grouping: items) { Calendar.current.startOfDay(for: date($0) ?? .distantPast) }
        return groups.keys.sorted(by: >).map { TMDayGroup(day: $0, items: groups[$0] ?? []) }
    }
}
