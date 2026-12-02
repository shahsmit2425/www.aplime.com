import SwiftUI

struct ProjectManagement: View {
    @EnvironmentObject private var session: SessionStore
    let project: Project
    @State private var edit = false
    @State private var action: String?
    @State private var reason = ""
    private var latest: Project { session.workspace?.projects.first(where: { $0.id == project.id }) ?? project }
    var body: some View {
        Section("Manage project") {
            if latest.customerId == session.workspace?.user.id && ["requested", "quoted"].contains(latest.status) {
                Button("Edit details", systemImage: "pencil") { edit = true }
                Button("Pause project", systemImage: "pause.circle") { action = "pause" }
                Button("Cancel project", systemImage: "xmark.circle", role: .destructive) { action = "cancel" }
            }
            if latest.customerId == session.workspace?.user.id && latest.status == "paused" {
                Button("Resume project", systemImage: "play.circle") { action = "resume" }
            }
        }
        .sheet(isPresented: $edit) { NavigationStack { EditNativeProject(project: latest) }.environmentObject(session) }
        .sheet(isPresented: Binding(get: { action != nil }, set: { if !$0 { action = nil; reason = "" } })) {
            NavigationStack {
                Form {
                    if action != "resume" { TextField("Reason", text: $reason, axis: .vertical).lineLimit(3...6) }
                    Button("Confirm") { Task { await session.perform {
                        guard let action, let version = latest.version else { return }
                        var body: [String: Any] = ["type": action, "expectedVersion": version]
                        if action != "resume" { body["reason"] = reason }
                        let _: EmptyResponse = try await session.api.request("projects/\(project.id)/actions", method: "POST", body: body)
                        self.action = nil; reason = ""; await session.refresh()
                    } } }.disabled(session.busy || latest.version == nil || (action != "resume" && reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) || reason.count > 1000)
                }.navigationTitle((action ?? "Manage").capitalized + " project")
                    .toolbar { Button("Close") { action = nil; reason = "" } }
            }.environmentObject(session)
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
    var body: some View {
        Form {
            TextField("Project title", text: $title)
            TextField("Project details", text: $description, axis: .vertical).lineLimit(5...12)
            Picker("Timing", selection: $urgency) {
                Text("Urgent").tag("urgent"); Text("This week").tag("this_week")
                Text("This month").tag("this_month"); Text("Flexible").tag("flexible")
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
            if let contactError { Text(contactError).foregroundStyle(.red) }
            Button("Save changes") { Task { await session.perform {
                guard let version = project.version else { throw APIError(status: 0, message: "Refresh this project before editing.") }
                let _: EmptyResponse = try await session.api.request("projects/\(project.id)/actions", method: "POST", body: [
                    "type": "update_details", "expectedVersion": version, "title": title,
                    "description": description, "urgency": urgency,
                    "budgetMin": project.budgetMin.map { $0 as Any } ?? NSNull(),
                    "budgetMax": project.budgetMax.map { $0 as Any } ?? NSNull(),
                ])
                await session.refresh(); dismiss()
            } } }.disabled(session.busy || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || title.count > 120 || description.count > 4000)
        }.navigationTitle("Edit details").toolbar { Button("Cancel") { dismiss() } }
            .onAppear { title = project.title; description = project.description; urgency = project.urgency }
            .task {
                do {
                    contact = try await session.api.request("projects/\(project.id)/contact")
                    sharePhone = contact?.consentAt != nil
                } catch { contactError = "Contact settings could not load: " + error.localizedDescription }
            }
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
