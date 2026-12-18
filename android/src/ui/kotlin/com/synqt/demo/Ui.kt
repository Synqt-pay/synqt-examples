package com.synqt.demo

// synqt-android-ui: the payment sheet, the Payment Web App view and the wording around them. The core edition has Core.kt.
import android.app.Activity
import android.content.Context
import com.synqt.sdk.CreatePayinResult
import com.synqt.sdk.FailureReason
import com.synqt.sdk.Payin
import com.synqt.sdk.PaymentAppResult
import com.synqt.sdk.PaymentOption
import com.synqt.sdk.name
import com.synqt.sdk.payerMessage
import com.synqt.sdk.presentPaymentApp
import com.synqt.sdk.presentPaymentSheet

internal const val HAS_UI = true

internal fun methodLabel(option: PaymentOption, context: Context): String? = option.name(context)

/** The payer's wording, then the SYNQT code for the developer. */
internal fun failureText(reason: FailureReason, context: Context): String = "${reason.payerMessage(context)} (${reason.code})"

internal suspend fun Payin.pay(
    activity: Activity,
    method: String,
    prefill: Map<String, String>,
    onPresented: () -> Unit,
    onPaymentStarted: () -> Unit,
): CreatePayinResult? = presentPaymentSheet(activity, method, prefill, onPresented = onPresented, onPaymentStarted = onPaymentStarted)

internal suspend fun Payin.webApp(
    activity: Activity,
    merchantCode: String,
    extra: Map<String, String>,
    onPresented: () -> Unit,
): PaymentAppResult = presentPaymentApp(activity, merchantCode, extra, onPresented = onPresented)
