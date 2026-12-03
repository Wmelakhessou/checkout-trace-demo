import SentrySwift
import SwiftUI

@main
struct CheckoutTraceApp: App {
    @State private var consent = ReplayConsent()

    init() {
        // Initialize as early as possible, on the main thread.
        SentrySetup.start()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(consent)
                .onAppear { consent.applyStoredChoice() }
        }
    }
}
