import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
    id("com.apollographql.apollo")
}

// The DSN lives in the git-ignored secrets.properties. The other values default
// to the local setup in the README (adb reverse makes localhost the Mac).
val secrets = Properties().apply {
    rootProject.file("secrets.properties").takeIf { it.exists() }?.inputStream()?.use { load(it) }
}
fun config(key: String, default: String): String =
    secrets.getProperty(key) ?: providers.gradleProperty(key).orNull ?: default

android {
    namespace = "io.sentry.demo.checkout"
    compileSdk = 37
    compileSdkMinor = 2

    defaultConfig {
        applicationId = "io.sentry.demo.checkout"
        minSdk = 26
        targetSdk = 36
        versionCode = 1
        versionName = "1.0"

        buildConfigField("String", "SENTRY_DSN", "\"${config("SENTRY_DSN", "")}\"")
        buildConfigField("String", "GRAPHQL_URL", "\"${config("GRAPHQL_URL", "http://localhost:4000/graphql")}\"")
        // The WebView only receives the trace over HTTPS, so the checkout page is served over HTTPS here.
        buildConfigField("String", "CHECKOUT_URL", "\"${config("CHECKOUT_URL", "https://localhost:5443/")}\"")
        // Jaeger here. For Coralogix:
        // https://<team>.<region>.coralogix.com/#/explore?dataset=spans&query=trace_id:%22{traceId}%22&groupBy=service.name
        buildConfigField(
            "String",
            "BACKEND_TRACE_URL_TEMPLATE",
            "\"${config("BACKEND_TRACE_URL_TEMPLATE", "http://localhost:16686/trace/{traceId}")}\"",
        )
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

apollo {
    service("checkout") {
        packageName.set("io.sentry.demo.checkout.graphql")
    }
}

dependencies {
    // https://docs.sentry.io/platforms/android/manual-setup/
    implementation("io.sentry:sentry-android:8.67.0")
    // https://docs.sentry.io/platforms/android/integrations/apollo5/
    implementation("io.sentry:sentry-apollo-5:8.67.0")
    implementation("com.apollographql.apollo:apollo-runtime:5.2.0")
    // Required by SentryWebViewTracing: https://docs.sentry.io/platforms/android/configuration/webview/#connect-traces
    implementation("androidx.webkit:webkit:1.18.0")

    implementation(platform("androidx.compose:compose-bom:2026.12.00"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.activity:activity-compose:1.13.0")
    implementation("androidx.navigation:navigation-compose:2.10.2")
}
