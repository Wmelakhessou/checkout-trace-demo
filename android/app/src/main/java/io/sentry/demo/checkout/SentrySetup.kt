package io.sentry.demo.checkout

import android.content.Context
import io.sentry.SentryBaseEvent
import io.sentry.SentryEvent
import io.sentry.SentryOptions
import io.sentry.android.core.SentryAndroid
import org.json.JSONObject

/** Sentry Android setup. Each option links to the doc page it comes from. */
object SentrySetup {
    fun start(context: Context) {
        // https://docs.sentry.io/platforms/android/configuration/manual-init/
        SentryAndroid.init(context) { options ->
            options.dsn = AppConfig.SENTRY_DSN
            options.isDebug = true
            options.environment = "local"

            // Tracing. Demo value; the proposal assumes a lower rate in production.
            options.tracesSampleRate = 1.0

            // Distributed tracing to the OTel backend.
            // https://docs.sentry.io/platforms/android/tracing/trace-propagation/
            // Only our API receives trace headers...
            options.setTracePropagationTargets(listOf(AppConfig.apiHost))
            // ...and they include the W3C `traceparent` header that OTel understands.
            // https://docs.sentry.io/platforms/android/configuration/options/#propagateTraceparent
            options.isPropagateTraceparent = true

            // Pages from our checkout host receive the current trace when a WebView loads them
            // (SentryWebViewTracing.addTracePropagation in WebCheckoutScreen).
            // https://docs.sentry.io/platforms/android/configuration/webview/#set-the-allowed-hosts-in-the-sdk-options
            options.webViewTracing.allowedHosts = listOf(AppConfig.webHost)

            // Session Replay is consent-gated: no automatic sampling, ReplayConsent starts it
            // with Sentry.replay().start() after the user opts in.
            // https://docs.sentry.io/platforms/android/session-replay/
            options.sessionReplay.sessionSampleRate = 0.0
            options.sessionReplay.onErrorSampleRate = 0.0

            // https://docs.sentry.io/platforms/android/configuration/filtering/#using-before-send
            options.beforeSend = SentryOptions.BeforeSendCallback { event, _ ->
                GraphQLErrorGrouping.apply(event)
                BackendTraceLink.add(event)
                event
            }
            options.beforeSendTransaction = SentryOptions.BeforeSendTransactionCallback { transaction, _ ->
                BackendTraceLink.add(transaction)
                transaction
            }
        }
        ReplayConsent.init(context)
    }
}

/**
 * One click from a Sentry event to the same trace in the backend tool: every error and
 * transaction gets the backend trace URL as a tag and a context.
 */
object BackendTraceLink {
    fun add(event: SentryBaseEvent) {
        val traceId = event.contexts.trace?.traceId?.toString() ?: return
        val url = AppConfig.backendTraceUrl(traceId)
        event.setTag("backend.trace_url", url)
        event.contexts.put("backend_trace", mapOf("trace_id" to traceId, "url" to url))
    }
}

/**
 * The Apollo integration already reports GraphQL errors returned with HTTP 200, grouped by
 * operation name, operation type and status code. This splits them further by the error code
 * in the response (`errors[0].extensions.code`), so a declined payment and a missing campaign
 * are separate issues, and adds the operation and code as searchable tags.
 *
 * The response body is on the event by default (Data Collection: incoming response bodies).
 * https://docs.sentry.io/platforms/android/integrations/apollo5/#capture-graphql-client-errors
 */
object GraphQLErrorGrouping {
    private const val APOLLO_MECHANISM = "SentryApollo5Interceptor"
    private val operationName = Regex("name: (\\w+)")

    fun apply(event: SentryEvent) {
        val exception = event.exceptions?.firstOrNull() ?: return
        if (exception.mechanism?.type != APOLLO_MECHANISM) return
        val body = event.contexts.response?.data as? String ?: return
        val error = runCatching { JSONObject(body).getJSONArray("errors").getJSONObject(0) }.getOrNull() ?: return

        val code = error.optJSONObject("extensions")?.optString("code")?.takeIf { it.isNotEmpty() } ?: "UNKNOWN"
        val operation = exception.value?.let { operationName.find(it)?.groupValues?.get(1) } ?: "unknown"

        event.fingerprints = listOf("graphql", operation, code)
        event.setTag("graphql.operation", operation)
        event.setTag("graphql.error_code", code)
    }
}
