import SwiftUI

struct ProjectManagement: View {
    @EnvironmentObject private var session: SessionStore
    @Environment(\.dismiss) private var dismiss
    let project: Project
    @State private var action: String?
    @State private var reason = ""
    @State private var accept = true
    @State private var date = Date().addingTimeInterval(86400)
    private var latest: Project { (session.workspace?.projects ?? []).first { $0.id == project.id } ?? (session.workspace?.leads ?? []).first { $0.id == project.id } ?? project }
    private let labels = ["accept_award": "Confirm project", "decline_award": "Decline project", "withdraw_award": "Withdraw selection", "open_request": "Open to other professionals", "withdraw_quote": "Withdraw estimate", "start": "Start work", "complete": "Request completion", "confirm_completion": "Confirm completion", "reject_completion": "Reject completion", "pause": "Pause project", "resume": "Resume project", "archive": "Archive project", "restore": "Restore project", "delete": "Remove project", "respond_cancellation": "Respond to cancellation", "withdraw_cancellation": "Withdraw cancellation", "respond_appointment": "Respond to appointment", "cancel": "Cancel project", "reschedule": "Propose appointment", "dispute": "Report a dispute"]
    private let reasons = ["decline_award", "withdraw_quote", "reject_completion", "pause", "delete", "cancel", "dispute"]
    private let icons = ["accept_award": "checkmark.circle", "decline_award": "xmark.circle", "withdraw_award": "arrow.uturn.backward", "open_request": "person.3", "withdraw_quote": "arrow.uturn.backward", "start": "play.circle", "complete": "checkmark.seal", "confirm_completion": "checkmark.seal", "reject_completion": "xmark.seal", "pause": "pause.circle", "resume": "play.circle", "archive": "archivebox", "restore": "arrow.uturn.backward", "delete": "trash", "respond_cancellation": "arrowshape.turn.up.left", "withdraw_cancellation": "arrow.uturn.backward", "respond_appointment": "calendar.badge.clock", "cancel": "xmark.circle", "reschedule": "calendar.badge.plus", "dispute": "exclamationmark.triangle"]
    private let destructive = ["decline_award", "reject_completion", "delete", "cancel", "dispute"]
    private var canEdit: Bool { latest.allowedActions?.contains("update_details") == true }
    private var visibleActions: [String] {
        (latest.allowedActions ?? []).filter { labels[$0] != nil && ($0 != "withdraw_quote" || (session.workspace?.quotes ?? []).contains { $0.projectId == project.id && $0.proId == session.workspace?.user.id && $0.status == "pending" }) }
    }
    var body: some View {
        // Sending an estimate is offered by the project screen, so this group can be empty.
        if latest.allowedActions == nil || canEdit || !visibleActions.isEmpty {
            section
        }
    }
    private var section: some View {
        Section("Manage project") {
            if latest.allowedActions != nil {
                if canEdit {
                    NavigationLink { EditNativeProject(project: latest) } label: { NativeRowLabel("Edit details", icon: "pencil") }
                    NavigationLink { NativeProjectPhotos(project: latest) } label: { NativeRowLabel("Manage project photos", icon: "photo.on.rectangle") }
                }
                ForEach(visibleActions, id: \.self) { key in
                    Button { action = key } label: { NativeRowLabel(labels[key] ?? key, icon: icons[key] ?? "circle", tone: destructive.contains(key) ? NativePalette.danger : NativePalette.blue, action: true) }
                }
            } else {
                Text("Refresh to load project actions.").foregroundStyle(.secondary)
                Button { Task { await session.refresh() } } label: { NativeRowLabel("Refresh", icon: "arrow.clockwise", action: true) }
            }
        }.sheet(isPresented: Binding(get: { action != nil }, set: { if !$0 { action = nil; reason = "" } })) {
            NavigationStack {
                AplimeForm {
                    Section {
                        Text(latest.title).font(.headline).foregroundStyle(NativePalette.ink)
                        if let action, reasons.contains(action) { NativeInput("Reason", text: $reason, lines: 3...8) }
                        if action == "respond_cancellation" || action == "respond_appointment" {
                            if let reason = latest.cancellationReason, action == "respond_cancellation" { Text(reason) }
                            if let value = latest.proposedAt, action == "respond_appointment" { Text(nativeDate(value)) }
                            Toggle("Accept request", isOn: $accept)
                        }
                        if action == "reschedule" { DatePicker("Proposed appointment", selection: $date, in: Date()...) }
                    } footer: { Text("The other participant will be notified. Requests requiring their agreement remain pending until they respond.") }
                    Section { Button("Confirm") { Task { await session.perform {
                        guard let action, let version = latest.version else { return }
                        var body: [String: Any] = ["type": action, "expectedVersion": version]
                        if reasons.contains(action) { body["reason"] = reason }
                        if action == "respond_cancellation" { body["requestId"] = latest.cancellationRequestId; body["accept"] = accept }
                        if action == "respond_appointment" { body["proposedAt"] = latest.proposedAt; body["accept"] = accept }
                        if action == "reschedule" { body["scheduledAt"] = ISO8601DateFormatter().string(from: date) }
                        let _: EmptyResponse = try await session.api.request("projects/\(project.id)/actions", method: "POST", body: body)
                        self.action = nil; reason = ""; await session.refresh()
                        if action == "delete" { dismiss() }
                    } } }.disabled(session.busy || latest.version == nil || (reasons.contains(action ?? "") && reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) || reason.count > 1000).nativePrimaryAction() }
                }.navigationTitle(labels[action ?? ""] ?? "Manage project")
                    .toolbar { Button("Close") { action = nil; reason = "" } }
            }.environmentObject(session).nativeErrors()
        }
    }
}

