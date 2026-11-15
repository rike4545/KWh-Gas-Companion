package com.myevcompanion.app.ui.components

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.myevcompanion.app.ui.theme.EVBrand
import com.myevcompanion.app.ui.theme.LocalBrandTokens

/** One shortcut under the car (Tesla: bare icon + label; Rivian: round tinted button). */
data class VehicleAction(
    val label: String,
    val icon: ImageVector,
    val onClick: () -> Unit
)

/**
 * Vehicle page hero.
 *
 * Tesla: no card. Name, battery pill and status on the canvas, the car centre-stage
 * over a red floor glow, then a row of bare icon shortcuts, as in the Tesla app.
 *
 * Rivian: one large rounded card in warm sand / slate, yellow range bar, and round
 * yellow-tinted shortcut buttons, closer to the Rivian app.
 */
@Composable
fun VehicleHero(
    name: String,
    subtitle: String,
    artRes: Int,
    batteryPercent: Int?,
    rangeMiles: Int?,
    status: String,
    actions: List<VehicleAction> = emptyList(),
    modifier: Modifier = Modifier
) {
    // Rivian gets its card-style hero; every other preset uses the Tesla-app layout
    // (as on iOS), coloured by its own tokens.
    if (LocalBrandTokens.current.cardStyleHero) {
        RivianVehicleHero(name, subtitle, artRes, batteryPercent, rangeMiles, status, actions, modifier)
    } else {
        TeslaVehicleHero(name, artRes, batteryPercent, rangeMiles, status, actions, modifier)
    }
}

// MARK: Tesla

@Composable
private fun TeslaVehicleHero(
    name: String,
    artRes: Int,
    batteryPercent: Int?,
    rangeMiles: Int?,
    status: String,
    actions: List<VehicleAction>,
    modifier: Modifier
) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = 4.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Text(
            text = name,
            style = MaterialTheme.typography.displayLarge,
            color = MaterialTheme.colorScheme.onBackground
        )
        TeslaBatteryPill(percent = batteryPercent, rangeMiles = rangeMiles)
        Text(
            text = status,
            style = MaterialTheme.typography.bodyLarge,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
        VehicleStage(
            artRes = artRes,
            modifier = Modifier.padding(top = 8.dp),
            height = 230
        )
        if (actions.isNotEmpty()) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 6.dp),
                horizontalArrangement = Arrangement.SpaceEvenly
            ) {
                actions.forEach { action ->
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(14.dp))
                            .clickable(role = Role.Button, onClick = action.onClick)
                            .padding(vertical = 10.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Icon(
                            imageVector = action.icon,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.primary,
                            modifier = Modifier.size(26.dp)
                        )
                        Text(
                            text = action.label,
                            style = MaterialTheme.typography.labelMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                }
            }
        }
    }
}

/** Battery glyph, percentage and range, e.g. "▮▮▮▯ 78%  243 mi". */
@Composable
private fun TeslaBatteryPill(percent: Int?, rangeMiles: Int?) {
    val ink = MaterialTheme.colorScheme.onBackground
    val fraction = ((percent ?: 0).coerceIn(0, 100)) / 100f
    val fill = when {
        percent == null -> MaterialTheme.colorScheme.onSurfaceVariant
        percent <= 20 -> EVBrand.TeslaRed
        else -> MaterialTheme.colorScheme.primary
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier.semantics(mergeDescendants = true) {
            contentDescription = buildString {
                append(if (percent != null) "Battery $percent percent" else "Battery level unknown")
                if (rangeMiles != null) append(", $rangeMiles miles of range")
            }
        }
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(
                modifier = Modifier
                    .size(width = 30.dp, height = 14.dp)
                    .clip(RoundedCornerShape(4.dp))
                    .background(ink.copy(alpha = 0.16f))
                    .padding(2.dp)
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxHeight()
                        .fillMaxWidth(fraction.coerceAtLeast(0.06f))
                        .clip(RoundedCornerShape(2.dp))
                        .background(fill)
                )
            }
            Box(
                modifier = Modifier
                    .padding(start = 1.dp)
                    .size(width = 2.dp, height = 6.dp)
                    .background(ink.copy(alpha = 0.3f), RoundedCornerShape(1.dp))
            )
        }
        Text(
            text = percent?.let { "$it%" } ?: "—",
            style = MaterialTheme.typography.titleMedium,
            color = ink
        )
        if (rangeMiles != null) {
            Text(
                text = "$rangeMiles mi",
                style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Normal),
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
        }
    }
}

// MARK: Rivian

