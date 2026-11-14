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
import androidx.compose.ui.graphics.Color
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

@Composable
fun MyEVCompanionTheme(
    appState: AppState,
    content: @Composable () -> Unit
) {
    val themeMode by appState.appearance.themeMode.collectAsState()
    val systemDark = isSystemInDarkTheme()
    val useDark = when (themeMode) {
        ThemeMode.DARK -> true
        ThemeMode.LIGHT -> false
        ThemeMode.SYSTEM -> systemDark
    }

    val brandStyle by appState.appearance.brandStyle.collectAsState()
    val colors = when (brandStyle) {
        BrandStyle.TESLA -> if (useDark) DarkColors else LightColors
        BrandStyle.RIVIAN -> if (useDark) RivianDarkColors else RivianLightColors
    }

    CompositionLocalProvider(LocalBrandStyle provides brandStyle) {
        MaterialTheme(
            colorScheme = colors,
            typography = if (brandStyle == BrandStyle.RIVIAN) RivianTypography else Typography,
            content = content
        )
    }
}
