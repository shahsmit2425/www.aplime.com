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
    var body: some View {
        Section("Manage project") {
            if let actions = latest.allowedActions {
                if actions.contains("update_details") {
                    NavigationLink("Edit details", destination: EditNativeProject(project: latest))
                    NavigationLink("Manage project photos", destination: NativeProjectPhotos(project: latest))
                }
                if actions.contains("quote") { NavigationLink("Send or revise estimate", destination: NativeQuoteEditor(project: latest)) }
                ForEach(actions.filter { labels[$0] != nil && ($0 != "withdraw_quote" || (session.workspace?.quotes ?? []).contains { $0.projectId == project.id && $0.proId == session.workspace?.user.id && $0.status == "pending" }) }, id: \.self) { key in
                    Button(labels[key] ?? key) { action = key }
                }
            } else {
                Text("Refresh to load project actions.").foregroundStyle(.secondary)
                Button("Refresh") { Task { await session.refresh() } }
            }
        }.sheet(isPresented: Binding(get: { action != nil }, set: { if !$0 { action = nil; reason = "" } })) {
            NavigationStack {
                AplimeForm {
                    Text(latest.title).font(.headline)
                    if let action, reasons.contains(action) { TextField("Reason", text: $reason, axis: .vertical).lineLimit(3...8) }
                    if action == "respond_cancellation" || action == "respond_appointment" {
                        if let reason = latest.cancellationReason, action == "respond_cancellation" { Text(reason) }
                        if let value = latest.proposedAt, action == "respond_appointment" { Text(nativeDate(value)) }
                        Toggle("Accept request", isOn: $accept)
                    }
                    if action == "reschedule" { DatePicker("Proposed appointment", selection: $date, in: Date()...) }
                    Text("The other participant will be notified. Requests requiring their agreement remain pending until they respond.").font(.footnote).foregroundStyle(.secondary)
                    Button("Confirm") { Task { await session.perform {
                        guard let action, let version = latest.version else { return }
                        var body: [String: Any] = ["type": action, "expectedVersion": version]
                        if reasons.contains(action) { body["reason"] = reason }
                        if action == "respond_cancellation" { body["requestId"] = latest.cancellationRequestId; body["accept"] = accept }
                        if action == "respond_appointment" { body["proposedAt"] = latest.proposedAt; body["accept"] = accept }
                        if action == "reschedule" { body["scheduledAt"] = ISO8601DateFormatter().string(from: date) }
                        let _: EmptyResponse = try await session.api.request("projects/\(project.id)/actions", method: "POST", body: body)
                        self.action = nil; reason = ""; await session.refresh()
                        if action == "delete" { dismiss() }
                    } } }.disabled(session.busy || latest.version == nil || (reasons.contains(action ?? "") && reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) || reason.count > 1000)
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
            TextField("Project title", text: $title)
            TextField("Project details", text: $description, axis: .vertical).lineLimit(5...12)
            Picker("Timing", selection: $urgency) {
                Text("Urgent").tag("urgent"); Text("This week").tag("this_week")
                Text("This month").tag("this_month"); Text("Flexible").tag("flexible")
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
                TextField("Unit / apartment", text: $unit)
            }
            Section("Budget (optional)") {
                TextField("Minimum ($)", text: $minBudget).keyboardType(.decimalPad)
                TextField("Maximum ($)", text: $maxBudget).keyboardType(.decimalPad)
            }
            if let contact {
                Section("Project contact") {
                    Text(contact.phone)
                    Toggle("Share my number with matching professionals", isOn: $sharePhone)
                    Text("When disabled, professionals can contact you through Aplime messages.").font(.footnote)
                    Button("Save contact preference") { Task { await session.perform {
                        let saved: NativeProjectContact = try await session.api.request("projects/\(project.id)/contact", method: "PATCH", body: ["sharePhone": sharePhone])
                        self.contact = saved
                        session.notice = "Contact sharing preference saved."
                    } } }.disabled(session.busy)
                }
            }
            if let contactError { Text(contactError).foregroundStyle(.red); Button("Retry loading details") { Task { await loadForm() } } }
            Button("Save changes") { Task { await session.perform {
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
            } } }.disabled(session.busy || forms.isEmpty || placeID.isEmpty || (!minBudget.isEmpty && cents(minBudget) == nil) || (!maxBudget.isEmpty && cents(maxBudget) == nil) || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || title.count > 120 || description.count > 4000)
        }.navigationTitle("Edit details").toolbar { Button("Cancel") { dismiss() } }
            .nativeErrors()
            .task {
                guard !initialized else { return }; initialized = true
                title = project.title; description = project.description; urgency = project.urgency
                category = project.category; answers = project.intake ?? [:]; property = project.propertyType
                placeID = project.placeId ?? ""; address = project.address ?? ""; unit = project.addressUnit ?? ""
                minBudget = project.budgetMin.map { String(Double($0) / 100) } ?? ""
                maxBudget = project.budgetMax.map { String(Double($0) / 100) } ?? ""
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
    var body: some View {
        Section("Estimates") {
            let estimates = (session.workspace?.quotes ?? []).filter { $0.projectId == project.id }
            ForEach(estimates) { estimate in
                VStack(alignment: .leading, spacing: 10) {
                    Text(session.workspace?.profiles?.first(where: { $0.id == estimate.proId })?.business ?? "Professional").font(.headline)
                    if let amount = estimate.amount { Text((Double(amount) / 100).formatted(.currency(code: "USD"))).font(.title3.bold()) }
                    else { Text("Price pending assessment").font(.headline) }
                    Text(estimate.status.capitalized).font(.caption).foregroundStyle(.blue)
                    if estimate.assessmentRequired != true {
                        if let labor = estimate.laborAmount { LabeledContent("Labor", value: (Double(labor) / 100).formatted(.currency(code: "USD"))) }
                        if let materials = estimate.materialsAmount { LabeledContent("Materials", value: (Double(materials) / 100).formatted(.currency(code: "USD"))) }
                        if let days = estimate.estimatedDays { Text("Estimated completion: \(days) days") }
                        if let expiry = estimate.expiresAt { Text("Valid until " + nativeDate(expiry)).font(.footnote) }
                    }
                    Text("Revision \(estimate.revision)").font(.caption).foregroundStyle(.secondary)
                    Text(estimate.description)
                    if !estimate.timeline.isEmpty { Text(estimate.timeline).foregroundStyle(.secondary) }
                    if !estimate.exclusions.isEmpty { Text("Exclusions: " + estimate.exclusions).font(.footnote) }
                    if session.workspace?.user.id == project.customerId && ["requested", "quoted"].contains(project.status) && estimate.status == "pending" {
                        HStack {
                            if estimate.amount != nil { Button("Accept estimate") { accept = true; selected = estimate }.buttonStyle(.borderedProminent) }
                            Button("Decline", role: .destructive) { accept = false; selected = estimate }.buttonStyle(.bordered)
                        }.disabled(session.busy)
                    }
                }.padding(.vertical, 8)
            }
            if estimates.isEmpty { Text("No estimates yet. Responses will appear here.").foregroundStyle(.secondary) }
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
