package com.myevcompanion.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.lifecycle.lifecycleScope
import com.google.android.gms.ads.MobileAds
import com.myevcompanion.app.ads.GoogleMobileAdsConsentManager
import com.myevcompanion.app.adsupport.AdSupportCenter
import com.myevcompanion.app.adsupport.RemoveAdsBilling
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    private var adsStarted = false
    private var adsPreparing = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        AdSupportCenter.init(this)
        RemoveAdsBilling.init(this)
        lifecycleScope.launch {
            prepareAndStartAdsIfConfigured()
        }
        setContent {
            MyEVCompanionApp()
        }
    }

    override fun onStart() {
        super.onStart()
        lifecycleScope.launch {
            prepareAndStartAdsIfConfigured()
        }
    }

    override fun onResume() {
        super.onResume()
        AdSupportCenter.evaluate()
    }

    private suspend fun prepareAndStartAdsIfConfigured() {
        if (adsStarted || adsPreparing || !areAdsEnabled()) return
        // Someone who bought Remove Ads never sees the consent form.
        if (RemoveAdsBilling.isAdFree.value) {
            AdSupportCenter.consentFlowDidFinish()
            return
        }

        adsPreparing = true
        try {
            GoogleMobileAdsConsentManager.gatherConsent(this)
            // Consent is settled: the Remove Ads offer and 30-day reminder may run.
            AdSupportCenter.consentFlowDidFinish()
            if (!GoogleMobileAdsConsentManager.canRequestAds(this)) return

            MobileAds.initialize(this)
            adsStarted = true
        } finally {
            adsPreparing = false
        }
    }

    private fun areAdsEnabled(): Boolean =
        getSharedPreferences("ui_settings", MODE_PRIVATE).getBoolean("showAds", true)
}
