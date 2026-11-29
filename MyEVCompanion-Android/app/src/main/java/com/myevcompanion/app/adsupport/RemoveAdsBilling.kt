package com.myevcompanion.app.adsupport

import android.app.Activity
import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import com.android.billingclient.api.AcknowledgePurchaseParams
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/**
 * The one-time "Remove Ads" purchase through Google Play Billing (PBL 8).
 * The product is a one-time product whose ID is
 * [AdSupportConfig.REMOVE_ADS_PRODUCT_ID]; create it in Play Console before
 * release, or the purchase button stays disabled.
 */
object RemoveAdsBilling {
    private const val TAG = "RemoveAdsBilling"
    private const val PREFS = "remove_ads"
    private const val KEY_OWNED = "owned"

    private lateinit var prefs: SharedPreferences
    private var client: BillingClient? = null
    private var productDetails: ProductDetails? = null

    private val _isAdFree = MutableStateFlow(false)
    /** Cached so ads stay hidden on launch before Play answers. */
    val isAdFree: StateFlow<Boolean> = _isAdFree.asStateFlow()

    private val _price = MutableStateFlow<String?>(null)
    val price: StateFlow<String?> = _price.asStateFlow()

    private val _isPurchasing = MutableStateFlow(false)
    val isPurchasing: StateFlow<Boolean> = _isPurchasing.asStateFlow()

    fun init(context: Context) {
        if (client != null) return
        val app = context.applicationContext
        prefs = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        _isAdFree.value = prefs.getBoolean(KEY_OWNED, false)

        client = BillingClient.newBuilder(app)
            .setListener { result, purchases ->
                _isPurchasing.value = false
                if (result.responseCode == BillingClient.BillingResponseCode.OK && purchases != null) {
                    handlePurchases(purchases, isFullList = false)
                }
            }
            .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
            .enableAutoServiceReconnection()
            .build()
        connect()
    }

    private fun connect() {
        client?.startConnection(object : BillingClientStateListener {
            override fun onBillingSetupFinished(result: BillingResult) {
                if (result.responseCode == BillingClient.BillingResponseCode.OK) {
                    queryProduct()
                    restore()
                } else {
                    Log.w(TAG, "Billing setup failed: ${result.debugMessage}")
                }
            }

            override fun onBillingServiceDisconnected() {
                // enableAutoServiceReconnection() reconnects on the next call.
            }
        })
    }

    private fun queryProduct() {
        val params = QueryProductDetailsParams.newBuilder()
            .setProductList(
                listOf(
                    QueryProductDetailsParams.Product.newBuilder()
                        .setProductId(AdSupportConfig.REMOVE_ADS_PRODUCT_ID)
                        .setProductType(BillingClient.ProductType.INAPP)
                        .build()
                )
            )
            .build()
        client?.queryProductDetailsAsync(params) { result, details ->
            if (result.responseCode != BillingClient.BillingResponseCode.OK) {
                Log.w(TAG, "Product query failed: ${result.debugMessage}")
                return@queryProductDetailsAsync
            }
            val product = details.productDetailsList.firstOrNull()
            productDetails = product
            _price.value = product?.oneTimePurchaseOfferDetails?.formattedPrice
        }
    }

    fun purchase(activity: Activity) {
        val details = productDetails ?: return
        val billing = client ?: return
        if (_isPurchasing.value) return
        val params = BillingFlowParams.newBuilder()
            .setProductDetailsParamsList(
                listOf(BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(details).build())
            )
            .build()
        val result = billing.launchBillingFlow(activity, params)
        _isPurchasing.value = result.responseCode == BillingClient.BillingResponseCode.OK
    }

    /** Re-reads owned purchases. Also serves as "Restore Purchase". */
    fun restore() {
        val params = QueryPurchasesParams.newBuilder()
            .setProductType(BillingClient.ProductType.INAPP)
            .build()
        client?.queryPurchasesAsync(params) { result, purchases ->
            if (result.responseCode == BillingClient.BillingResponseCode.OK) {
                handlePurchases(purchases, isFullList = true)
            }
        }
    }

    private fun handlePurchases(purchases: List<Purchase>, isFullList: Boolean) {
        val ours = purchases.filter { AdSupportConfig.REMOVE_ADS_PRODUCT_ID in it.products }
        val owned = ours.any { it.purchaseState == Purchase.PurchaseState.PURCHASED }
        ours.filter { it.purchaseState == Purchase.PurchaseState.PURCHASED && !it.isAcknowledged }
            .forEach { acknowledge(it) }
        // A full list without the product means a refund or a different account.
        if (owned || isFullList) setOwned(owned)
    }

    private fun acknowledge(purchase: Purchase) {
        val params = AcknowledgePurchaseParams.newBuilder()
            .setPurchaseToken(purchase.purchaseToken)
            .build()
        // Play refunds a purchase that is not acknowledged within three days.
        client?.acknowledgePurchase(params) { result ->
            if (result.responseCode != BillingClient.BillingResponseCode.OK) {
                Log.w(TAG, "Acknowledge failed: ${result.debugMessage}")
            }
        }
    }

    private fun setOwned(owned: Boolean) {
        _isAdFree.value = owned
        prefs.edit().putBoolean(KEY_OWNED, owned).apply()
    }
}
