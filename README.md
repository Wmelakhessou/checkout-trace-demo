# checkout-trace-demo

A prototype that traces a mobile checkout end to end with Sentry on the client and **OpenTelemetry only** on the backend:

```
SwiftUI app (Sentry Cocoa)  ──webViewTracing──▶  checkout page in WKWebView (Sentry Browser SDK + Replay)
Compose app (Sentry Android) ─addTracePropagation─▶  same page in an Android WebView (AndroidView)
   │ traceparent + sentry-trace                         │ traceparent
   └───────────────────────┬────────────────────────────┘
                           ▼
          checkout-gateway (Apollo Server, OTel)  ──▶  checkout-payments (Express, OTel)
                           │ OTLP/HTTP
                           ▼
                     Jaeger (localhost:16686)
```

Sentry is set up as the docs describe (links in the code comments). The backend has no Sentry SDK. It runs OpenTelemetry's zero-code Node instrumentation, and Jaeger stands in for whichever OTel backend you use (Coralogix, New Relic and others).

## Run it

Prereqs: Node 22, Xcode, Homebrew `xcodegen`. Jaeger and `apollo-ios-cli` live in `.tools/bin` (git-ignored). The Jaeger binary is the official v2 release; download it into `.tools/bin` if it's missing.

```bash
./.tools/bin/jaeger                                   # UI on http://localhost:16686, OTLP on :4317/:4318
```
```bash
cd backend && npm install && ./run.sh payments        # :4001
```
```bash
cd backend && ./run.sh gateway                        # :4000/graphql
```
```bash
cd web && cp .env.example .env.local && npm install && npm run dev   # set VITE_SENTRY_DSN (Browser JS project)
```
```bash
cd ios && cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig && xcodegen generate && open CheckoutTrace.xcodeproj
```

Set the iOS project DSN in `Secrets.xcconfig`. After you change `graphql/*.graphql`, regenerate the Apollo code with `../.tools/bin/apollo-ios-cli generate`.

### Android (Jetpack Compose)

Prereqs: JDK 17, the Android SDK and an emulator (Android Studio, or Homebrew `openjdk@17` + `android-commandlinetools`).

The Android WebView only receives the app's trace on HTTPS pages, so the checkout page runs on a second, HTTPS dev server. It proxies `/graphql` to the gateway, because an HTTPS page can't call the HTTP gateway.

```bash
cd web && mkdir -p .cert && openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost,IP:127.0.0.1" -keyout .cert/localhost-key.pem -out .cert/localhost.pem
```
```bash
cd web && HTTPS=1 VITE_GRAPHQL_URL=https://localhost:5443/graphql npx vite --host 127.0.0.1 --port 5443 --strictPort --bypass-lock
```
```bash
adb reverse tcp:4000 tcp:4000 && adb reverse tcp:5443 tcp:5443   # the emulator's localhost is now the Mac
```
```bash
cd android && cp secrets.example.properties secrets.properties && ./gradlew installDebug   # set SENTRY_DSN (Android project)
```

The debug build accepts the self-signed certificate for `localhost` only (`WebCheckoutScreen.kt`). A real checkout host has a valid certificate and needs none of this.

## What each piece shows

| Ask | Where |
|---|---|
| W3C `traceparent` from mobile to an OTel backend | `ios/.../SentrySetup.swift` (`enablePropagateTraceparent`, `tracePropagationTargets`), `web/src/sentry.js` (`propagateTraceparent`) |
| Native → WebView → backend in one trace | `options.webViewTracing` + `WebCheckoutView.swift`, where a transaction is active before the page loads |
| GraphQL errors returned as HTTP 200 on iOS | `ios/.../SentryGraphQLErrorInterceptor.swift` (Apollo iOS 2 `GraphQLInterceptor`) |
| Same on the web | `web/src/graphql.js` |
| Backend span marked as an error despite the 200 | `backend/gateway/server.js` (`otelErrorPlugin`) |
| Replay only after consent | `ios/.../ReplayConsent.swift` (sample rates 0, `SentrySDK.replay.start()`), `web/src/sentry.js` (`addIntegration` on consent) |
| SwiftUI masking near payment | `NativePaymentView.swift` (`sentryReplayMask/Unmask`, `pauseTouchTracking`) |
| Android: `traceparent` to the backend | `android/.../SentrySetup.kt` (`isPropagateTraceparent`, `tracePropagationTargets`) |
| Android: native → WebView (Compose `AndroidView`) | `options.webViewTracing.allowedHosts` + `SentryWebViewTracing.addTracePropagation(webView)` before `loadUrl` in `WebCheckoutScreen.kt` |
| Android: GraphQL errors returned as HTTP 200 | Apollo Kotlin 5 + `sentryTracing()` (built in). `GraphQLErrorGrouping` in `SentrySetup.kt` splits issues by error code |
| Android: replay only after consent | `ReplayConsent.kt` (sample rates 0, `Sentry.replay().start()`), Compose `Modifier.sentryReplayMask()` on card fields |

