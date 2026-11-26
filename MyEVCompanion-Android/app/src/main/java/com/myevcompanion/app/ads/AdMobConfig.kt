package com.myevcompanion.app.ads

import com.myevcompanion.app.BuildConfig

object AdMobConfig {
    const val APP_ID = "ca-app-pub-9917450718827221~9383144613"

    // NOTE: this live unit (8551932804) was created for the iOS app
    // (ca-app-pub-9917450718827221~5801754188), not this Android app. AdMob ad
    // units belong to one app, so release builds need an Android banner unit
    // created under ~9383144613 in the AdMob console.
    const val BANNER_AD_UNIT_ID = "ca-app-pub-9917450718827221/8551932804"

    /** Google's sample adaptive-banner unit, for debug builds only. */
    private const val TEST_BANNER_AD_UNIT_ID = "ca-app-pub-3940256099942544/9214589741"

    /** Debug builds never request the live unit (developer impressions break AdMob policy). */
    val bannerAdUnitId: String
        get() = if (BuildConfig.DEBUG) TEST_BANNER_AD_UNIT_ID else BANNER_AD_UNIT_ID
}
