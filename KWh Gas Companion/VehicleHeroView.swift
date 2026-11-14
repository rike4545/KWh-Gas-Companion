// Copyright Bryan Carroll. Made with Love in New York. All rights reserved. 2026.

//
//  VehicleHeroView.swift
//  KWh Gas Companion
//
//  Vehicle page hero shared by the Dashboard and the Vehicles tab.
//
//  - Tesla theme: handled by the existing Tesla hero (name, battery pill, car over
//    the red floor glow, bare control bar). This file supplies the artwork lookup
//    and the stage it uses.
//  - Rivian theme: `RivianVehicleHero`, one large rounded card in warm sand / slate,
//    a big range figure with a yellow bar, and round yellow-tinted shortcuts, like
//    the Rivian app. Mirrors VehicleHero.kt on Android.
//

import SwiftUI

// MARK: - Artwork lookup

enum VehicleArtwork {
    /// Asset catalog name for a vehicle's studio artwork, Tesla or Rivian, or nil.
    static func assetName(for vehicle: VehicleProfile) -> String? {
        let raw = [vehicle.model, vehicle.name, vehicle.trim ?? ""]
            .joined(separator: " ")
            .lowercased()

        switch vehicle.detectedBrand {
        case .tesla:
            if raw.contains("roadster")                           { return "roadster" }
            if raw.contains("cyber")                              { return "cybertruck" }
            if raw.contains("model 3") || raw.contains("model3") { return "model 3" }
            if raw.contains("model y") || raw.contains("modely") { return "model y" }
            if raw.contains("model x") || raw.contains("modelx") { return "model x" }
            if raw.contains("model s") || raw.contains("models") { return "model s" }
            return "model 3"
        case .rivian:
            if raw.contains("r1t") { return "RivianR1T" }
            if raw.contains("r1s") { return "RivianR1S" }
            if raw.contains("r2")  { return "RivianR2" }
            if raw.contains("r3")  { return "RivianR3" }
            return "RivianR1S"
        case .other:
            return nil
        }
    }
}

// MARK: - Stage

/// The car centre-stage. Square art is cropped to the car band so it fills the
/// width and stays centred. Tesla theme: red floor glow in dark mode. Other themes:
/// a soft neutral ground shadow.
struct VehicleStageView: View {
    let vehicle: VehicleProfile?
    var aspectRatio: CGFloat = 1.45

    @Environment(\.colorScheme) private var scheme
    @Environment(\.appThemeBox) private var themeBox

    private var isTesla: Bool { themeBox.base is TeslaTheme }

    var body: some View {
        ZStack {
            floor
            artwork
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var floor: some View {
        if isTesla {
            if scheme == .dark {
                Ellipse()
                    .fill(RadialGradient(
                        colors: [Color(hex: "#E31937").opacity(0.45), .clear],
                        center: .center, startRadius: 0, endRadius: 120
                    ))
                    .frame(width: 260, height: 48)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 10)
                    .accessibilityHidden(true)
            }
        } else {
            Ellipse()
                .fill(RadialGradient(
                    colors: [Color.black.opacity(scheme == .dark ? 0.55 : 0.18), .clear],
                    center: .center, startRadius: 0, endRadius: 120
                ))
                .frame(width: 250, height: 30)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 14)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var artwork: some View {
        if let vehicle, let asset = VehicleArtwork.assetName(for: vehicle) {
            Image(asset)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .aspectRatio(aspectRatio, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityLabel(vehicle.displayName)
        } else if let vehicle {
            VehicleAvatarView(vehicle: vehicle, size: 140)
                .frame(maxWidth: .infinity, minHeight: 160)
        } else {
            Image(systemName: "car.side.fill")
                .font(.system(size: 84, weight: .light))
                .foregroundStyle(Color.primary.opacity(0.55))
                .frame(maxWidth: .infinity, minHeight: 160)
                .accessibilityLabel("Vehicle")
        }
    }
}

// MARK: - Rivian hero

struct VehicleHeroAction: Identifiable {
    let id = UUID()
    let title: String
    let systemImage: String
    let destination: AnyView

    init<D: View>(_ title: String, _ systemImage: String, @ViewBuilder destination: () -> D) {
        self.title = title
        self.systemImage = systemImage
        self.destination = AnyView(destination())
    }
}

enum RivianPalette {
    static let yellow = Color(hex: "#F5B400")
    static let yellowInk = Color(hex: "#5C4300")
}

struct RivianVehicleHero: View {
    let vehicle: VehicleProfile?
    let status: String
    let batteryPercent: Int?
    let rangeMiles: Int?
    var actions: [VehicleHeroAction] = []

    @Environment(\.colorScheme) private var scheme

    private var eyebrow: String {
        guard let vehicle else { return "Your garage" }
        return [vehicle.year.map { "\($0)" }, vehicle.make, vehicle.model]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private var batteryTint: Color {
        (batteryPercent ?? 100) <= 20 ? Color(hex: "#E5484D") : RivianPalette.yellow
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(eyebrow.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(1.2)
                .foregroundStyle(.secondary)

            Text(vehicle?.displayName ?? "Add a vehicle")
                .font(.largeTitle.weight(.bold))
                .lineLimit(2)
                .minimumScaleFactor(0.8)

            Text(status)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            VehicleStageView(vehicle: vehicle)
                .padding(.vertical, 6)

            rangeReadout

            if !actions.isEmpty {
                HStack(alignment: .top, spacing: 4) {
                    ForEach(actions) { action in
                        NavigationLink {
                            action.destination
                        } label: {
                            actionLabel(action)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens \(action.title)")
                    }
                }
                .padding(.top, 14)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(LinearGradient(
                    colors: scheme == .dark
                        ? [Color(hex: "#262B32"), Color(hex: "#1A1D22")]
                        : [Color(hex: "#EDE9DF"), Color(hex: "#FBFAF7")],
                    startPoint: .top,
                    endPoint: .bottom
                ))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.primary.opacity(scheme == .dark ? 0.10 : 0.08), lineWidth: 1)
        )
    }

    private var rangeReadout: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text(rangeMiles.map { "\($0)" } ?? "—")
                    .font(.system(size: 44, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                if rangeMiles != nil {
                    Text("mi")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Text(batteryPercent.map { "\($0)%" } ?? "No charge data")
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.10))
                    Capsule()
                        .fill(batteryTint)
                        .frame(width: geo.size.width * CGFloat(min(max(batteryPercent ?? 0, 0), 100)) / 100)
                }
            }
            .frame(height: 8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rangeAccessibilityLabel)
    }

    private var rangeAccessibilityLabel: String {
        let parts = [rangeMiles.map { "\($0) miles of range" }, batteryPercent.map { "battery \($0) percent" }]
            .compactMap { $0 }
        return parts.isEmpty ? "No charge data" : parts.joined(separator: ", ")
    }

    private func actionLabel(_ action: VehicleHeroAction) -> some View {
        VStack(spacing: 8) {
            Image(systemName: action.systemImage)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(scheme == .dark ? RivianPalette.yellow : RivianPalette.yellowInk)
                .frame(width: 52, height: 52)
                .background(Circle().fill(RivianPalette.yellow.opacity(scheme == .dark ? 0.18 : 0.26)))
            Text(action.title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}
