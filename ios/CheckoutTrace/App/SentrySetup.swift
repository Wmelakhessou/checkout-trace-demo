import Foundation
import SentrySwift

/// Sentry Cocoa setup. Each option links to the doc page it comes from.
enum SentrySetup {
    static func start() {
        SentrySDK.start { options in
            // https://docs.sentry.io/platforms/apple/guides/ios/
            options.dsn = AppConfig.sentryDSN
            options.debug = true
            options.environment = "local"

            // Tracing. Demo value; the proposal assumes a lower rate in production.
            options.tracesSampleRate = 1.0

            // Distributed tracing to the OTel backend.
            // https://docs.sentry.io/platforms/apple/guides/ios/tracing/trace-propagation/
            // Only our API receives trace headers...
            options.tracePropagationTargets = [AppConfig.apiHost]
            // ...and they include the W3C `traceparent` header that OTel understands.
            options.enablePropagateTraceparent = true

            // Adds the GraphQL operation name to HTTP breadcrumbs and failed-request events.
            // https://docs.sentry.io/platforms/apple/guides/ios/configuration/graphql-operation-tracking/
            options.enableGraphQLOperationTracking = true

            // Inject the current trace into every WKWebView that loads our checkout host,
            // so the web page's Sentry Browser SDK continues the same trace.
            // https://docs.sentry.io/platforms/apple/guides/ios/configuration/webview/#automatic-trace-propagation
            options.webViewTracing = SentryWebViewTracingOptions(allowedHosts: [AppConfig.webHost])

            // Session Replay is consent-gated: no automatic sampling, ReplayConsent
            // starts it with SentrySDK.replay.start() after the user opts in.
            // https://docs.sentry.io/platforms/apple/guides/ios/session-replay/configuration/#disable-automatic-replay-sampling
            options.sessionReplay.sessionSampleRate = 0.0
            options.sessionReplay.onErrorSampleRate = 0.0

            // One click from a Sentry event to the same trace in the backend tool:
            // every event gets the backend trace URL as a tag and a context.
            // https://docs.sentry.io/platforms/apple/guides/ios/configuration/filtering/#using-before-send
            options.beforeSend = { event in
                BackendTraceLink.add(to: event)
                return event
            }
        }
    }
}

/// Adds the backend tracing tool's URL for the event's trace ID.
enum BackendTraceLink {
    static func add(to event: Event) {
        guard let traceId = traceId(of: event) else { return }
        let url = AppConfig.backendTraceURL(traceId: traceId)
        event.tags = (event.tags ?? [:]).merging(["backend.trace_url": url]) { _, new in new }
        var context = event.context ?? [:]
        context["backend_trace"] = ["trace_id": traceId, "url": url]
        event.context = context
    }

    private static func traceId(of event: Event) -> String? {
        // On a transaction, beforeSend still sees the scope's trace context, not the
        // transaction's own trace (that is set later, at serialization). Its child
        // spans carry the right trace ID.
        if let transaction = event as? Transaction {
            return transaction.spans.first?.traceId.sentryIdString
        }
        return event.context?["trace"]?["trace_id"] as? String
    }
}
