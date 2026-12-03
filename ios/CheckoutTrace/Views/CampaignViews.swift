import SentrySwift
import SwiftUI

struct CampaignListView: View {
    @State private var campaigns: [CheckoutAPI.CampaignsQuery.Data.Campaign] = []
    @State private var error: String?

    var body: some View {
        List {
            if let error { Text(error).foregroundStyle(.red) }
            ForEach(campaigns, id: \.id) { c in
                NavigationLink(value: Route.campaign(id: c.id)) {
                    CampaignRow(title: c.title, goal: c.goal, raised: c.raised)
                }
            }
            Section("Failure scenarios") {
                NavigationLink("Open a campaign that doesn't exist", value: Route.campaign(id: "999"))
            }
        }
        .navigationTitle("Campaigns")
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        do {
            let response = try await Network.shared.apollo.fetch(
                query: CheckoutAPI.CampaignsQuery(), cachePolicy: .networkOnly)
            campaigns = response.data?.campaigns ?? []
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct CampaignRow: View {
    let title: String
    let goal: Int
    let raised: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            ProgressView(value: Double(raised), total: Double(goal)).tint(.green)
            Text("$\(raised) raised of $\(goal)").font(.caption).foregroundStyle(.secondary)
        }
        // Public campaign data, fine to show in replays.
        .sentryReplayUnmask()
    }
}

struct CampaignDetailView: View {
    let campaignId: String
    @State private var campaign: CheckoutAPI.CampaignQuery.Data.Campaign?
    @State private var error: String?

    var body: some View {
        List {
            if let campaign {
                CampaignRow(title: campaign.title, goal: campaign.goal, raised: campaign.raised)
                Section("Donate") {
                    NavigationLink("Donate with web checkout", value: Route.webCheckout(campaignId: campaignId))
                    NavigationLink("Donate natively", value: Route.nativePayment(campaignId: campaignId))
                }
            } else if let error {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
            } else {
                ProgressView()
            }
        }
        .navigationTitle("Campaign")
        .task {
            do {
                let response = try await Network.shared.apollo.fetch(
                    query: CheckoutAPI.CampaignQuery(id: campaignId), cachePolicy: .networkOnly)
                // HTTP 200 + errors: the interceptor already reported it to Sentry.
                if let gqlError = response.errors?.first {
                    error = gqlError.message ?? "Could not load campaign"
                } else {
                    campaign = response.data?.campaign
                }
            } catch {
                self.error = error.localizedDescription
            }
            SentrySDK.reportFullyDisplayed()
        }
    }
}
