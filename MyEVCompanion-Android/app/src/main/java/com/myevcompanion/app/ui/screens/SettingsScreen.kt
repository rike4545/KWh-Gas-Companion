package com.myevcompanion.app.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import com.myevcompanion.app.data.BrandStyle
import com.myevcompanion.app.ui.theme.EVBrand
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.OutlinedTextField
import androidx.compose.ui.Modifier
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import com.myevcompanion.app.core.AppState
import com.myevcompanion.app.data.AiProvider
import com.myevcompanion.app.data.IosParityCatalog
import com.myevcompanion.app.data.ThemeMode
import com.myevcompanion.app.ui.components.ChipSelector
import com.myevcompanion.app.ui.components.LabeledField
import com.myevcompanion.app.ui.components.LabelPill
import com.myevcompanion.app.ui.components.MetricFlowRow
import com.myevcompanion.app.ui.components.SectionCard

@Composable
fun SettingsScreen(appState: AppState) {
    val themeMode by appState.appearance.themeMode.collectAsState()
    val brandStyle by appState.appearance.brandStyle.collectAsState()
    val hapticsEnabled by appState.uiSettings.hapticsEnabled.collectAsState()
    val showAds by appState.uiSettings.showAds.collectAsState()
    val aiSettings by appState.aiSettings.settings.collectAsState()
    val missingIosTools = IosParityCatalog.missingCalculatorTitles()

    AppScreen(
        title = "Settings",
        subtitle = "Appearance, haptics, and ads."
    ) {
        item {
            SectionCard(
                title = "Style",
                subtitle = "Choose the look of the whole app"
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    BrandStyle.entries.forEach { style ->
                        StyleOption(
                            style = style,
                            selected = brandStyle == style,
                            onClick = { appState.appearance.setBrandStyle(style) },
                            modifier = Modifier.weight(1f)
                        )
                    }
                }
            }
        }
        item {
            SectionCard(
                title = "Appearance",
                subtitle = "Light, dark, or follow your phone"
            ) {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    LabelPill(
                        text = "Light",
                        color = if (themeMode == ThemeMode.LIGHT) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.clickable { appState.appearance.setThemeMode(ThemeMode.LIGHT) }
                    )
                    LabelPill(
                        text = "Dark",
                        color = if (themeMode == ThemeMode.DARK) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.clickable { appState.appearance.setThemeMode(ThemeMode.DARK) }
                    )
                    LabelPill(
                        text = "System",
                        color = if (themeMode == ThemeMode.SYSTEM) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.clickable { appState.appearance.setThemeMode(ThemeMode.SYSTEM) }
                    )
                }
                Text(
                    text = "Theme mode is currently ${themeMode.displayName()}. Your selection is saved locally and applied immediately.",
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
        item {
            SectionCard(
                title = "AI companion",
                subtitle = "Choose the provider the bot uses and save your own API keys on this device"
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    ChipSelector(
                        label = "Provider",
                        options = AiProvider.entries.map { it.displayName },
                        selected = aiSettings.provider.displayName,
                        onSelected = { selected ->
                            AiProvider.entries.firstOrNull { it.displayName == selected }
                                ?.let(appState.aiSettings::setProvider)
                        }
                    )
                    MetricFlowRow(
                        items = listOf(
                            "Active" to aiSettings.provider.displayName,
                            "OpenAI key" to if (aiSettings.openAiApiKey.isBlank()) "Not set" else "Saved",
                            "Claude key" to if (aiSettings.anthropicApiKey.isBlank()) "Not set" else "Saved"
                        )
                    )
                    OutlinedTextField(
                        value = aiSettings.openAiApiKey,
                        onValueChange = appState.aiSettings::setOpenAiApiKey,
                        modifier = Modifier.fillMaxWidth(),
                        label = { Text("OpenAI API key") },
                        visualTransformation = PasswordVisualTransformation(),
                        singleLine = true,
                        supportingText = { Text("Used when OpenAI is selected.") }
                    )
                    LabeledField(
                        label = "OpenAI model",
                        value = aiSettings.openAiModel,
                        onValueChange = appState.aiSettings::setOpenAiModel,
                        supportingText = "Default: gpt-4.1-mini"
                    )
                    OutlinedTextField(
                        value = aiSettings.anthropicApiKey,
                        onValueChange = appState.aiSettings::setAnthropicApiKey,
                        modifier = Modifier.fillMaxWidth(),
                        label = { Text("Claude API key") },
                        visualTransformation = PasswordVisualTransformation(),
                        singleLine = true,
                        supportingText = { Text("Used when Claude is selected.") }
                    )
                    LabeledField(
                        label = "Claude model",
                        value = aiSettings.claudeModel,
                        onValueChange = appState.aiSettings::setClaudeModel,
                        supportingText = "Default: claude-3-5-haiku-20241022"
                    )
                    Text(
                        text = "Keys are saved locally on this device and are sent only to the provider you select.",
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }
        }
        item {
            SectionCard(
                title = "Tool catalog",
                subtitle = "Same calculators as My EV Companion on iPhone and iPad"
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    MetricFlowRow(
                        items = listOf(
                            "Calculators" to IosParityCatalog.coverageLabel(),
                            "Missing" to missingIosTools.size.toString(),
                            "Hubs" to IosParityCatalog.androidParityBridgeTitles.size.toString()
                        )
                    )
                    Text(
                        text = if (missingIosTools.isEmpty()) {
                            "Every calculator from the iPhone and iPad app is here, plus hubs for direct connection, widgets, and import setup."
                        } else {
                            "Coming to Android: ${missingIosTools.joinToString()}"
                        },
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }
        }
        item {
            SectionCard(
                title = "Behavior",
                subtitle = "Simple runtime toggles"
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        Text("Haptics", style = MaterialTheme.typography.titleMedium)
                        Switch(
                            checked = hapticsEnabled,
                            onCheckedChange = appState.uiSettings::setHapticsEnabled
                        )
                    }
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        Text("Show ads", style = MaterialTheme.typography.titleMedium)
                        Switch(
                            checked = showAds,
                            onCheckedChange = appState.uiSettings::setShowAds
                        )
                    }
                    Text(
                        text = "Ads appear in dedicated cards on browse-heavy screens so they stay visually separate from navigation, forms, and primary actions.",
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }
        }
    }
}

private fun ThemeMode.displayName(): String {
    val raw = name.lowercase()
    return raw.replaceFirstChar { char ->
        if (char.isLowerCase()) char.titlecase() else char.toString()
    }
}

/** A small preview swatch of each look: canvas, card, and accent. */
@Composable
private fun StyleOption(
    style: BrandStyle,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val (canvas, card, accent) = when (style) {
        BrandStyle.TESLA -> Triple(Color.Black, Color(0xFF1C1C1E), EVBrand.TeslaRed)
        BrandStyle.RIVIAN -> Triple(EVBrand.RivianSlate, Color(0xFF272C33), EVBrand.RivianYellow)
    }
    val shape = RoundedCornerShape(16.dp)
    Column(
        modifier = modifier
            .clip(shape)
            .border(
                width = if (selected) 2.dp else 1.dp,
                color = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outline,
                shape = shape
            )
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .padding(10.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(64.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(canvas)
                .padding(8.dp)
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(28.dp)
                    .clip(RoundedCornerShape(if (style == BrandStyle.RIVIAN) 10.dp else 6.dp))
                    .background(card)
            )
            Box(
                modifier = Modifier
                    .align(Alignment.BottomStart)
                    .size(width = 36.dp, height = 6.dp)
                    .clip(CircleShape)
                    .background(accent)
            )
        }
        Text(
            text = style.displayName,
            style = MaterialTheme.typography.titleMedium,
            color = MaterialTheme.colorScheme.onSurface
        )
    }
}
