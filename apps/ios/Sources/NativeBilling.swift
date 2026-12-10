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
    private func price(_ plan: Plan) -> String {
        plan.months == 1 ? nativeMoney(plan.amount) + " per month" : nativeMoney(plan.amount) + " every \(plan.months) months"
    }
    private func perMonth(_ plan: Plan) -> String? {
        guard plan.months > 1 else { return nil }
        return (plan.amount % plan.months == 0 ? "" : "≈ ") + nativeMoney(plan.amount / plan.months) + "/mo"
    }
    private func planRow(_ plan: Plan, _ billing: Billing) -> some View {
        let current = billing.currentPlan?.id == plan.id
        return HStack(spacing: 12) {
            Image(systemName: current ? "checkmark.circle.fill" : "circle").font(.title3)
                .foregroundStyle(current ? NativePalette.blue : Color.secondary.opacity(0.6)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(plan.label).font(.headline).foregroundStyle(NativePalette.ink)
                    if current { NativeBadge(title: "Current", status: "active") }
                    else if billing.pendingChange?.plan.id == plan.id { NativeBadge(title: "Scheduled", status: "pending") }
                }
                Text(price(plan)).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if let monthly = perMonth(plan) { Text(monthly).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(NativePalette.ink) }
        }.padding(.vertical, 4).contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
    var body: some View {
        AplimeList {
            if let billing {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Aplime membership").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                            Spacer(minLength: 8)
                            NativeBadge(title: billing.status == "none" ? "Not enrolled" : billing.status.replacingOccurrences(of: "_", with: " ").capitalized, status: billing.status)
                        }
                        Text(billing.currentPlan?.label ?? "Membership").font(.title.weight(.bold)).foregroundStyle(NativePalette.ink)
                        if let plan = billing.currentPlan { Text(price(plan)).font(.headline).foregroundStyle(NativePalette.ink) }
                        if let end = billing.periodEnd {
                            Label((billing.cancelAtPeriodEnd ? "Ends " : "Renews ") + nativeDate(end), systemImage: "calendar").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical, 6)
                    if let problem = billing.pricingProblem { NativeNote(text: problem, icon: "exclamationmark.triangle.fill", tone: NativePalette.warning) }
                    if let change = billing.pendingChange {
                        NativeNote(text: "Changes to \(change.plan.label) on \(nativeDate(change.effectiveAt)).", icon: "arrow.triangle.2.circlepath", tone: NativePalette.warning)
                        Button { Task { await session.perform {
                            let _: EmptyResponse = try await session.api.request("subscription/change/cancel", method: "POST", body: [:]); await load()
                        } } } label: { NativeRowLabel("Keep current billing period", icon: "arrow.uturn.backward", action: true) }.disabled(session.busy)
                    }
                    if billing.canManage {
                        Button { Task { await session.perform {
                            let result: FileResponse = try await session.api.request("subscription/portal", method: "POST", body: [:])
                            try openStripe(result.url, open: openURL)
                        } } } label: { NativeRowLabel("Manage payment or cancel", icon: "creditcard", detail: "Opens Stripe's secure billing page.", action: true) }.disabled(session.busy)
                    }
                }
                if billing.canStartCheckout || billing.canChange {
                    Section(billing.canStartCheckout ? "Choose membership billing" : "Change billing period") {
                        ForEach(billing.plans) { plan in
                            if billing.currentPlan?.id == plan.id { planRow(plan, billing) }
                            else { Button { selected = plan } label: { planRow(plan, billing) }.buttonStyle(.plain).disabled(session.busy) }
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
