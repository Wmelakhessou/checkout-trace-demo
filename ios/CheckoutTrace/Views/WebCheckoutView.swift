import SentrySwift
import SwiftUI
import WebKit

/// Opens the web checkout in a WKWebView: native -> web -> back to native.
///
/// options.webViewTracing (see SentrySetup) injects the current trace into the page,
/// so the web page's pageload and its GraphQL calls join the native trace.
/// We start a transaction for the whole checkout before the page loads, so the
/// injected trace carries a sampling decision and the web part nests under it.
struct WebCheckoutView: View {
    let campaignId: String
    @Environment(ReplayConsent.self) private var consent
    @Environment(\.dismiss) private var dismiss
    @State private var transaction: (any Span)?
    @State private var outcome: String?

    var body: some View {
        ZStack(alignment: .bottom) {
            if let transaction {
                CheckoutWebView(url: checkoutURL) { message in
                    finish(with: message)
                }
                .id(transaction.spanId.sentrySpanIdString)
            }
            if let outcome {
                Text(outcome)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(.thinMaterial)
                    .sentryReplayUnmask()
            }
        }
        .navigationTitle("Checkout")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if transaction == nil {
                transaction = SentrySDK.startTransaction(
                    name: "Web checkout", operation: "ui.checkout", bindToScope: true)
                transaction?.setData(value: campaignId, key: "campaign.id")
            }
        }
        .onDisappear {
            // User backed out before the page reported a result.
            if let transaction, !transaction.isFinished {
                transaction.finish(status: .cancelled)
            }
        }
    }

    private var checkoutURL: URL {
        var components = URLComponents(url: AppConfig.checkoutURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "campaign", value: campaignId),
            // The web page's JS SDK follows the same Session Replay choice.
            URLQueryItem(name: "replayConsent", value: consent.webValue),
        ]
        return components.url!
    }

    private func finish(with message: [String: Any]) {
        let status = message["status"] as? String ?? "unknown"
        let crumb = Breadcrumb(level: status == "succeeded" ? .info : .error, category: "checkout.webview")
        crumb.message = "Web checkout reported \(status)"
        for (key, value) in message { crumb.setData(value: value, key: key) }
        SentrySDK.addBreadcrumb(crumb)

        transaction?.finish(status: status == "succeeded" ? .ok : .internalError)
        outcome = status == "succeeded"
            ? "Donation complete (\(message["donationId"] as? String ?? "")). Returning…"
            : "Checkout failed: \(message["reason"] as? String ?? status)"

        if status == "succeeded" {
            Task {
                try? await Task.sleep(for: .seconds(2))
                dismiss()
            }
        }
    }
}

/// WKWebView with a `checkout` message handler for the page to talk back to the app.
struct CheckoutWebView: UIViewRepresentable {
    let url: URL
    let onMessage: @MainActor ([String: Any]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onMessage: onMessage) }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(context.coordinator, name: "checkout")
        let webView = WKWebView(frame: .zero, configuration: configuration)
        #if DEBUG
        webView.isInspectable = true
        #endif
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "checkout")
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        let onMessage: @MainActor ([String: Any]) -> Void
        init(onMessage: @escaping @MainActor ([String: Any]) -> Void) { self.onMessage = onMessage }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any] else { return }
            MainActor.assumeIsolated { onMessage(body) }
        }
    }
}