struct EditNativeProject: View {
    @EnvironmentObject private var session: SessionStore
    @Environment(\.dismiss) private var dismiss
    let project: Project
    @State private var title = ""
    @State private var description = ""
    @State private var urgency = "flexible"
    @State private var contact: NativeProjectContact?
    @State private var sharePhone = false
    @State private var contactError: String?
    @State private var forms: [ServiceForm] = []
    @State private var category = ""
    @State private var answers: [String: String] = [:]
    @State private var property = "home"
    @State private var placeID = ""
    @State private var address = ""
    @State private var unit = ""
    @State private var minBudget = ""
    @State private var maxBudget = ""
    @State private var initialized = false
    var body: some View {
        AplimeForm {
            Section("Project") {
                NativeInput("Project title", text: $title)
                NativeInput("Project details", text: $description, lines: 5...12)
                NativeChipPicker(label: "Timing", selection: $urgency, options: [
                    NativeOption(value: "urgent", title: "Urgent"), NativeOption(value: "this_week", title: "This week"),
                    NativeOption(value: "this_month", title: "This month"), NativeOption(value: "flexible", title: "Flexible"),
                ])
            }
            Section("Service and property") {
                Picker("Service", selection: Binding(get: { category }, set: { category = $0; answers = [:] })) { ForEach(forms) { Text($0.category).tag($0.category) } }
                Picker("Property", selection: $property) { ForEach(["home", "apartment", "condo", "commercial", "other"], id: \.self) { Text($0.capitalized).tag($0) } }
                ForEach(forms.first(where: { $0.category == category })?.questions ?? []) { question in
                    NativeQuestion(question: question, value: Binding(get: { answers[question.id] ?? "" }, set: { answers[question.id] = $0 }))
                }
            }
            Section("Address") {
                NativeAddressPicker(placeID: $placeID, selectedAddress: $address)
                NativeInput("Unit / apartment", text: $unit)
            }
            Section("Budget (optional)") {
                HStack(alignment: .top, spacing: 16) {
                    NativeInput("Minimum ($)", text: $minBudget, prompt: "0").keyboardType(.decimalPad)
                    Divider()
                    NativeInput("Maximum ($)", text: $maxBudget, prompt: "0").keyboardType(.decimalPad)
                }
            }
            if let contact {
                Section {
                    NativeDetail("Phone number", value: contact.phone)
                    Toggle("Share my number with matching professionals", isOn: $sharePhone)
                    Button { Task { await session.perform {
                        let saved: NativeProjectContact = try await session.api.request("projects/\(project.id)/contact", method: "PATCH", body: ["sharePhone": sharePhone])
                        self.contact = saved
                        session.notice = "Contact sharing preference saved."
                    } } } label: { NativeRowLabel("Save contact preference", icon: "checkmark.circle", action: true) }.disabled(session.busy)
                } header: { Text("Project contact") } footer: { Text("When disabled, professionals can contact you through Aplime messages.") }
            }
            if let contactError {
                Section {
                    Label(contactError, systemImage: "exclamationmark.triangle.fill").foregroundStyle(NativePalette.danger)
                    Button { Task { await loadForm() } } label: { NativeRowLabel("Retry loading details", icon: "arrow.clockwise", action: true) }
                }
            }
            Section { Button("Save changes") { Task { await session.perform {
                guard let version = project.version else { throw APIError(status: 0, message: "Refresh this project before editing.") }
                let _: EmptyResponse = try await session.api.request("projects/\(project.id)/actions", method: "POST", body: [
                    "type": "update_details", "expectedVersion": version, "title": title,
                    "description": description, "urgency": urgency,
                    "budgetMin": cents(minBudget).map { $0 as Any } ?? NSNull(),
                    "budgetMax": cents(maxBudget).map { $0 as Any } ?? NSNull(),
                    "category": category, "intake": answers.filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty },
                    "propertyType": property, "placeId": placeID, "addressUnit": unit,
                ])
                await session.refresh(); dismiss()
            } } }.disabled(session.busy || forms.isEmpty || placeID.isEmpty || (!minBudget.isEmpty && cents(minBudget) == nil) || (!maxBudget.isEmpty && cents(maxBudget) == nil) || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || title.count > 120 || description.count > 4000).nativePrimaryAction() }
        }.navigationTitle("Edit details").toolbar { Button("Cancel") { dismiss() } }
            .nativeErrors()
            .task {
                guard !initialized else { return }; initialized = true
                title = project.title; description = project.description; urgency = project.urgency
                category = project.category; answers = project.intake ?? [:]; property = project.propertyType
                placeID = project.placeId ?? ""; address = project.address ?? ""; unit = project.addressUnit ?? ""
                minBudget = project.budgetMin.map(nativeAmountText) ?? ""
                maxBudget = project.budgetMax.map(nativeAmountText) ?? ""
                await loadForm()
            }
    }
    private func loadForm() async {
        do {
            forms = try await session.api.request("project-form")
            contact = try await session.api.request("projects/\(project.id)/contact")
            sharePhone = contact?.consentAt != nil; contactError = nil
        } catch { contactError = "Details could not load: " + error.localizedDescription }
    }
}

