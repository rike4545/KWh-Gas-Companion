package com.myevcompanion.app.adsupport

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/** Per-app values for the support prompts. */
object AdSupportConfig {
    const val APP_NAME = "My EV Companion"

    /** Must match the one-time product created in Play Console. */
    const val REMOVE_ADS_PRODUCT_ID = "com.myevcompanion.app.removeads"
}

enum class AdSupportPrompt { DECLINED_CONSENT, MONTHLY_REMINDER }

data class AdSupportState(
    val installAtMillis: Long,
    val lastPromptAtMillis: Long?,
    val declineOfferShown: Boolean,
)

/**
 * Decides when to offer the one-time Remove Ads purchase: once, right after
 * someone declines ad consent in Google's consent form, then a gentle
 * reminder at most every 30 days for anyone who still sees ads. Declining
 * never blocks the app; it keeps working with limited, non-personalized ads.
 */
object AdSupportPolicy {
    const val REMINDER_INTERVAL_MILLIS: Long = 30L * 24 * 60 * 60 * 1000

    fun nextPrompt(
        isAdFree: Boolean,
        productAvailable: Boolean,
        declined: Boolean,
        nowMillis: Long,
        state: AdSupportState,
    ): AdSupportPrompt? {
        if (isAdFree || !productAvailable) return null
        if (declined && !state.declineOfferShown) return AdSupportPrompt.DECLINED_CONSENT
        val anchor = state.lastPromptAtMillis ?: state.installAtMillis
        return if (nowMillis - anchor >= REMINDER_INTERVAL_MILLIS) AdSupportPrompt.MONTHLY_REMINDER else null
    }

    /**
     * Reads the IAB TCF v2.2 values the User Messaging Platform stores in the
     * app's default SharedPreferences. Purpose 1 ("store and/or access
     * information on a device") is the first character of
     * IABTCF_PurposeConsents. When GDPR applies and the form has been answered
     * but purpose 1 is not "1", the person declined.
     */
    fun declinedInConsentForm(prefs: SharedPreferences): Boolean {
        val gdprApplies = try {
            prefs.getInt("IABTCF_gdprApplies", 0)
        } catch (_: ClassCastException) {
            prefs.getString("IABTCF_gdprApplies", "0")?.toIntOrNull() ?: 0
        }
        if (gdprApplies != 1) return false
        val tcString = prefs.getString("IABTCF_TCString", null)
        if (tcString.isNullOrEmpty()) return false
        val purposes = prefs.getString("IABTCF_PurposeConsents", "") ?: ""
        return purposes.firstOrNull() != '1'
    }
}

/**
 * Prompt state for the running app. Call [init] in Application or Activity
 * onCreate, [consentFlowDidFinish] once the consent form is done, and
 * [evaluate] from Activity onResume. Use from the main thread.
 */
object AdSupportCenter {
    private const val PREFS = "ad_support"
    private const val KEY_INSTALL = "install_at"
    private const val KEY_LAST_PROMPT = "last_prompt_at"
    private const val KEY_DECLINE_SHOWN = "decline_offer_shown"

    private lateinit var prefs: SharedPreferences
    private lateinit var consentPrefs: SharedPreferences
    private var consentResolved = false
    private var isAdFree = false
    private var productAvailable = false

    private val _activePrompt = MutableStateFlow<AdSupportPrompt?>(null)
    val activePrompt: StateFlow<AdSupportPrompt?> = _activePrompt.asStateFlow()

    fun init(context: Context) {
        if (::prefs.isInitialized) return
        val app = context.applicationContext
        prefs = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        consentPrefs = app.getSharedPreferences("${app.packageName}_preferences", Context.MODE_PRIVATE)
        if (!prefs.contains(KEY_INSTALL)) {
            prefs.edit().putLong(KEY_INSTALL, System.currentTimeMillis()).apply()
        }
    }

    /** Prompts never appear before this, so they cannot cover the consent form. */
    fun consentFlowDidFinish() {
        consentResolved = true
        evaluate()
    }

    fun update(isAdFree: Boolean, productAvailable: Boolean) {
        this.isAdFree = isAdFree
        this.productAvailable = productAvailable
        if (isAdFree) _activePrompt.value = null
        evaluate()
    }

    fun evaluate(nowMillis: Long = System.currentTimeMillis()) {
        if (!::prefs.isInitialized || !consentResolved || _activePrompt.value != null) return
        val state = AdSupportState(
            installAtMillis = prefs.getLong(KEY_INSTALL, nowMillis),
            lastPromptAtMillis = if (prefs.contains(KEY_LAST_PROMPT)) prefs.getLong(KEY_LAST_PROMPT, 0) else null,
            declineOfferShown = prefs.getBoolean(KEY_DECLINE_SHOWN, false),
        )
        val prompt = AdSupportPolicy.nextPrompt(
            isAdFree = isAdFree,
            productAvailable = productAvailable,
            declined = AdSupportPolicy.declinedInConsentForm(consentPrefs),
            nowMillis = nowMillis,
            state = state,
        ) ?: return
        prefs.edit().apply {
            putLong(KEY_LAST_PROMPT, nowMillis)
            if (prompt == AdSupportPrompt.DECLINED_CONSENT) putBoolean(KEY_DECLINE_SHOWN, true)
        }.apply()
        _activePrompt.value = prompt
    }

    fun dismiss() {
        _activePrompt.value = null
    }
}

/**
 * Shows the Remove Ads offer after someone declines ad consent, then a
 * support reminder at most every 30 days, until ads are removed. Place once
 * near the root of the UI.
 */
@Composable
fun AdSupportPrompts(
    isAdFree: Boolean,
    price: String?,
    isPurchasing: Boolean,
    onPurchase: () -> Unit,
    onRestore: () -> Unit,
) {
    LaunchedEffect(isAdFree, price) {
        AdSupportCenter.update(isAdFree = isAdFree, productAvailable = price != null)
    }
    val prompt by AdSupportCenter.activePrompt.collectAsState()
    val current = prompt ?: return
    val app = AdSupportConfig.APP_NAME

    AlertDialog(
        onDismissRequest = { AdSupportCenter.dismiss() },
        title = {
            Text(
                when (current) {
                    AdSupportPrompt.DECLINED_CONSENT -> "Prefer no ads at all?"
                    AdSupportPrompt.MONTHLY_REMINDER -> "Enjoying $app?"
                }
            )
        },
        text = {
            Text(
                when (current) {
                    AdSupportPrompt.DECLINED_CONSENT ->
                        "No problem. $app keeps working with basic, non-personalized ads. If you'd rather see none, a one-time purchase removes them for good and helps keep the app going."
                    AdSupportPrompt.MONTHLY_REMINDER ->
                        "$app is built and maintained by an independent developer. Supporting development pays for updates and new features. A one-time purchase removes every ad."
                }
            )
        },
        confirmButton = {
            Column(
                modifier = Modifier.fillMaxWidth(),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Button(
                    onClick = onPurchase,
                    enabled = !isPurchasing && price != null,
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    if (isPurchasing) {
                        CircularProgressIndicator(strokeWidth = 2.dp)
                    } else {
                        Text(if (price != null) "Remove Ads – $price" else "Remove Ads")
                    }
                }
                TextButton(onClick = onRestore, enabled = !isPurchasing, modifier = Modifier.fillMaxWidth()) {
                    Text("Restore Purchase")
                }
                TextButton(onClick = { AdSupportCenter.dismiss() }, modifier = Modifier.fillMaxWidth()) {
                    Text("Not Now")
                }
            }
        },
    )
}