@Composable
private fun RivianVehicleHero(
    name: String,
    subtitle: String,
    artRes: Int,
    batteryPercent: Int?,
    rangeMiles: Int?,
    status: String,
    actions: List<VehicleAction>,
    modifier: Modifier
) {
    val isDark = MaterialTheme.colorScheme.background.luminance() < 0.2f
    val shape = RoundedCornerShape(28.dp)
    Surface(
        modifier = modifier.fillMaxWidth(),
        shape = shape,
        color = Color.Transparent,
        border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant)
    ) {
        Column(
            modifier = Modifier
                .background(
                    Brush.verticalGradient(
                        colors = if (isDark) {
                            listOf(Color(0xFF262B32), Color(0xFF1A1D22))
                        } else {
                            listOf(Color(0xFFEDE9DF), Color(0xFFFBFAF7))
                        }
                    )
                )
                .padding(22.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            Text(
                text = subtitle.uppercase(),
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
            Text(
                text = name,
                style = MaterialTheme.typography.headlineLarge,
                color = MaterialTheme.colorScheme.onSurface
            )
            Text(
                text = status,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )

            VehicleStage(artRes = artRes, height = 210, modifier = Modifier.padding(vertical = 4.dp))

            // Range readout with a yellow bar.
            Row(verticalAlignment = Alignment.Bottom) {
                Text(
                    text = rangeMiles?.toString() ?: "—",
                    style = MaterialTheme.typography.displayLarge,
                    color = MaterialTheme.colorScheme.onSurface
                )
                Text(
                    text = if (rangeMiles != null) " mi" else "",
                    style = MaterialTheme.typography.titleMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(bottom = 6.dp)
                )
                Spacer(Modifier.weight(1f))
                Text(
                    text = batteryPercent?.let { "$it%" } ?: "No charge data",
                    style = MaterialTheme.typography.titleMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(bottom = 6.dp)
                )
            }
            BoxWithConstraints(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(8.dp)
                    .clip(CircleShape)
                    .background(MaterialTheme.colorScheme.onSurface.copy(alpha = 0.10f))
            ) {
                val pct = (batteryPercent ?: 0).coerceIn(0, 100) / 100f
                Box(
                    modifier = Modifier
                        .width(maxWidth * pct)
                        .fillMaxHeight()
                        .clip(CircleShape)
                        .background(if ((batteryPercent ?: 100) <= 20) Color(0xFFE5484D) else EVBrand.RivianYellow)
                )
            }

            if (actions.isNotEmpty()) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 14.dp),
                    horizontalArrangement = Arrangement.SpaceEvenly
                ) {
                    actions.forEach { action ->
                        Column(
                            modifier = Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(16.dp))
                                .clickable(role = Role.Button, onClick = action.onClick)
                                .padding(vertical = 6.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(52.dp)
                                    .background(EVBrand.RivianYellow.copy(alpha = if (isDark) 0.18f else 0.26f), CircleShape),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(
                                    imageVector = action.icon,
                                    contentDescription = null,
                                    tint = if (isDark) EVBrand.RivianYellow else Color(0xFF5C4300),
                                    modifier = Modifier.size(24.dp)
                                )
                            }
                            Text(
                                text = action.label,
                                style = MaterialTheme.typography.labelMedium,
                                color = MaterialTheme.colorScheme.onSurface
                            )
                        }
                    }
                }
            }
        }
    }
}

// MARK: Shared stage

/**
 * The car centred on its own stage. Tesla: red floor glow in dark mode. Rivian: a soft
 * neutral ground shadow. Rounded so studio art with a solid background reads as a panel.
 */
@Composable
fun VehicleStage(artRes: Int, modifier: Modifier = Modifier, height: Int = 200) {
    val isDark = MaterialTheme.colorScheme.background.luminance() < 0.2f
    val tokens = LocalBrandTokens.current
    Box(
        modifier = modifier
            .fillMaxWidth()
            .height(height.dp)
            .clip(RoundedCornerShape(tokens.cardCorner.coerceAtMost(20.dp))),
        contentAlignment = Alignment.Center
    ) {
        // Theme floor glow in dark mode; otherwise a neutral ground shadow (as iOS).
        val glow = tokens.floorGlow ?: Color.Black.copy(alpha = if (isDark) 0.45f else 0.14f)
        run {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .drawBehind {
                        drawRect(
                            Brush.radialGradient(
                                colors = listOf(glow, Color.Transparent),
                                center = Offset(size.width / 2f, size.height * 0.84f),
                                radius = size.width * 0.42f
                            )
                        )
                    }
            )
        }
        Image(
            painter = painterResource(artRes),
            contentDescription = null,
            modifier = Modifier.fillMaxSize(),
            // Square art with padding around the car: fill the width, crop the empty
            // top and bottom, so the car is large and stays centred.
            contentScale = ContentScale.Crop,
            alignment = Alignment.Center
        )
    }
}