## Results (Dec 3, 2026)

**One trace ID across native, WebView and backend.** In one run, trace `a9817e087823420ba46813e861dcff00` contains:

```
Sentry (checkout-ios)      Web checkout                 ui.checkout   <- native, started before the page loads
Sentry (checkout-webview)  ├─ Pageload                  pageload      <- continues the trace the app injected
                           │  └─ POST /graphql          http.client   span 818ec88f2b740678
                           └─ checkout.donate           ui.action
                              └─ POST /graphql          http.client   span 9d813aa69b820a7f
Jaeger (OTel)              POST /graphql   parent 818ec88f2b740678   (checkout-gateway)
                           POST /graphql   parent 9d813aa69b820a7f   (checkout-gateway -> checkout-payments, ERROR PAYMENT_DECLINED)
```

The backend spans' parents are the WebView's `http.client` span IDs, so the three hops share one trace. The native Donate screen works the same way, without the WebView.

**HTTP 200 GraphQL errors become Sentry issues** on iOS (`CHECKOUT-IOS-1`) and on web (`CHECKOUT-WEBVIEW-1/2`), grouped by operation + error code.

**Replays:** native and WebView replays are separate recordings. Each replay lists its trace IDs, which is the hook for finding a session in the backend tool.

### Android (Dec 8, 2026, Sentry Android 8.67.0, Apollo Kotlin 5.2, Android 15 emulator)

Web checkout, trace `fa69be8c2c39443683dd7bd5b060c406`:

```
Sentry (checkout-android)  Web checkout                 ui.checkout   span 55646c66386240ac  <- Compose screen, before loadUrl
Sentry (checkout-webview)  ├─ Pageload                  pageload      parent 55646c66386240ac
                           │  └─ POST /graphql          http.client   span ab2240ea32087658
                           └─ checkout.donate           ui.action     parent 55646c66386240ac
                              └─ POST /graphql          http.client   span 8d9c61185370af2f
Jaeger (OTel)              POST /graphql   parent ab2240ea32087658   (checkout-gateway)
                           POST /graphql   parent 8d9c61185370af2f   (checkout-gateway -> checkout-payments, ERROR PAYMENT_DECLINED)
```

Native donate, trace `5b2d3db6df5c42a59aab43f134073781`: `Native donate` → Apollo `mutation Donate` (span `02ee3ce02fd94e5a`) → Jaeger `POST /graphql` with parent `02ee3ce02fd94e5a`.

- **GraphQL errors with HTTP 200:** the Apollo integration reported both without custom code: `CHECKOUT-ANDROID-1` (Donate, `PAYMENT_DECLINED`) and `CHECKOUT-ANDROID-2` (Campaign, `CAMPAIGN_NOT_FOUND`). Out of the box it groups by operation name, type and status code. `GraphQLErrorGrouping` adds the error code to the fingerprint and as the `graphql.error_code` tag.
- **Backend link:** `backend.trace_url` tag and `backend_trace` context on errors and transactions (`beforeSend` / `beforeSendTransaction`).
- **Replays:** two, linked by trace: native `8dea0aa6…` (checkout-android) and web `1c6dc7f8…` (checkout-webview) both list trace `fa69be8c…`. The Android SDK masks the whole WebView in the native replay by default.

Differences from iOS: the WebView needs one `addTracePropagation(webView)` call before `loadUrl` (iOS injects automatically), the `androidx.webkit` dependency, and an HTTPS page. Start a transaction before loading the page: without an active span, the injected trace has no sampling decision, and requests send `traceparent …-00`.

