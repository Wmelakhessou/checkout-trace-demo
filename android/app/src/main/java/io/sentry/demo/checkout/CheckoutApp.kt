package io.sentry.demo.checkout

import android.app.Application
import com.apollographql.apollo.ApolloClient
import io.sentry.apollo5.sentryTracing

class CheckoutApp : Application() {
    override fun onCreate() {
        super.onCreate()
        SentrySetup.start(this)
    }
}

object Network {
    // Spans for each GraphQL operation, trace headers (incl. traceparent) on requests to
    // tracePropagationTargets, and GraphQL errors returned with HTTP 200 reported as Sentry errors.
    // https://docs.sentry.io/platforms/android/integrations/apollo5/
    val apollo: ApolloClient by lazy {
        ApolloClient.Builder()
            .serverUrl(AppConfig.GRAPHQL_URL)
            .sentryTracing()
            .build()
    }
}
