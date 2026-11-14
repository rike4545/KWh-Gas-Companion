package com.myevcompanion.app.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.graphics.Color
import com.myevcompanion.app.core.AppState
import com.myevcompanion.app.data.ThemeMode

// Mirrors the iOS default "Tesla" theme (SystemTheme.swift / TeslaAppStyle.swift):
// flat near-black canvas, #1C1C1E cards, Tesla blue #3E6AE1 for actions,
// Tesla red #E31937 reserved for the floor glow and low-battery states.

object EVBrand {
    val TeslaBlue = Color(0xFF3E6AE1)
    val TeslaRed = Color(0xFFE31937)
    val ChargeGreen = Color(0xFF30D158)
    val Ink = Color(0xFF171A20)
}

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

    MaterialTheme(
        colorScheme = if (useDark) DarkColors else LightColors,
        typography = Typography,
        content = content
    )
}
