package com.synqt.demo

// synqt-android-core: the API client and models only. No sheet, no Payment Web App view, no payer wording: nothing here may touch the UI package.
import android.app.Activity
import android.content.Context
import com.synqt.sdk.CreatePayinResult
import com.synqt.sdk.FailureReason
import com.synqt.sdk.Payin
import com.synqt.sdk.PaymentAppResult
import com.synqt.sdk.PaymentMethod
import com.synqt.sdk.PaymentOption

internal const val HAS_UI = false

/** The edition has no card add-on, so there is nothing to enable. */
internal fun enableAddons() = Unit

/** Codes only, as the core edition has no names for methods. */
internal fun methodLabel(option: PaymentOption, context: Context): String? = option.code

/** The SYNQT code only: the core edition has no payer wording. */
internal fun failureText(reason: FailureReason, context: Context): String = reason.code

// shortcut: one fixed dummy method and no sheet, so typed payer details are never used, upgrade by adding a method picker.
private val FIXED_METHOD = PaymentMethod.Offline(
    emailAddress = "test@example.com",
    customerName = PaymentMethod.PersonName(firstName = "Test", lastName = "Payer"),
)

/** Pays with the fixed method through the core client. [method] and [prefill] are unused here. SYNQT wants a bank for OFFLINE, so the first one it lists is sent. */
internal suspend fun Payin.pay(
    activity: Activity,
    method: String,
    prefill: Map<String, String>,
    onPresented: () -> Unit,
    onPaymentStarted: () -> Unit,
): CreatePayinResult? {
    val bank = availablePaymentOptions().firstOrNull { it.code == "OFFLINE" }?.operators?.firstOrNull()
        ?: error("SYNQT lists no bank for OFFLINE on this payin")
    return create(FIXED_METHOD.copy(paymentOperatorCode = bank.code)).also { onPaymentStarted() }
}

/** The Payment Web App view is UI only; MainActivity doesn't offer it in this edition. */
internal suspend fun Payin.webApp(
    activity: Activity,
    merchantCode: String,
    extra: Map<String, String>,
    onPresented: () -> Unit,
): PaymentAppResult = error("The core edition has no Payment Web App view")
