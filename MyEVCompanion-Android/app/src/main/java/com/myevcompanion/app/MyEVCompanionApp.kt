package com.myevcompanion.app

import android.app.Activity
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import com.myevcompanion.app.adsupport.AdSupportPrompts
import com.myevcompanion.app.adsupport.RemoveAdsBilling
import com.myevcompanion.app.core.rememberAppState
import com.myevcompanion.app.ui.theme.MyEVCompanionTheme

@Composable
fun MyEVCompanionApp() {
    val context = LocalContext.current.applicationContext
    val appState = rememberAppState(context)

    MyEVCompanionTheme(appState = appState) {
        Surface(color = MaterialTheme.colorScheme.background) {
            AppRoot(appState = appState)
            RemoveAdsSupportPrompts()
        }
    }
}

/** Remove Ads offer after a consent decline, then a reminder at most every 30 days. */
@Composable
private fun RemoveAdsSupportPrompts() {
    val activity = LocalContext.current as? Activity ?: return
    val isAdFree by RemoveAdsBilling.isAdFree.collectAsState()
    val price by RemoveAdsBilling.price.collectAsState()
    val isPurchasing by RemoveAdsBilling.isPurchasing.collectAsState()
    AdSupportPrompts(
        isAdFree = isAdFree,
        price = price,
        isPurchasing = isPurchasing,
        onPurchase = { RemoveAdsBilling.purchase(activity) },
        onRestore = { RemoveAdsBilling.restore() },
    )
}
