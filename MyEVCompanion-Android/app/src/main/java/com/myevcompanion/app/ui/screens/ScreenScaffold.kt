package com.myevcompanion.app.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.myevcompanion.app.data.BrandStyle
import com.myevcompanion.app.ui.theme.EVBrand
import com.myevcompanion.app.ui.theme.LocalBrandStyle

@Composable
fun AppScreen(
    title: String,
    subtitle: String,
    showHeader: Boolean = true,
    content: LazyListScopeBuilder
) {
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background)
    ) {
        ScreenBackdrop()
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(start = 16.dp, top = 8.dp, end = 16.dp, bottom = 112.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            if (showHeader) {
                item {
                    PageHeader(title = title, subtitle = subtitle)
                }
            }
            content(this)
        }
    }
}

typealias LazyListScopeBuilder = androidx.compose.foundation.lazy.LazyListScope.() -> Unit

/** Tesla-app page header: a large title and a grey one-line status, no card chrome. */
@Composable
private fun PageHeader(
    title: String,
    subtitle: String
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = 4.dp, end = 4.dp, top = 8.dp, bottom = 4.dp)
            .semantics(mergeDescendants = true) { heading() },
        verticalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Text(
            text = title,
            style = MaterialTheme.typography.headlineLarge,
            color = MaterialTheme.colorScheme.onBackground
        )
        Text(
            text = subtitle,
            style = MaterialTheme.typography.bodyLarge,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
}

/** Faint red light pooling at the top of the screen, as on iOS (TeslaFloorGlow). Dark mode only. */
@Composable
private fun ScreenBackdrop() {
    val isDark = MaterialTheme.colorScheme.background.luminance() < 0.2f
    if (!isDark) return
    // Tesla: red light pooling at the top. Rivian: a warm amber horizon instead.
    val glow = if (LocalBrandStyle.current == BrandStyle.RIVIAN) {
        EVBrand.RivianYellow.copy(alpha = 0.10f)
    } else {
        EVBrand.TeslaRed.copy(alpha = 0.18f)
    }
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(420.dp)
            .drawBehind {
                drawRect(
                    Brush.radialGradient(
                        colors = listOf(glow, Color.Transparent),
                        center = Offset(size.width / 2f, 0f),
                        radius = size.height
                    )
                )
            }
    )
}

/** Small, uppercase, widely tracked section label (iOS TeslaSectionLabel). */
@Composable
fun SectionLabel(text: String, modifier: Modifier = Modifier) {
    Text(
        text = text.uppercase(),
        style = MaterialTheme.typography.labelSmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = modifier
            .fillMaxWidth()
            .padding(start = 4.dp, top = 6.dp)
            .semantics { heading() }
    )
}