## From Sentry to the backend trace

Every Sentry error, and the root span of every trace segment (transaction), carries the backend tool's URL for its trace:

- errors: tag `backend.trace_url`, and context `backend_trace` with `trace_id` and `url`
- root spans / transactions: `backend.trace_url` attribute or tag, so it shows in the trace view's span details and can be a column in Explore
- web: `beforeSend` for errors, and `beforeSendSpan` for spans (`web/src/sentry.js`). SDK 11 streams spans by default, so `beforeSendTransaction` is never called.
- iOS: `beforeSend`, which Cocoa 9.x calls for errors and transactions (`ios/.../SentrySetup.swift`)
- the URL comes from a template: `VITE_BACKEND_TRACE_URL_TEMPLATE` (web) and `BACKEND_TRACE_URL_TEMPLATE` in `ios/Config/App.xcconfig`. `{traceId}` is replaced.

| Backend | Template |
|---|---|
| Jaeger (this repo) | `http://localhost:16686/trace/{traceId}` |
| Coralogix | `https://<team>.<region>.coralogix.com/#/explore?dataset=spans&query=trace_id:%22{traceId}%22&groupBy=service.name` ([deep links](https://coralogix.com/docs/user-guides/data_exploration/deep-links/)). Explore defaults to the last hour, so add a `duration` or `from`/`to` range that covers older traces. |

Without the link, the trace ID can be copied from the trace view header or the event's Trace context.

iOS note: in `beforeSend`, a Cocoa transaction still carries the scope's trace context, not its own. The code reads the trace ID from the transaction's child spans instead.

## Agent / CLI test

Both start from Sentry and end in the backend tool, using only the trace ID.

- **Sentry CLI** ([cli.sentry.dev](https://cli.sentry.dev)): `scripts/issue-to-backend.sh <org>/<ISSUE-ID>` reads the latest event's trace ID with `sentry issue view --json`, then prints the backend spans. Also useful: `sentry trace view <org>/<project>/<trace-id>`, `sentry replay view`.
- **Sentry MCP**: `get_issue_details` → `event.contexts.trace.trace_id` → `get_trace_details`. Or `search_replays` → `traceIds`. Then fetch the backend side.
- **Backend side**: `scripts/backend-trace.py <trace-id>` reads Jaeger's API (`/api/traces/<id>`). With Coralogix, the equivalent is its MCP server (`query_dataprime` on the spans dataset, filtered on the trace ID) or its API.

## Sampling: why the backend sampler matters

The client decides whether a trace is sampled (`tracesSampleRate`). It sends the decision in `traceparent` (`…-01` sampled, `…-00` not). Errors are captured either way, and **an error always has a trace ID, even in an unsampled trace.**

The backend's sampler decides whether it keeps its spans. Tested with `VITE_TRACES_SAMPLE_RATE=0` (every session unsampled), clicking "Donate $5,000":

| Backend sampler | Sentry | Backend (Jaeger) |
|---|---|---|
| `parentbased_always_on` (OTel default) | error with trace ID `719e704c…` | **nothing**: the backend followed `-00` and dropped the trace |
| `always_on` | error with trace ID `172aa279…` | full trace, gateway → payments, `PAYMENT_DECLINED` |

So with a 10–25% client rate and the OTel default sampler, most Sentry errors point at traces the backend never kept. Options:

1. **The backend keeps its own sampling** and ignores the client's decision (`always_on`, its own ratio, or tail sampling in the Collector that keeps errors). The link works for every trace the backend kept.
2. **The backend follows the client** (the default). Backend volume follows the client rate, but errors in unsampled sessions have no backend trace.

To reproduce: run the gateway twice (`./run.sh gateway` and `PORT=4100 OTEL_TRACES_SAMPLER=always_on ./run.sh gateway`), then run a second web dev server with `VITE_TRACES_SAMPLE_RATE=0` against each (for example `VITE_TRACES_SAMPLE_RATE=0 VITE_GRAPHQL_URL=http://localhost:4100/graphql npx vite --host 127.0.0.1 --port 5175 --bypass-lock`). See [Sentry with OTel](https://docs.sentry.io/concepts/otlp/sentry-with-otel/).
