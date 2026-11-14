package com.myevcompanion.app.ads

import android.app.Activity
import android.content.Context
import com.google.android.ump.ConsentInformation
import com.google.android.ump.ConsentRequestParameters
import com.google.android.ump.UserMessagingPlatform
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume

object GoogleMobileAdsConsentManager {
    fun canRequestAds(context: Context): Boolean =
        UserMessagingPlatform.getConsentInformation(context).canRequestAds()

    private val _canRequestAdsState = MutableStateFlow(false)

    /**
     * Live consent state for UI. Ad views must not load until this is true, so no ad
     * request is ever sent before the UMP consent decision (matches iOS, where every
     * banner and native ad checks `canRequestAds`).
     */
    val canRequestAdsState: StateFlow<Boolean> = _canRequestAdsState

    /** Re-reads the stored consent decision (cheap; no network). */
    fun refresh(context: Context) {
        _canRequestAdsState.value = canRequestAds(context)
    }

    fun isPrivacyOptionsRequired(context: Context): Boolean =
        UserMessagingPlatform.getConsentInformation(context).privacyOptionsRequirementStatus ==
            ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED

    suspend fun gatherConsent(activity: Activity) {
        val consentInformation = UserMessagingPlatform.getConsentInformation(activity)
        val parameters = ConsentRequestParameters.Builder().build()

        suspendCancellableCoroutine { continuation ->
            consentInformation.requestConsentInfoUpdate(
                activity,
                parameters,
                {
                    if (continuation.isActive) continuation.resume(Unit)
                },
                {
                    if (continuation.isActive) continuation.resume(Unit)
                }
            )
        }

        suspendCancellableCoroutine { continuation ->
            UserMessagingPlatform.loadAndShowConsentFormIfRequired(activity) {
                if (continuation.isActive) continuation.resume(Unit)
            }
        }
        refresh(activity)
    }

    suspend fun presentPrivacyOptionsForm(activity: Activity) {
        suspendCancellableCoroutine { continuation ->
            UserMessagingPlatform.showPrivacyOptionsForm(activity) {
                if (continuation.isActive) continuation.resume(Unit)
            }
        }
        refresh(activity)
    }
}
