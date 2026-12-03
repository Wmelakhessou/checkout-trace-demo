// Sentry Browser SDK setup for the checkout WebView.
// Follows https://docs.sentry.io/platforms/javascript/ (npm install path).
import * as Sentry from '@sentry/browser';

const GRAPHQL_URL = import.meta.env.VITE_GRAPHQL_URL ?? 'http://localhost:4000/graphql';
// Where a trace ID opens in the backend tracing tool (Jaeger here, Coralogix in production).
const BACKEND_TRACE_URL_TEMPLATE =
  import.meta.env.VITE_BACKEND_TRACE_URL_TEMPLATE ?? 'http://localhost:16686/trace/{traceId}';

const backendTraceURL = (traceId) => BACKEND_TRACE_URL_TEMPLATE.replace('{traceId}', traceId);

// One click from a Sentry event to the same trace in the backend tool.
// https://docs.sentry.io/platforms/javascript/configuration/filtering/
function addBackendTraceLink(event) {
  const traceId = event.contexts?.trace?.trace_id;
  if (traceId) {
    const url = backendTraceURL(traceId);
    event.tags = { ...event.tags, 'backend.trace_url': url };
    event.contexts = { ...event.contexts, backend_trace: { trace_id: traceId, url } };
  }
  return event;
}

// SDK 11 streams spans by default (traceLifecycle: 'stream'), so spans don't go
// through beforeSendTransaction. Add the same link to each segment (root) span.
function addBackendTraceLinkToSpan(span) {
  if (span.is_segment && span.trace_id) {
    span.attributes = { ...span.attributes, 'backend.trace_url': backendTraceURL(span.trace_id) };
  }
  return span;
}

Sentry.init({
  dsn: import.meta.env.VITE_SENTRY_DSN,
  release: 'checkout-webview@1.0.0',
  environment: 'local',

  integrations: [
    // Tracing. On pageload it continues the trace the native app injected as
    // sentry-trace / baggage <meta> tags (Cocoa options.webViewTracing).
    Sentry.browserTracingIntegration(),
    // Names fetch spans and breadcrumbs after the GraphQL operation.
    Sentry.graphqlClientIntegration({ endpoints: [/\/graphql$/] }),
    // Session Replay is NOT added here. It is added only after the user
    // consents (see enableReplay below), so nothing is recorded before that.
  ],

  // Demo default 1.0. Set VITE_TRACES_SAMPLE_RATE=0 to see what an unsampled session sends.
  tracesSampleRate: Number(import.meta.env.VITE_TRACES_SAMPLE_RATE ?? 1.0),
  // Only our own API gets trace headers.
  tracePropagationTargets: ['localhost', GRAPHQL_URL],
  // Also send the W3C traceparent header, so the OTel backend continues the trace.
  propagateTraceparent: true,

  beforeSend: addBackendTraceLink,
  beforeSendSpan: addBackendTraceLinkToSpan,

  // Replay sample rates are set at init even though the integration is added later.
  replaysSessionSampleRate: Number(import.meta.env.VITE_REPLAYS_SESSION_SAMPLE_RATE ?? 1.0),
  replaysOnErrorSampleRate: Number(import.meta.env.VITE_REPLAYS_ON_ERROR_SAMPLE_RATE ?? 1.0),
});

Sentry.setTag('surface', 'webview');

let replayEnabled = false;

// Called when the user consents to session recording, either from the native
// app (passed in the URL) or from the in-page banner.
export function enableReplay() {
  if (replayEnabled) return;
  replayEnabled = true;
  Sentry.addIntegration(
    Sentry.replayIntegration({
      // Defaults: all text and inputs masked, media blocked. Unmask only the
      // static, non-sensitive parts of the page.
      unmask: ['.sentry-unmask'],
    }),
  );
}

export { Sentry };
