import Foundation

/// Endpoints and keys, read from Info.plist (filled from Config/*.xcconfig).
enum AppConfig {
    private static func value(_ key: String) -> String {
        (Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "")
            .trimmingCharacters(in: .whitespaces)
    }

    static var sentryDSN: String { value("SentryDSN") }
    static var graphqlURL: URL { URL(string: value("GraphQLURL"))! }
    static var checkoutURL: URL { URL(string: value("CheckoutURL"))! }

    /// The backend tracing tool's page for a trace (Jaeger here, Coralogix in production).
    static func backendTraceURL(traceId: String) -> String {
        value("BackendTraceURLTemplate").replacingOccurrences(of: "{traceId}", with: traceId)
    }

    /// Hosts we trust with trace headers / injected trace context.
    static var apiHost: String { graphqlURL.host() ?? "localhost" }
    static var webHost: String { checkoutURL.host() ?? "localhost" }
}
