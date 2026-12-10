import SwiftUI

struct NativeProjectOverview: View {
    struct Activity: Decodable, Identifiable { let id: String; let summary: String; let reason: String?; let actor_name: String; let created_at: String }
    @EnvironmentObject private var session: SessionStore
    let project: Project
    @State private var activity: [Activity] = []
    @State private var forms: [ServiceForm] = []
    @State private var error: String?
    var body: some View {
        AplimeList {
            Section("Project details") {
                VStack(alignment: .leading, spacing: 8) {
                    NativeBadge(title: project.statusLabel, status: project.status)
                    Text(project.title).font(.title3.weight(.bold)).foregroundStyle(NativePalette.ink).fixedSize(horizontal: false, vertical: true)
                    Text(project.description).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }.padding(.vertical, 4)
                LabeledContent("Service", value: project.category)
                LabeledContent("Property", value: project.propertyType.capitalized)
                LabeledContent("ZIP", value: project.zip)
                if let address = project.address { NativeDetail("Address", value: address + " " + (project.addressUnit ?? "")) }
                LabeledContent("Timing", value: project.urgency.replacingOccurrences(of: "_", with: " ").capitalized)
                if let scheduled = project.scheduledAt { LabeledContent("Appointment", value: nativeDate(scheduled)) }
                if let amount = project.budgetMin { LabeledContent("Budget from", value: (Double(amount) / 100).formatted(.currency(code: "USD"))) }
                if let amount = project.budgetMax { LabeledContent("Budget up to", value: (Double(amount) / 100).formatted(.currency(code: "USD"))) }
                NativeProjectContactView(project: project)
            }
            if !(project.intake ?? [:]).isEmpty {
                Section("Answers") {
                    ForEach((project.intake ?? [:]).keys.sorted(), id: \.self) { key in
                        let label = forms.first(where: { $0.category == project.category })?.questions.first(where: { $0.id == key })?.label ?? key
                        NativeDetail(label, value: project.intake?[key] ?? "")
                    }
                }
            }
            Section("Photos") {
                ForEach((session.workspace?.uploads ?? []).filter { $0.projectId == project.id && $0.status == "ready" && $0.contentType.hasPrefix("image/") }) { ProjectPhotoView(file: $0, expandable: true) }
            }
            Section("Activity") {
                if let error { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(NativePalette.danger) }
                ForEach(activity) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.summary).font(.subheadline.weight(.semibold)).foregroundStyle(NativePalette.ink)
                        if let reason = item.reason { Text(reason).font(.subheadline) }
                        Text(item.actor_name + " · " + nativeDate(item.created_at)).font(.caption).foregroundStyle(.secondary)
                    }.padding(.vertical, 2)
                }
            }
        }.navigationTitle("Project details").task {
            do {
                forms = try await session.api.request("project-form")
                if project.customerId == session.workspace?.user.id || project.proId == session.workspace?.user.id {
                    activity = try await session.api.request("projects/\(project.id)/activity")
                }
            } catch { self.error = error.localizedDescription }
        }
    }
}

struct NativeProjectContactView: View {
    @EnvironmentObject private var session: SessionStore
    let project: Project
    @State private var contact: NativeProjectContact?
    @State private var available = false
    @State private var error: String?
    var body: some View {
        if let contact {
            if project.customerId == session.workspace?.user.id {
                LabeledContent("Project contact", value: contact.phone)
                LabeledContent("Share with professionals", value: contact.consentAt == nil ? "No — private" : "Yes — calls and texts")
                NavigationLink { NativeContactSettings(project: project) } label: { NativeRowLabel("Change phone sharing", icon: "hand.raised") }
            } else if let url = URL(string: "tel:" + contact.phone) { Link(destination: url) { NativeRowLabel("Call " + contact.phone, icon: "phone", action: true) } }
        } else if available {
            Button { Task { await session.perform {
                contact = try await session.api.request("projects/\(project.id)/contact/reveal", method: "POST", body: [:])
            } } } label: { NativeRowLabel("Reveal customer contact", icon: "eye", action: true) }.disabled(session.busy)
        }
        if let error { Text(error).font(.footnote).foregroundStyle(.secondary) }
        Color.clear.task {
            do {
                if project.customerId == session.workspace?.user.id { contact = try await session.api.request("projects/\(project.id)/contact") }
                else {
                    struct Preview: Decodable { let available: Bool }
                    let preview: Preview? = try await session.api.request("projects/\(project.id)/contact", query: [.init(name: "preview", value: "1")]); available = preview?.available ?? false
                }
            } catch { self.error = error.localizedDescription }
        }.nativeHostRow()
    }
}

struct NativeContactSettings: View {
    @EnvironmentObject private var session: SessionStore
    let project: Project
    @State private var contact: NativeProjectContact?
    @State private var share = false
    var body: some View {
        AplimeForm {
            Section {
                if let contact { NativeDetail("Phone number", value: contact.phone) }
                Toggle("Allow matching professionals to call or text me", isOn: $share)
            } footer: { Text("When disabled, professionals can message you in Aplime. They cannot reveal your number through this project.") }
            Section { Button("Save preference") { Task { await session.perform {
                contact = try await session.api.request("projects/\(project.id)/contact", method: "PATCH", body: ["sharePhone": share]); session.notice = "Phone sharing preference saved."
            } } }.disabled(session.busy || contact == nil).nativePrimaryAction() }
        }.navigationTitle("Contact privacy").nativeErrors().task { await session.perform {
            contact = try await session.api.request("projects/\(project.id)/contact"); share = contact?.consentAt != nil
        } }
    }
}

struct NativeProjectCommunication: View {
    @EnvironmentObject private var session: SessionStore
    let project: Project
    @State private var thread: Discussion?
    var body: some View {
        if let existing = session.discussions.first(where: { $0.project_id == project.id || $0.projects?.contains(where: { $0.id == project.id }) == true }) {
            NavigationLink { ConversationView(thread: existing) } label: { NativeRowLabel("Messages about this project", icon: "bubble.left.and.bubble.right") }
        } else if session.workspace?.user.role == "pro", ["requested", "quoted"].contains(project.status) {
            Button { Task { await session.perform {
                struct Created: Decodable { let id: String }
                let result: Created = try await session.api.request("projects/\(project.id)/discussions", method: "POST", body: [:])
                await session.refresh(); thread = session.discussions.first { $0.id == result.id || $0.project_id == project.id }
            } } } label: { NativeRowLabel("Message customer", icon: "bubble.left.and.bubble.right", action: true) }.disabled(session.busy)
        }
        if let proID = project.proId ?? (session.workspace?.user.role == "pro" ? session.workspace?.user.id : nil), !["completed", "cancelled", "disputed"].contains(project.status) {
            NavigationLink { NativeCallBooking(projectID: project.id, proID: proID) } label: { NativeRowLabel("Schedule a call", icon: "video") }
        }
        Color.clear.sheet(item: $thread) { value in NavigationStack { ConversationView(thread: value).toolbar { Button("Close") { thread = nil } } }.environmentObject(session) }.nativeHostRow()
    }
}
