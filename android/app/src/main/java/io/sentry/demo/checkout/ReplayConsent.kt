package io.sentry.demo.checkout

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import io.sentry.Sentry

/**
 * Session Replay only after the user opts in. Both sample rates are 0 in SentrySetup, so the
 * SDK never starts a replay on its own; this starts and stops it.
 * https://docs.sentry.io/platforms/android/session-replay/
 */
object ReplayConsent {
    enum class Choice { UNKNOWN, GRANTED, DENIED }

    private const val KEY = "replay_consent"
    private lateinit var prefs: SharedPreferences

    var choice by mutableStateOf(Choice.UNKNOWN)
        private set

    /** The value passed to the web checkout, so its Browser SDK follows the same choice. */
    val webValue: String get() = if (choice == Choice.GRANTED) "granted" else "denied"

    fun init(context: Context) {
        prefs = context.getSharedPreferences("checkout", Context.MODE_PRIVATE)
        choice = Choice.valueOf(prefs.getString(KEY, Choice.UNKNOWN.name)!!)
        if (choice == Choice.GRANTED) Sentry.replay().start()
    }

    fun grant() {
        save(Choice.GRANTED)
        Sentry.replay().start()
    }

    fun deny() {
        save(Choice.DENIED)
        Sentry.replay().stop()
    }

    private fun save(value: Choice) {
        choice = value
        prefs.edit().putString(KEY, value.name).apply()
    }
}
