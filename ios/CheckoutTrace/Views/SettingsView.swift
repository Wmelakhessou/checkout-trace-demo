import SentrySwift
import SwiftUI

struct SettingsView: View {
    @Environment(ReplayConsent.self) private var consent
    @Environment(\.dismiss) private var dismiss
    @State private var maskPreview = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Privacy") {
                    Toggle("Allow session recording", isOn: Binding(
                        get: { consent.choice == .granted },
                        set: { $0 ? consent.grant() : consent.deny() }
                    ))
                }
                #if DEBUG
                Section("Debug") {
                    // https://docs.sentry.io/platforms/apple/guides/ios/session-replay/customredact/#debugging-session-replay-masking
                    Toggle("Show replay mask preview", isOn: $maskPreview)
                        .onChange(of: maskPreview) { _, on in
                            on ? SentrySDK.replay.showMaskPreview(0.5) : SentrySDK.replay.hideMaskPreview()
                        }
                    Button("Capture a test error") {
                        SentrySDK.capture(error: NSError(domain: "CheckoutTraceTest", code: 1))
                    }
                }
                #endif
            }
            .navigationTitle("Settings")
            .toolbar { Button("Done") { dismiss() } }
        }
        .sentryReplayUnmask()
    }
}
