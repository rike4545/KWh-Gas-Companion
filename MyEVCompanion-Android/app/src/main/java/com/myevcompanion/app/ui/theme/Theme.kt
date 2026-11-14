package com.myevcompanion.app.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.material3.ColorScheme
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.myevcompanion.app.core.AppState
import com.myevcompanion.app.data.BrandStyle
import com.myevcompanion.app.data.ThemeMode

// Mirrors the iOS default "Tesla" theme (SystemTheme.swift / TeslaAppStyle.swift):
// flat near-black canvas, #1C1C1E cards, Tesla blue #3E6AE1 for actions,
// Tesla red #E31937 reserved for the floor glow and low-battery states.

object EVBrand {
    val TeslaBlue = Color(0xFF3E6AE1)
    val TeslaRed = Color(0xFFE31937)
    val ChargeGreen = Color(0xFF30D158)
    val Ink = Color(0xFF171A20)

    // Rivian (iOS RivianTheme): yellow #F5B400, warm sand light surfaces, slate dark.
    val RivianYellow = Color(0xFFF5B400)
    val RivianSand = Color(0xFFF5F3EE)
    val RivianSlate = Color(0xFF14171B)
}

/** The active look. Components read this for corner radii, glows and the vehicle hero. */
val LocalBrandStyle = staticCompositionLocalOf { BrandStyle.TESLA }

private val LightColors = lightColorScheme(
    primary = EVBrand.TeslaBlue,
    onPrimary = Color.White,
    primaryContainer = Color(0xFFE3EAFB),
    onPrimaryContainer = Color(0xFF0F2459),
    secondary = Color(0xFF1F8A4C),
    onSecondary = Color.White,
    secondaryContainer = Color(0xFFDDF3E5),
    onSecondaryContainer = Color(0xFF0B2E19),
    tertiary = EVBrand.TeslaRed,
    onTertiary = Color.White,
    tertiaryContainer = Color(0xFFFDE2E5),
    onTertiaryContainer = Color(0xFF5C0A15),
    background = Color(0xFFF4F4F4),
    onBackground = EVBrand.Ink,
    surface = Color.White,
    onSurface = EVBrand.Ink,
    surfaceContainerLowest = Color.White,
    surfaceContainerLow = Color(0xFFFAFAFA),
    surfaceContainer = Color.White,
    surfaceContainerHigh = Color(0xFFF0F0F1),
    surfaceContainerHighest = Color(0xFFE8E8EA),
    surfaceVariant = Color(0xFFEDEEEF),
    onSurfaceVariant = Color(0xFF5C5E62),
    outline = Color(0xFFD4D5D8),
    outlineVariant = Color(0xFFE6E7E9)
)

private val DarkColors = darkColorScheme(
    primary = Color(0xFF6C8FF0),
    onPrimary = Color.White,
    primaryContainer = Color(0xFF1E3268),
    onPrimaryContainer = Color(0xFFDCE5FF),
    secondary = EVBrand.ChargeGreen,
    onSecondary = Color(0xFF00210E),
    secondaryContainer = Color(0xFF123D24),
    onSecondaryContainer = Color(0xFFCFF5DC),
    tertiary = Color(0xFFFF5C6E),
    onTertiary = Color.White,
    tertiaryContainer = Color(0xFF5A0F1A),
    onTertiaryContainer = Color(0xFFFFDADF),
    background = Color.Black,
    onBackground = Color(0xFFF5F5F7),
    surface = Color(0xFF1C1C1E),
    onSurface = Color(0xFFF5F5F7),
    surfaceContainerLowest = Color(0xFF0A0A0A),
    surfaceContainerLow = Color(0xFF141416),
    surfaceContainer = Color(0xFF1C1C1E),
    surfaceContainerHigh = Color(0xFF2C2C2E),
    surfaceContainerHighest = Color(0xFF3A3A3C),
    surfaceVariant = Color(0xFF2C2C2E),
    onSurfaceVariant = Color(0xFF9A9AA0),
    outline = Color(0xFF2E2E31),
    outlineVariant = Color(0xFF232326)
)

