import SentrySwift
import SwiftUI

enum Route: Hashable {
    case campaign(id: String)
    case nativePayment(campaignId: String)
    case webCheckout(campaignId: String)

    var screenName: String {
        switch self {
        case .campaign: "Campaign"
        case .nativePayment: "Native Payment"
        case .webCheckout: "Web Checkout"
        }
    }

    @MainActor @ViewBuilder var view: some View {
        switch self {
        case .campaign(let id): CampaignDetailView(campaignId: id)
        case .nativePayment(let id): NativePaymentView(campaignId: id)
        case .webCheckout(let id): WebCheckoutView(campaignId: id)
        }
    }
}

struct RootView: View {
    @State private var path: [Route] = []
    @State private var showSettings = false
    @Environment(ReplayConsent.self) private var consent

    var body: some View {
        NavigationStack(path: $path) {
            CampaignListView()
                .sentryTrace("Campaign List")
                .navigationDestination(for: Route.self) { route in
                    // Instrument every screen once, at the navigation layer, instead
                    // of adding .sentryTrace to each view by hand.
                    route.view.sentryTrace(route.screenName)
                }
                .toolbar {
                    Button("Settings", systemImage: "gearshape") { showSettings = true }
                }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: .constant(consent.choice == .unknown)) {
            ConsentPrompt().interactiveDismissDisabled()
        }
    }
}

/// First-launch consent prompt for Session Replay only.
struct ConsentPrompt: View {
    @Environment(ReplayConsent.self) private var consent

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "record.circle").font(.largeTitle)
            Text("Help us improve the app").font(.title2.bold())
            Text("Allow anonymous screen recording so engineers can see what went wrong when the app fails. Text, images and inputs are masked.")
                .multilineTextAlignment(.center)
            Button("Allow recording") { consent.grant() }.buttonStyle(.borderedProminent)
            Button("Not now") { consent.deny() }
        }
        .padding(24)
        .sentryReplayUnmask()
        .presentationDetents([.medium])
    }
}
