package io.sentry.demo.checkout

import java.net.URI

/** Values from app/build.gradle.kts (DSN from the git-ignored secrets.properties). */
object AppConfig {
    const val SENTRY_DSN = BuildConfig.SENTRY_DSN
    const val GRAPHQL_URL = BuildConfig.GRAPHQL_URL
    const val CHECKOUT_URL = BuildConfig.CHECKOUT_URL

    /** Matched against request URLs by tracePropagationTargets, e.g. "localhost:4000". */
    val apiHost: String get() = hostAndPort(GRAPHQL_URL)

    /** The checkout page's host, e.g. "localhost:5443". */
    val webHost: String get() = hostAndPort(CHECKOUT_URL)

    fun backendTraceUrl(traceId: String): String =
        BuildConfig.BACKEND_TRACE_URL_TEMPLATE.replace("{traceId}", traceId)

    private fun hostAndPort(url: String): String {
        val uri = URI(url)
        return if (uri.port == -1) uri.host else "${uri.host}:${uri.port}"
    }
}