private val RivianLightColors = lightColorScheme(
    primary = Color(0xFF8A6400),          // readable yellow-brown for text and icons on sand
    onPrimary = Color.White,
    primaryContainer = Color(0xFFFFE7A8),
    onPrimaryContainer = Color(0xFF2B1F00),
    secondary = Color(0xFF3F6B4F),        // forest green
    onSecondary = Color.White,
    secondaryContainer = Color(0xFFDCEBDF),
    onSecondaryContainer = Color(0xFF0F2A19),
    tertiary = EVBrand.RivianYellow,
    onTertiary = Color.Black,
    tertiaryContainer = Color(0xFFFFEDC0),
    onTertiaryContainer = Color(0xFF2B1F00),
    background = EVBrand.RivianSand,
    onBackground = Color(0xFF1B1D1A),
    surface = Color(0xFFFBFAF7),
    onSurface = Color(0xFF1B1D1A),
    surfaceContainerLowest = Color.White,
    surfaceContainerLow = Color(0xFFF8F6F1),
    surfaceContainer = Color(0xFFFBFAF7),
    surfaceContainerHigh = Color(0xFFEDE9DF),
    surfaceContainerHighest = Color(0xFFE4DFD3),
    surfaceVariant = Color(0xFFEDE9DF),
    onSurfaceVariant = Color(0xFF615E55),
    outline = Color(0xFFD9D3C6),
    outlineVariant = Color(0xFFE6E1D6)
)

private val RivianDarkColors = darkColorScheme(
    primary = EVBrand.RivianYellow,
    onPrimary = Color.Black,
    primaryContainer = Color(0xFF4A3700),
    onPrimaryContainer = Color(0xFFFFE7A8),
    secondary = Color(0xFF8FC3A0),
    onSecondary = Color(0xFF0A2414),
    secondaryContainer = Color(0xFF24402E),
    onSecondaryContainer = Color(0xFFD3EEDC),
    tertiary = EVBrand.RivianYellow,
    onTertiary = Color.Black,
    tertiaryContainer = Color(0xFF4A3700),
    onTertiaryContainer = Color(0xFFFFE7A8),
    background = EVBrand.RivianSlate,
    onBackground = Color(0xFFF2F0EA),
    surface = Color(0xFF1D2126),
    onSurface = Color(0xFFF2F0EA),
    surfaceContainerLowest = Color(0xFF0E1013),
    surfaceContainerLow = Color(0xFF181B20),
    surfaceContainer = Color(0xFF1D2126),
    surfaceContainerHigh = Color(0xFF272C33),
    surfaceContainerHighest = Color(0xFF31373F),
    surfaceVariant = Color(0xFF272C33),
    onSurfaceVariant = Color(0xFFA9AAA4),
    outline = Color(0xFF353B43),
    outlineVariant = Color(0xFF2A2F36)
)

// MARK: Other presets, built from the iOS SystemTheme.swift tokens

/** The few numbers each iOS preset defines; the rest of the scheme is derived. */
private data class PresetTokens(
    val accent: Color,
    val onAccent: Color,
    val darkBackground: Color,
    val darkCard: Color,
    val lightBackground: Color,
    val lightCard: Color
)

private val presetTokens = mapOf(
    BrandStyle.CLASSIC to PresetTokens(
        accent = Color(0xFFFF4D5A), onAccent = Color.White,
        darkBackground = Color(0xFF0B0C10), darkCard = Color(0xFF21242B),
        lightBackground = Color(0xFFFFF7F7), lightCard = Color(0xFFFDF9F9)
    ),
    BrandStyle.TESSIE to PresetTokens(
        accent = Color(0xFF338FFA), onAccent = Color.White,
        darkBackground = Color(0xFF020611), darkCard = Color(0xFF141A24),
        lightBackground = Color(0xFFEFF7FF), lightCard = Color(0xFFF2F9FF)
    ),
    BrandStyle.MODERN to PresetTokens(
        accent = Color(0xFFC9A84F), onAccent = Color.Black,
        darkBackground = Color(0xFF0B0D0F), darkCard = Color(0xFF292E36),
        lightBackground = Color(0xFFF6F5F1), lightCard = Color(0xFFF3F4F6)
    ),
    BrandStyle.ORANGE to PresetTokens(
        accent = Color(0xFFF07A45), onAccent = Color.White,
        darkBackground = Color(0xFF15110F), darkCard = Color(0xFF2B2624),
        lightBackground = Color(0xFFFFF7F2), lightCard = Color(0xFFFFFEFD)
    ),
    BrandStyle.SPROUT to PresetTokens(
        accent = Color(0xFFD9774B), onAccent = Color.White,
        darkBackground = Color(0xFF1F2120), darkCard = Color(0xFF282B29),
        lightBackground = Color(0xFFF7F3EA), lightCard = Color(0xFFFFFCF6)
    )
)

/**
 * Accent as text/icon colour. A light accent (Modern gold, Rivian yellow) is darkened
 * on light surfaces until it reads, matching iOS `Color.readableTint`.
 */
fun Color.readableOnLight(): Color =
    if (luminance() > 0.28f) lerp(this, Color.Black, 0.28f) else this

