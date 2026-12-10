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
            Section { NativeHero(title: "Your membership", subtitle: "Review your plan, billing dates, and subscription options.") }
            if let billing {
                Section("Membership") {
                    HStack {
                        Text("Status").foregroundStyle(NativePalette.ink)
                        Spacer(minLength: 8)
                        NativeBadge(title: billing.status.replacingOccurrences(of: "_", with: " ").capitalized, status: billing.status)
                    }
                    if let plan = billing.currentPlan { LabeledContent("Billing period", value: plan.label) }
                    if let end = billing.periodEnd { LabeledContent(billing.cancelAtPeriodEnd ? "Ends" : "Renews", value: nativeDate(end)) }
                    if let problem = billing.pricingProblem { Label(problem, systemImage: "exclamationmark.triangle.fill").font(.subheadline).foregroundStyle(NativePalette.warning) }
                    if let change = billing.pendingChange {
                        Text("Changes to \(change.plan.label) on \(nativeDate(change.effectiveAt)).").font(.subheadline)
                        Button { Task { await session.perform {
                            let _: EmptyResponse = try await session.api.request("subscription/change/cancel", method: "POST", body: [:]); await load()
                        } } } label: { NativeRowLabel("Keep current billing period", icon: "arrow.uturn.backward", action: true) }.disabled(session.busy)
                    }
                    if billing.canManage {
                        Button { Task { await session.perform {
                            let result: FileResponse = try await session.api.request("subscription/portal", method: "POST", body: [:])
                            try openStripe(result.url, open: openURL)
                        } } } label: { NativeRowLabel("Manage payment method or cancellation", icon: "creditcard", action: true) }.disabled(session.busy)
                    }
                }
                if billing.canStartCheckout || billing.canChange {
                    Section(billing.canStartCheckout ? "Choose membership billing" : "Change billing period") {
                        ForEach(billing.plans) { plan in
                            Button { selected = plan } label: {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(plan.label).font(.headline).foregroundStyle(NativePalette.ink)
                                        Text((Double(plan.amount) / 100).formatted(.currency(code: "USD")) + " every \(plan.months) month(s)").font(.subheadline).foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 8)
                                    if billing.currentPlan?.id == plan.id { NativeBadge(title: "Current", status: "active") }
                                    else { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary) }
                                }.padding(.vertical, 2).contentShape(Rectangle())
                            }.buttonStyle(.plain).disabled(session.busy || billing.currentPlan?.id == plan.id)
                        }
                    }
                } else if !billing.canManage {
                    Section {
                        NavigationLink { NativeBusinessView() } label: { NativeRowLabel("Business setup", icon: "building.2") }
                    } footer: { Text("Complete your business profile and identity verification to enroll.") }
                }
                Section {
                    Text("Payment details are handled securely by Stripe. Billing changes take effect according to the confirmation shown here; membership access updates after payment confirmation.")
                        .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 20).nativeBareRow()
                }
            }
            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(NativePalette.danger)
                Button { Task { await load() } } label: { NativeRowLabel("Try again", icon: "arrow.clockwise", action: true) }
            }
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
