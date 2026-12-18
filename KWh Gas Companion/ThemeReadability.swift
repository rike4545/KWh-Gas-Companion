// Copyright Bryan Carroll. Made with Love in New York. All rights reserved. 2026.

//
//  ThemeReadability.swift
//  KWh Gas Companion
//
//  Small theme-aware helpers used by every preset so the shared screens look right
//  under all eight themes, not only Tesla.
//

import SwiftUI
import UIKit

// MARK: - Readable accent

extension Color {
    /// The accent as a foreground (text, icons, tint) colour. In Light Mode a light
    /// accent such as Rivian yellow or Modern gold is darkened until it reads on a
    /// near-white surface; Dark Mode and already-dark accents are unchanged. Fills
    /// (bars, capsules) should keep using the plain accent.
    var readableTint: Color {
        let base = UIColor(self)
        return Color(uiColor: UIColor { traits in
            let resolved = base.resolvedColor(with: traits)
            guard traits.userInterfaceStyle != .dark else { return resolved }
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            guard resolved.getRed(&r, green: &g, blue: &b, alpha: &a) else { return resolved }
            let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
            // Gamma-encoded weights: catches yellow, gold and orange accents.
            guard luminance > 0.5 else { return resolved }
            var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0
            guard resolved.getHue(&h, saturation: &s, brightness: &v, alpha: &a) else { return resolved }
            return UIColor(hue: h, saturation: min(1, s * 1.08), brightness: v * 0.72, alpha: a)
        })
    }
}

// MARK: - Text roles

extension AppThemeSpec {
    /// Default text tones, shared by every preset. These match the values Settings
    /// used before text roles existed, so no theme changes appearance. A preset can
    /// override either method to set its own tones.
    public func primaryText(dark: Bool) -> Color {
        dark ? Color(hex: "#F4F5F8") : Color(hex: "#15171B")
    }

    public func secondaryText(dark: Bool) -> Color {
        dark ? Color(hex: "#A2A8B5") : Color(hex: "#616A78")
    }
}

// MARK: - Vehicle floor light

extension AppThemeSpec {
    /// Light pooling under the car on the vehicle hero. Tesla and Roadster use their
    /// red; Rivian uses a neutral ground shadow (nil); other presets use their own
    /// accent. Light Mode always uses the neutral shadow.
    func vehicleFloorGlow(for scheme: ColorScheme) -> Color? {
        guard scheme == .dark else { return nil }
        if self is TeslaTheme    { return Color(hex: "#E31937").opacity(0.45) }
        if self is RoadsterTheme { return Color(hex: "#FF1A1A").opacity(0.45) }
        if self is RivianTheme   { return nil }
        return accent.opacity(0.35)
    }
}
