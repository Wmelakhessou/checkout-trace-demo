import SentrySwift
import SwiftUI

/// A native payment screen, to check SwiftUI replay masking next to card data.
struct NativePaymentView: View {
    let campaignId: String
    @State private var amount = "50"
    @State private var cardNumber = "4242 4242 4242 4242"
    @State private var expiry = "12/29"
    @State private var cvc = "123"
    @State private var result: (ok: Bool, text: String)?
    @State private var submitting = false

    var body: some View {
        Form {
            Section {
                TextField("Amount", text: $amount).keyboardType(.numberPad)
            } header: {
                Text("Amount (USD)").sentryReplayUnmask()
            } footer: {
                Text("Amounts over $1,000 are declined by the payments service.").sentryReplayUnmask()
            }

            Section {
                TextField("Card number", text: $cardNumber).keyboardType(.numberPad)
                    .sentryReplayMask()
                HStack {
                    TextField("MM/YY", text: $expiry).sentryReplayMask()
                    TextField("CVC", text: $cvc).sentryReplayMask()
                }
            } header: {
                Text("Card").sentryReplayUnmask()
            }

            Section {
                Button(submitting ? "Processing…" : "Donate") { Task { await donate() } }
                    .disabled(submitting)
                    .sentryReplayUnmask()
                if let result {
                    Text(result.text).foregroundStyle(result.ok ? .green : .red).sentryReplayUnmask()
                }
            }
        }
        .navigationTitle("Payment")
        .onAppear {
            // Card entry: keep recording the (masked) screen but not where the user taps.
            // https://docs.sentry.io/platforms/apple/guides/ios/session-replay/#pause-touch-tracking-on-sensitive-screens
            SentrySDK.replay.pauseTouchTracking()
        }
        .onDisappear { SentrySDK.replay.resumeTouchTracking() }
    }

    private func donate() async {
        submitting = true
        defer { submitting = false }

        // A transaction for the user action, so the GraphQL request and the backend
        // spans hang under a named root in the trace.
        let transaction = SentrySDK.startTransaction(name: "Native donate", operation: "ui.action", bindToScope: true)
        defer { transaction.finish() }

        do {
            let response = try await Network.shared.apollo.perform(
                mutation: CheckoutAPI.DonateMutation(campaignId: campaignId, amount: Int32(amount) ?? 0))
            if let gqlError = response.errors?.first {
                transaction.status = .internalError
                result = (false, "Declined: \(gqlError.message ?? "unknown error")")
            } else if let donation = response.data?.donate {
                result = (true, "Thank you! \(donation.id) \(donation.status)")
            }
        } catch {
            transaction.status = .internalError
            result = (false, error.localizedDescription)
        }
        result?.text += "\nTrace: \(transaction.traceId.sentryIdString)"
    }
}