private fun presetScheme(t: PresetTokens, dark: Boolean): ColorScheme {
    return if (dark) {
        val onSurface = Color(0xFFF3F3F5)
        darkColorScheme(
            primary = t.accent,
            onPrimary = t.onAccent,
            primaryContainer = lerp(t.darkCard, t.accent, 0.30f),
            onPrimaryContainer = onSurface,
            secondary = EVBrand.ChargeGreen,
            onSecondary = Color(0xFF00210E),
            secondaryContainer = Color(0xFF123D24),
            onSecondaryContainer = Color(0xFFCFF5DC),
            tertiary = t.accent,
            onTertiary = t.onAccent,
            tertiaryContainer = lerp(t.darkCard, t.accent, 0.30f),
            onTertiaryContainer = onSurface,
            background = t.darkBackground,
            onBackground = onSurface,
            surface = t.darkCard,
            onSurface = onSurface,
            surfaceContainerLowest = t.darkBackground,
            surfaceContainerLow = lerp(t.darkBackground, t.darkCard, 0.6f),
            surfaceContainer = t.darkCard,
            surfaceContainerHigh = lerp(t.darkCard, Color.White, 0.07f),
            surfaceContainerHighest = lerp(t.darkCard, Color.White, 0.12f),
            surfaceVariant = lerp(t.darkCard, Color.White, 0.07f),
            onSurfaceVariant = Color(0xFFA2A3A8),
            outline = lerp(t.darkCard, Color.White, 0.14f),
            outlineVariant = lerp(t.darkCard, Color.White, 0.08f)
        )
    } else {
        val ink = Color(0xFF17181C)
        val readable = t.accent.readableOnLight()
        lightColorScheme(
            primary = readable,
            onPrimary = if (readable.luminance() > 0.5f) Color.Black else Color.White,
            primaryContainer = lerp(t.lightCard, t.accent, 0.18f),
            onPrimaryContainer = ink,
            secondary = Color(0xFF1F8A4C),
            onSecondary = Color.White,
            secondaryContainer = Color(0xFFDDF3E5),
            onSecondaryContainer = Color(0xFF0B2E19),
            tertiary = readable,
            onTertiary = Color.White,
            tertiaryContainer = lerp(t.lightCard, t.accent, 0.18f),
            onTertiaryContainer = ink,
            background = t.lightBackground,
            onBackground = ink,
            surface = t.lightCard,
            onSurface = ink,
            surfaceContainerLowest = Color.White,
            surfaceContainerLow = lerp(t.lightBackground, t.lightCard, 0.5f),
            surfaceContainer = t.lightCard,
            surfaceContainerHigh = lerp(t.lightBackground, Color.Black, 0.04f),
            surfaceContainerHighest = lerp(t.lightBackground, Color.Black, 0.08f),
            surfaceVariant = lerp(t.lightBackground, Color.Black, 0.04f),
            onSurfaceVariant = Color(0xFF5E6066),
            outline = lerp(t.lightBackground, Color.Black, 0.14f),
            outlineVariant = lerp(t.lightBackground, Color.Black, 0.08f)
        )
    }
}

/** Roadster: track-mode cluster. Pure black, deep-red panels, hot red accent. Dark only. */
private val RoadsterColors = darkColorScheme(
    primary = Color(0xFFFF1A1A),
    onPrimary = Color.Black,
    primaryContainer = Color(0xFF3A0808),
    onPrimaryContainer = Color(0xFFFFDAD6),
    secondary = Color(0xFFFF6B5E),
    onSecondary = Color.Black,
    secondaryContainer = Color(0xFF3A0808),
    onSecondaryContainer = Color(0xFFFFDAD6),
    tertiary = Color(0xFFFF1A1A),
    onTertiary = Color.Black,
    tertiaryContainer = Color(0xFF3A0808),
    onTertiaryContainer = Color(0xFFFFDAD6),
    background = Color(0xFF050000),
    onBackground = Color(0xFFF5F0EF),
    surface = Color(0xFF120202),
    onSurface = Color(0xFFF5F0EF),
    surfaceContainerLowest = Color(0xFF050000),
    surfaceContainerLow = Color(0xFF0C0101),
    surfaceContainer = Color(0xFF120202),
    surfaceContainerHigh = Color(0xFF1C0404),
    surfaceContainerHighest = Color(0xFF260606),
    surfaceVariant = Color(0xFF1C0404),
    onSurfaceVariant = Color(0xFFD9A29C),
    outline = Color(0xFF6B1414),
    outlineVariant = Color(0xFF3A0A0A)
)

// MARK: Component tokens

/**
 * Per-theme styling the Material scheme doesn't carry. Mirrors the iOS theme specs:
 * corner radius, hairline colour, the glow pooling at the top of the screen, and the
 * light under the car on the vehicle hero.
 */
