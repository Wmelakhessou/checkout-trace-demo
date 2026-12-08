package io.sentry.demo.checkout

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import io.sentry.Sentry
import io.sentry.SpanStatus
import io.sentry.TransactionOptions
import io.sentry.android.replay.sentryReplayMask
import io.sentry.android.replay.sentryReplayUnmask
import io.sentry.demo.checkout.graphql.CampaignQuery
import io.sentry.demo.checkout.graphql.CampaignsQuery
import io.sentry.demo.checkout.graphql.DonateMutation
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent { MaterialTheme { CheckoutNav() } }
    }
}

@Composable
private fun CheckoutNav() {
    val nav = rememberNavController()
    NavHost(nav, startDestination = "campaigns") {
        composable("campaigns") {
            CampaignListScreen(
                onOpen = { nav.navigate("campaign/$it") },
                onSettings = { nav.navigate("settings") },
            )
        }
        composable("campaign/{id}") { entry ->
            val id = entry.arguments?.getString("id") ?: "1"
            CampaignScreen(
                id,
                onNativeDonate = { nav.navigate("pay/$id") },
                onWebDonate = { nav.navigate("web/$id") },
                onBack = { nav.popBackStack() },
            )
        }
        composable("pay/{id}") { entry ->
            NativePaymentScreen(entry.arguments?.getString("id") ?: "1", onBack = { nav.popBackStack() })
        }
        composable("web/{id}") { entry ->
            WebCheckoutScreen(entry.arguments?.getString("id") ?: "1", onBack = { nav.popBackStack() })
        }
        composable("settings") { SettingsScreen(onBack = { nav.popBackStack() }) }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AppScaffold(
    title: String,
    onBack: (() -> Unit)? = null,
    action: (@Composable () -> Unit)? = null,
    content: @Composable (Modifier) -> Unit,
) {
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(title, modifier = Modifier.sentryReplayUnmask()) },
                navigationIcon = {
                    if (onBack != null) TextButton(onClick = onBack) { Text("Back", Modifier.sentryReplayUnmask()) }
                },
                actions = { action?.invoke() },
            )
        },
    ) { padding -> content(Modifier.padding(padding)) }
}

@Composable
private fun CampaignListScreen(onOpen: (String) -> Unit, onSettings: () -> Unit) {
    var campaigns by remember { mutableStateOf<List<CampaignsQuery.Campaign>>(emptyList()) }
    var error by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(Unit) {
        runCatching { Network.apollo.query(CampaignsQuery()).execute() }
            .onSuccess { campaigns = it.data?.campaigns.orEmpty(); error = it.exception?.message }
            .onFailure { error = it.message }
    }
    AppScaffold("Campaigns", action = {
        TextButton(onClick = onSettings) { Text("Settings", Modifier.sentryReplayUnmask()) }
    }) { modifier ->
        LazyColumn(modifier.fillMaxSize()) {
            error?.let { item { Text("Could not load campaigns: $it", Modifier.padding(16.dp), color = Color.Red) } }
            items(campaigns) { c ->
                Column(
                    Modifier.fillMaxWidth().clickable { onOpen(c.id) }.padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Text(c.title, style = MaterialTheme.typography.titleMedium, modifier = Modifier.sentryReplayUnmask())
                    LinearProgressIndicator(progress = { c.raised.toFloat() / c.goal }, modifier = Modifier.fillMaxWidth())
                    Text("$${c.raised} raised of $${c.goal}", modifier = Modifier.sentryReplayUnmask())
                }
                HorizontalDivider()
            }
        }
    }
}

@Composable
private fun CampaignScreen(id: String, onNativeDonate: () -> Unit, onWebDonate: () -> Unit, onBack: () -> Unit) {
    var campaign by remember { mutableStateOf<CampaignQuery.Campaign?>(null) }
    var message by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(id) { campaign = Network.apollo.query(CampaignQuery(id)).execute().data?.campaign }

    AppScaffold("Campaign", onBack = onBack) { modifier ->
        Column(modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            campaign?.let { c ->
                Text(c.title, style = MaterialTheme.typography.headlineSmall, modifier = Modifier.sentryReplayUnmask())
                LinearProgressIndicator(progress = { c.raised.toFloat() / c.goal }, modifier = Modifier.fillMaxWidth())
                Text("$${c.raised} raised of $${c.goal}", modifier = Modifier.sentryReplayUnmask())
            }
            Button(onClick = onNativeDonate, Modifier.fillMaxWidth()) { Text("Donate natively", Modifier.sentryReplayUnmask()) }
            Button(onClick = onWebDonate, Modifier.fillMaxWidth()) { Text("Donate with web checkout", Modifier.sentryReplayUnmask()) }
            OutlinedButton(
                onClick = {
                    // A GraphQL error returned with HTTP 200 (CAMPAIGN_NOT_FOUND).
                    scope.launch {
                        val transaction = Sentry.startTransaction(
                            "Load campaign", "ui.action", TransactionOptions().apply { isBindToScope = true })
                        val response = Network.apollo.query(CampaignQuery("999")).execute()
                        transaction.finish(if (response.errors.isNullOrEmpty()) SpanStatus.OK else SpanStatus.NOT_FOUND)
                        message = "Could not load campaign: ${response.errors?.firstOrNull()?.message}" +
                            "\nTrace: ${transaction.spanContext.traceId}"
                    }
                },
                Modifier.fillMaxWidth(),
            ) { Text("Load a campaign that doesn't exist", Modifier.sentryReplayUnmask()) }
            message?.let { Text(it, color = Color.Red, modifier = Modifier.sentryReplayUnmask()) }
        }
    }
}

