package io.sentry.demo.checkout

import android.annotation.SuppressLint
import android.net.Uri
import android.net.http.SslError
import android.util.Log
import android.webkit.JavascriptInterface
import android.webkit.SslErrorHandler
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import io.sentry.Breadcrumb
import io.sentry.ITransaction
import io.sentry.Sentry
import io.sentry.SentryLevel
import io.sentry.SpanStatus
import io.sentry.TransactionOptions
import io.sentry.android.core.SentryWebViewTracing
import io.sentry.android.replay.sentryReplayUnmask
import org.json.JSONObject

/**
 * Opens the web checkout in a WebView inside Compose (AndroidView): native -> web -> back to native.
 *
 * A transaction for the whole checkout starts before the page loads, so the trace written into
 * the page carries a sampling decision and the web part nests under it. Then
 * SentryWebViewTracing.addTracePropagation, called before loadUrl, injects that trace into the
 * page, and the page's Browser SDK continues it.
 * https://docs.sentry.io/platforms/android/configuration/webview/#connect-traces
 */
@Composable
fun WebCheckoutScreen(campaignId: String, onBack: () -> Unit) {
    val transaction = remember {
        Sentry.startTransaction("Web checkout", "ui.checkout", TransactionOptions().apply { isBindToScope = true })
            .apply { setData("campaign.id", campaignId) }
    }
    var outcome by remember { mutableStateOf<String?>(null) }

    DisposableEffect(Unit) {
        onDispose {
            // User backed out before the page reported a result.
            if (!transaction.isFinished) transaction.finish(SpanStatus.CANCELLED)
        }
    }

    AppScaffold("Checkout", onBack = onBack) { modifier ->
        Box(modifier.fillMaxSize()) {
            AndroidView(
                modifier = Modifier.fillMaxSize(),
                factory = { context ->
                    WebView(context).apply {
                        settings.javaScriptEnabled = true
                        settings.domStorageEnabled = true
                        webViewClient = LocalDevCertificateClient()
                        addJavascriptInterface(
                            CheckoutBridge { message -> post { outcome = finish(transaction, message) } },
                            "CheckoutAndroid",
                        )
                        // Uses the hosts from options.webViewTracing.allowedHosts (SentrySetup).
                        val connected = SentryWebViewTracing.addTracePropagation(this)
                        Log.i("CheckoutTrace", "WebView trace propagation installed: $connected")
                        loadUrl(checkoutUrl(campaignId))
                    }
                },
            )
            outcome?.let {
                Text(
                    it,
                    Modifier.align(Alignment.BottomCenter).fillMaxWidth().background(Color(0xFFEEEEEE))
                        .padding(16.dp).sentryReplayUnmask(),
                )
            }
        }
    }
}

private fun checkoutUrl(campaignId: String): String =
    Uri.parse(AppConfig.CHECKOUT_URL).buildUpon()
        .appendQueryParameter("campaign", campaignId)
        // The web page's Browser SDK follows the same Session Replay choice.
        .appendQueryParameter("replayConsent", ReplayConsent.webValue)
        .build().toString()

private fun finish(transaction: ITransaction, message: JSONObject): String {
    val status = message.optString("status", "unknown")
    Sentry.addBreadcrumb(
        Breadcrumb().apply {
            category = "checkout.webview"
            level = if (status == "succeeded") SentryLevel.INFO else SentryLevel.ERROR
            this.message = "Web checkout reported $status"
            message.keys().forEach { setData(it, message.get(it)) }
        },
    )
    transaction.finish(if (status == "succeeded") SpanStatus.OK else SpanStatus.INTERNAL_ERROR)
    return if (status == "succeeded") {
        "Donation complete (${message.optString("donationId")})."
    } else {
        "Checkout failed: ${message.optString("reason", status)}"
    }
}

/** The page calls window.CheckoutAndroid.postMessage(JSON) when the checkout finishes. */
private class CheckoutBridge(private val onMessage: (JSONObject) -> Unit) {
    @JavascriptInterface
    fun postMessage(json: String) {
        runCatching { JSONObject(json) }.onSuccess(onMessage)
    }
}

/**
 * Local demo only: the checkout page runs on the Mac's Vite dev server with a self-signed
 * certificate (the WebView only receives the trace over HTTPS). Accept it for localhost in
 * debug builds; a real checkout host has a valid certificate and needs none of this.
 */
private class LocalDevCertificateClient : WebViewClient() {
    @SuppressLint("WebViewClientOnReceivedSslError")
    override fun onReceivedSslError(view: WebView, handler: SslErrorHandler, error: SslError) {
        if (BuildConfig.DEBUG && Uri.parse(error.url).host == "localhost") handler.proceed() else handler.cancel()
    }
}
