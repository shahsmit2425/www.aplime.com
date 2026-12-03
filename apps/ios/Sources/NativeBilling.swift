import SwiftUI

struct NativeSubscriptionView: View {
    struct Plan: Decodable, Identifiable { let id: String; let label: String; let amount: Int; let months: Int }
    struct Billing: Decodable {
        struct Change: Decodable { let plan: Plan; let effectiveAt: String }
        let status: String; let cancelAtPeriodEnd: Bool; let canManage: Bool; let periodEnd: String?
        let canEnroll: Bool; let canChange: Bool; let plans: [Plan]; let currentPlan: Plan?
        let pendingChange: Change?; let pricingProblem: String?
        var canStartCheckout: Bool { canEnroll && ["none", "canceled", "incomplete_expired"].contains(status) }
    }
    @EnvironmentObject private var session: SessionStore
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var billing: Billing?
    @State private var error: String?
    @State private var selected: Plan?
    var body: some View {
        AplimeList {
            Section { NativeHero(title: "Your membership", subtitle: "Review your plan, billing dates, and subscription options.", icon: "creditcard.fill") }
            if let billing {
                Section("Membership") {
                    LabeledContent("Status", value: billing.status.capitalized)
                    if let plan = billing.currentPlan { LabeledContent("Billing period", value: plan.label) }
                    if let end = billing.periodEnd { LabeledContent(billing.cancelAtPeriodEnd ? "Ends" : "Renews", value: nativeDate(end)) }
                    if let problem = billing.pricingProblem { Text(problem) }
                    if let change = billing.pendingChange {
                        Text("Changes to \(change.plan.label) on \(nativeDate(change.effectiveAt)).")
                        Button("Keep current billing period") { Task { await session.perform {
                            let _: EmptyResponse = try await session.api.request("subscription/change/cancel", method: "POST", body: [:]); await load()
                        } } }.disabled(session.busy)
                    }
                    if billing.canManage {
                        Button("Manage payment method or cancellation") { Task { await session.perform {
                            let result: FileResponse = try await session.api.request("subscription/portal", method: "POST", body: [:])
                            try openStripe(result.url, open: openURL)
                        } } }.disabled(session.busy)
                    }
                }
                if billing.canStartCheckout || billing.canChange {
                    Section(billing.canStartCheckout ? "Choose membership billing" : "Change billing period") {
                        ForEach(billing.plans) { plan in
                            Button { selected = plan } label: {
                                VStack(alignment: .leading) { Text(plan.label).font(.headline); Text((Double(plan.amount) / 100).formatted(.currency(code: "USD")) + " every \(plan.months) month(s)") }
                            }.disabled(session.busy || billing.currentPlan?.id == plan.id)
                        }
                    }
                } else if !billing.canManage {
                    Text("Complete your business profile and identity verification to enroll.")
                    NavigationLink("Business setup", destination: NativeBusinessView())
                }
                Text("Payment details are handled securely by Stripe. Billing changes take effect according to the confirmation shown here; membership access updates after payment confirmation.").font(.footnote).foregroundStyle(.secondary)
            }
            if let error { Text(error).foregroundStyle(.red); Button("Try again") { Task { await load() } } }
            if billing == nil && error == nil { ProgressView("Loading membership…") }
        }.navigationTitle("Subscription").nativeErrors().task { await load() }.refreshable { await load() }
            .onChange(of: scenePhase) { _, value in if value == .active { Task { await load(); await session.refresh() } } }
            .confirmationDialog(billing?.canStartCheckout == true ? "Continue to secure checkout?" : "Change billing at the end of the current period?", isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } }), titleVisibility: .visible) {
                Button("Confirm") { guard let plan = selected else { return }; Task { await session.perform {
                    if billing?.canStartCheckout == true {
                        let result: FileResponse = try await session.api.request("subscription/checkout", method: "POST", body: ["plan": plan.id]); try openStripe(result.url, open: openURL)
                    } else {
                        let _: EmptyResponse = try await session.api.request("subscription/change", method: "POST", body: ["plan": plan.id])
                    }
                    selected = nil; await load()
                } } }
            }
    }
    private func load() async {
        do { billing = try await session.api.request("subscription"); error = nil }
        catch { self.error = error.localizedDescription }
    }
}
