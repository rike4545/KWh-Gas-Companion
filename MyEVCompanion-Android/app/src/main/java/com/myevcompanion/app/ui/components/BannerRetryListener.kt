package com.myevcompanion.app.ui.components

import android.os.Handler
import android.os.Looper
import com.google.android.gms.ads.AdListener
import com.google.android.gms.ads.AdRequest
import com.google.android.gms.ads.AdView
import com.google.android.gms.ads.LoadAdError

/**
 * Asks for another banner after a failed first load: 20, 40, 80 and 160
 * seconds later, then every 5 minutes. Once an ad has shown, the SDK refreshes
 * the banner by itself and keeps the current ad when a refresh fails, so this
 * stays out of the way. While the banner is off screen it waits another round
 * instead of spending a request.
 */
class BannerRetryListener(private val adView: AdView) : AdListener() {
    private val handler = Handler(Looper.getMainLooper())
    private var hasLoadedAd = false
    private var failedAttempts = 0
    private val retry = Runnable {
        if (adView.isAttachedToWindow) {
            adView.loadAd(AdRequest.Builder().build())
        } else {
            schedule()
        }
    }

    override fun onAdLoaded() {
        hasLoadedAd = true
        failedAttempts = 0
        handler.removeCallbacks(retry)
    }

    override fun onAdFailedToLoad(error: LoadAdError) {
        if (hasLoadedAd) return
        failedAttempts += 1
        schedule()
    }

    /** Stops any pending retry. Call before the AdView is destroyed. */
    fun cancel() {
        handler.removeCallbacks(retry)
    }

    private fun schedule() {
        handler.removeCallbacks(retry)
        handler.postDelayed(retry, delayMillis(failedAttempts))
    }

    companion object {
        fun delayMillis(failures: Int): Long =
            if (failures > 4) 300_000L else 20_000L shl (failures - 1).coerceAtLeast(0)
    }
}