data class BrandTokens(
    val style: BrandStyle,
    val cardCorner: Dp,
    val hairline: Color,
    /** Glow at the top of the canvas (dark mode); null for none. */
    val backdropGlow: Color?,
    /** Light under the car (dark mode); null means a neutral ground shadow. */
    val floorGlow: Color?,
    /** Rivian uses its own card-style vehicle hero; every other preset uses the Tesla layout. */
    val cardStyleHero: Boolean
)

val LocalBrandTokens = staticCompositionLocalOf {
    BrandTokens(BrandStyle.TESLA, 18.dp, Color.White.copy(alpha = 0.07f), EVBrand.TeslaRed.copy(alpha = 0.18f), EVBrand.TeslaRed.copy(alpha = 0.32f), false)
}

private fun brandTokens(style: BrandStyle, dark: Boolean): BrandTokens {
    val hairline = if (dark) Color.White.copy(alpha = 0.07f) else Color.Black.copy(alpha = 0.07f)
    val accent = presetTokens[style]?.accent
    return when (style) {
        BrandStyle.TESLA -> BrandTokens(style, 18.dp, hairline,
            EVBrand.TeslaRed.copy(alpha = 0.24f).takeIf { dark }, EVBrand.TeslaRed.copy(alpha = 0.36f).takeIf { dark }, false)
        BrandStyle.RIVIAN -> BrandTokens(style, 22.dp, hairline,
            EVBrand.RivianYellow.copy(alpha = 0.16f).takeIf { dark }, null, true)
        BrandStyle.ROADSTER -> BrandTokens(style, 4.dp, Color(0xFFFF1A1A).copy(alpha = 0.38f),
            Color(0xFFFF1A1A).copy(alpha = 0.22f), Color(0xFFFF1A1A).copy(alpha = 0.34f), false)
        BrandStyle.SPROUT -> BrandTokens(style, 20.dp, hairline,
            accent!!.copy(alpha = 0.12f).takeIf { dark }, accent.copy(alpha = 0.30f).takeIf { dark }, false)
        BrandStyle.CLASSIC, BrandStyle.TESSIE, BrandStyle.MODERN, BrandStyle.ORANGE -> BrandTokens(
            style,
            if (style == BrandStyle.CLASSIC) 18.dp else 16.dp,
            hairline,
            accent!!.copy(alpha = 0.22f).takeIf { dark },
            accent.copy(alpha = 0.36f).takeIf { dark },
            false
        )
    }
}

/** Blends the theme accent into card and container surfaces. */
private fun ColorScheme.withAccentWash(dark: Boolean): ColorScheme {
    val light = if (dark) 0.07f else 0.04f
    val strong = if (dark) 0.13f else 0.08f
    return copy(
        surface = lerp(surface, primary, light),
        surfaceContainer = lerp(surfaceContainer, primary, light),
        surfaceContainerLow = lerp(surfaceContainerLow, primary, light),
        surfaceContainerHigh = lerp(surfaceContainerHigh, primary, strong),
        surfaceContainerHighest = lerp(surfaceContainerHighest, primary, strong),
        surfaceVariant = lerp(surfaceVariant, primary, strong),
        outlineVariant = lerp(outlineVariant, primary, 0.18f)
    )
}

@Composable
fun MyEVCompanionTheme(
    appState: AppState,
    content: @Composable () -> Unit
) {
    val themeMode by appState.appearance.themeMode.collectAsState()
    val brandStyle by appState.appearance.brandStyle.collectAsState()
    val systemDark = isSystemInDarkTheme()
    // Roadster's palette is black-and-red only, so it always runs dark (as on iOS).
    val useDark = brandStyle == BrandStyle.ROADSTER || when (themeMode) {
        ThemeMode.DARK -> true
        ThemeMode.LIGHT -> false
        ThemeMode.SYSTEM -> systemDark
    }

    val colors = when (brandStyle) {
        BrandStyle.TESLA -> if (useDark) DarkColors else LightColors
        BrandStyle.RIVIAN -> if (useDark) RivianDarkColors else RivianLightColors
        BrandStyle.ROADSTER -> RoadsterColors
        else -> presetScheme(presetTokens.getValue(brandStyle), useDark)
    }

    // Wash card surfaces with the theme colour so every screen carries the theme,
    // not only the accents. Roadster's panels are already deep red.
    val themed = if (brandStyle == BrandStyle.ROADSTER) colors else colors.withAccentWash(useDark)

    CompositionLocalProvider(
        LocalBrandStyle provides brandStyle,
        LocalBrandTokens provides brandTokens(brandStyle, useDark)
    ) {
        MaterialTheme(
            colorScheme = themed,
            typography = if (brandStyle == BrandStyle.RIVIAN) RivianTypography else Typography,
            content = content
        )
    }
}
