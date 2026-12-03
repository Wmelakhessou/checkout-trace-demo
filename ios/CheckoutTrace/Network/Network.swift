import Apollo
import ApolloAPI
import Foundation

/// Apollo iOS client. Sentry instruments URLSession automatically, so every
/// request gets an http.client span plus sentry-trace / baggage / traceparent headers.
final class Network: Sendable {
    static let shared = Network()

    let apollo: ApolloClient

    private init() {
        let store = ApolloStore(cache: InMemoryNormalizedCache())
        let transport = RequestChainNetworkTransport(
            urlSession: URLSession(configuration: .default),
            interceptorProvider: AppInterceptorProvider(),
            store: store,
            endpointURL: AppConfig.graphqlURL
        )
        apollo = ApolloClient(networkTransport: transport, store: store)
    }
}

/// Apollo's default interceptors, plus one that reports GraphQL errors to Sentry.
struct AppInterceptorProvider: InterceptorProvider {
    func graphQLInterceptors<Operation: GraphQLOperation>(
        for operation: Operation
    ) -> [any GraphQLInterceptor] {
        DefaultInterceptorProvider.shared.graphQLInterceptors(for: operation)
            + [SentryGraphQLErrorInterceptor()]
    }
}
