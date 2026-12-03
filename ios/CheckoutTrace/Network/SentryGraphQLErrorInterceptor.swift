import Apollo
import ApolloAPI
import Foundation
import SentrySwift

/// GraphQL servers answer HTTP 200 even when an operation fails, with the failure
/// in the response's `errors` array. Sentry's HTTP client error capture only looks
/// at status codes (500-599 by default), so these errors are invisible to it.
///
/// This Apollo interceptor inspects every parsed response and reports `errors` to
/// Sentry, grouped by operation name + error code.
struct SentryGraphQLErrorInterceptor: GraphQLInterceptor {
    func intercept<Request: GraphQLRequest>(
        request: Request,
        next: NextInterceptorFunction<Request>
    ) async throws -> InterceptorResultStream<Request> {
        let operationName = Request.Operation.operationName
        let operationType = String(describing: Request.Operation.operationType)

        return await next(request).map { parsed in
            if let errors = parsed.result.errors, !errors.isEmpty {
                Self.report(errors, operationName: operationName, operationType: operationType)
            }
            return parsed
        }
    }

    private static func report(_ errors: [GraphQLError], operationName: String, operationType: String) {
        let first = errors[0]
        let code = first.extensions?["code"] as? String ?? "UNKNOWN"
        let error = GraphQLOperationError(
            operationName: operationName,
            code: code,
            message: first.message ?? "GraphQL error"
        )

        SentrySDK.capture(error: error) { scope in
            // One issue per operation + error code, regardless of message text.
            scope.setFingerprint(["graphql", operationName, code])
            scope.setTag(value: operationName, key: "graphql.operation")
            scope.setTag(value: code, key: "graphql.error_code")
            scope.setContext(value: [
                "operation_name": operationName,
                "operation_type": operationType,
                "errors": errors.map { err in
                    [
                        "message": err.message ?? "",
                        "code": err.extensions?["code"] as? String ?? "",
                        "path": err.path?.map { "\($0)" }.joined(separator: ".") ?? "",
                    ]
                },
            ], key: "graphql")
        }
    }
}

/// A Swift error that reads well as a Sentry issue title.
struct GraphQLOperationError: Error, CustomNSError, CustomStringConvertible {
    let operationName: String
    let code: String
    let message: String

    var description: String { "\(operationName) failed: \(code) – \(message)" }

    static var errorDomain: String { "GraphQLOperationError" }
    var errorCode: Int { 0 }
    var errorUserInfo: [String: Any] { [NSLocalizedDescriptionKey: description] }
}