/** A native payment screen, to check Compose replay masking next to card data. */
@Composable
private fun NativePaymentScreen(campaignId: String, onBack: () -> Unit) {
    var amount by remember { mutableStateOf("50") }
    var card by remember { mutableStateOf("4242 4242 4242 4242") }
    var expiry by remember { mutableStateOf("12/29") }
    var cvc by remember { mutableStateOf("123") }
    var result by remember { mutableStateOf<Pair<Boolean, String>?>(null) }
    var submitting by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    fun donate() = scope.launch {
        submitting = true
        // A transaction for the user action, so the GraphQL request and the backend
        // spans hang under a named root in the trace.
        val transaction = Sentry.startTransaction(
            "Native donate", "ui.action", TransactionOptions().apply { isBindToScope = true })
        try {
            val response = Network.apollo.mutation(DonateMutation(campaignId, amount.toIntOrNull() ?: 0)).execute()
            val donation = response.data?.donate
            result = when {
                !response.errors.isNullOrEmpty() -> {
                    transaction.status = SpanStatus.INTERNAL_ERROR
                    false to "Declined: ${response.errors!!.first().message}"
                }
                donation != null -> true to "Thank you! ${donation.id} ${donation.status}"
                else -> {
                    transaction.status = SpanStatus.INTERNAL_ERROR
                    false to (response.exception?.message ?: "unknown error")
                }
            }
        } finally {
            transaction.finish()
            result = result?.let { it.first to "${it.second}\nTrace: ${transaction.spanContext.traceId}" }
            submitting = false
        }
    }

    AppScaffold("Payment", onBack = onBack) { modifier ->
        Column(modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text("Amount (USD)", Modifier.sentryReplayUnmask())
            OutlinedTextField(
                amount, { amount = it }, Modifier.fillMaxWidth(),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
            )
            Text("Amounts over $1,000 are declined by the payments service.", Modifier.sentryReplayUnmask())
            Text("Card", Modifier.sentryReplayUnmask())
            // Text is masked by default; card fields are marked explicitly so they stay masked
            // even if maskAllText is turned off.
            // https://docs.sentry.io/platforms/android/session-replay/privacy/
            OutlinedTextField(card, { card = it }, Modifier.fillMaxWidth().sentryReplayMask(), label = { Text("Card number") })
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                OutlinedTextField(expiry, { expiry = it }, Modifier.weight(1f).sentryReplayMask(), label = { Text("MM/YY") })
                OutlinedTextField(cvc, { cvc = it }, Modifier.weight(1f).sentryReplayMask(), label = { Text("CVC") })
            }
            Button(onClick = { donate() }, enabled = !submitting, modifier = Modifier.fillMaxWidth()) {
                Text(if (submitting) "Processing…" else "Donate", Modifier.sentryReplayUnmask())
            }
            result?.let { (ok, text) ->
                Text(text, color = if (ok) Color(0xFF2E7D32) else Color.Red, modifier = Modifier.sentryReplayUnmask())
            }
        }
    }
}

@Composable
private fun SettingsScreen(onBack: () -> Unit) {
    AppScaffold("Settings", onBack = onBack) { modifier ->
        Column(modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Allow session recording", Modifier.weight(1f).sentryReplayUnmask())
                Switch(
                    checked = ReplayConsent.choice == ReplayConsent.Choice.GRANTED,
                    onCheckedChange = { if (it) ReplayConsent.grant() else ReplayConsent.deny() },
                )
            }
            Text(
                "Nothing is recorded until you opt in. The web checkout follows the same choice.",
                Modifier.sentryReplayUnmask(),
            )
        }
    }
}