struct NativeProjectContact: Decodable { let phone: String; let consentAt: String? }

struct NativeEstimates: View {
    @EnvironmentObject private var session: SessionStore
    let project: Project
    @State private var selected: Estimate?
    @State private var accept = true
    private var customer: Bool { session.workspace?.user.id == project.customerId }
    private func line(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value).foregroundStyle(NativePalette.ink).monospacedDigit().multilineTextAlignment(.trailing)
        }.font(.subheadline)
    }
    private func block(_ label: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Text(text).font(.subheadline).foregroundStyle(NativePalette.ink).fixedSize(horizontal: false, vertical: true)
        }
    }
    var body: some View {
        Section("Estimates") {
            let estimates = (session.workspace?.quotes ?? []).filter { $0.projectId == project.id }
            ForEach(estimates) { estimate in
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.workspace?.profiles?.first(where: { $0.id == estimate.proId })?.business ?? "Professional").font(.headline).foregroundStyle(NativePalette.ink)
                            Text("Revision \(estimate.revision)").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        NativeBadge(title: estimate.status.capitalized, status: estimate.status)
                    }
                    if let amount = estimate.amount { Text(nativeMoney(amount)).font(.largeTitle.weight(.bold)).monospacedDigit().foregroundStyle(NativePalette.ink) }
                    else { NativeNote(text: "Price pending assessment", icon: "hourglass", tone: NativePalette.warning) }
                    if estimate.assessmentRequired != true && (estimate.laborAmount != nil || estimate.materialsAmount != nil || estimate.estimatedDays != nil || estimate.expiresAt != nil) {
                        VStack(spacing: 6) {
                            if let labor = estimate.laborAmount { line("Labor", nativeMoney(labor)) }
                            if let materials = estimate.materialsAmount { line("Materials", nativeMoney(materials)) }
                            if let days = estimate.estimatedDays { line("Estimated completion", days == 1 ? "1 day" : "\(days) days") }
                            if let expiry = estimate.expiresAt { line("Valid until", nativeDate(expiry)) }
                        }
                    }
                    if !estimate.description.isEmpty { block("Work included", estimate.description) }
                    if !estimate.timeline.isEmpty { block("Timeline", estimate.timeline) }
                    if !estimate.exclusions.isEmpty { block("Exclusions", estimate.exclusions) }
                    if customer && ["requested", "quoted"].contains(project.status) && estimate.status == "pending" {
                        HStack(spacing: 10) {
                            if estimate.amount != nil { Button { accept = true; selected = estimate } label: { Text("Accept estimate").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent) }
                            Button(role: .destructive) { accept = false; selected = estimate } label: { Text("Decline").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
                        }.buttonBorderShape(.capsule).controlSize(.large).disabled(session.busy)
                    }
                }.padding(.vertical, 8)
            }
            if estimates.isEmpty {
                Text(customer ? "No estimates yet. Responses from professionals appear here." : "No estimate has been sent for this project yet.").foregroundStyle(.secondary)
            }
        }.confirmationDialog(accept ? "Accept this estimate?" : "Decline this estimate?", isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } }), titleVisibility: .visible) {
            Button("Confirm", role: accept ? nil : .destructive) {
                guard let estimate = selected else { return }
                Task { await session.perform {
                    guard let current = session.workspace?.projects.first(where: { $0.id == project.id }), let version = current.version else { return }
                    var body: [String: Any] = ["type": accept ? "accept" : "decline", "expectedVersion": version, "quoteId": estimate.id]
                    if accept { body["revision"] = estimate.revision }
                    let _: EmptyResponse = try await session.api.request("projects/\(project.id)/actions", method: "POST", body: body)
                    selected = nil; await session.refresh()
                } }
            }
        }
    }
}
