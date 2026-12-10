import SwiftUI

struct NativeProjectOverview: View {
    struct Activity: Decodable, Identifiable { let id: String; let summary: String; let reason: String?; let actor_name: String; let created_at: String }
    @EnvironmentObject private var session: SessionStore
    let project: Project
    @StateObject private var contact = NativeProjectContactModel()
    @State private var activity: [Activity] = []
    @State private var forms: [ServiceForm] = []
    @State private var error: String?
    private var photos: [ProjectFile] {
        (session.workspace?.uploads ?? []).filter { $0.projectId == project.id && $0.status == "ready" && $0.contentType.hasPrefix("image/") }
    }
    private var budget: String? {
        switch (project.budgetMin, project.budgetMax) {
        case let (low?, high?): return nativeMoney(low) + " – " + nativeMoney(high)
        case let (low?, nil): return "From " + nativeMoney(low)
        case let (nil, high?): return "Up to " + nativeMoney(high)
        default: return nil
        }
    }
    var body: some View {
        AplimeList {
            Section { NativeHero(title: project.title, subtitle: project.description, status: project.status, statusLabel: project.statusLabel) }
            Section("Details") {
                NativeDetail("Service", value: project.category, icon: NativeService.icon(project.category))
                NativeDetail("Property", value: project.propertyType.capitalized, icon: "building.2")
                NativeDetail("Timing", value: project.urgency.replacingOccurrences(of: "_", with: " ").capitalized, icon: "clock")
                NativeDetail("ZIP code", value: project.zip, icon: "mappin.and.ellipse")
                if let address = project.address { NativeDetail("Address", value: (address + " " + (project.addressUnit ?? "")).trimmingCharacters(in: .whitespaces), icon: "map") }
                if let scheduled = project.scheduledAt { NativeDetail("Appointment", value: nativeDate(scheduled), icon: "calendar") }
                if let budget { NativeDetail("Budget", value: budget, icon: "dollarsign.circle") }
                NativeProjectContactView(project: project, model: contact)
            }
            if !(project.intake ?? [:]).isEmpty {
                Section("Answers") {
                    ForEach((project.intake ?? [:]).keys.sorted(), id: \.self) { key in
                        let label = forms.first(where: { $0.category == project.category })?.questions.first(where: { $0.id == key })?.label ?? key
                        NativeDetail(label, value: project.intake?[key] ?? "")
                    }
                }
            }
            if !photos.isEmpty {
                Section("Photos") { ForEach(photos) { ProjectPhotoView(file: $0, expandable: true) } }
            }
            if error != nil || !activity.isEmpty {
                Section("Activity") {
                    if let error { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(NativePalette.danger) }
                    ForEach(activity) { item in
                        HStack(alignment: .top, spacing: 12) {
                            Circle().fill(NativePalette.blue).frame(width: 8, height: 8).padding(.top, 6).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.summary).font(.subheadline.weight(.semibold)).foregroundStyle(NativePalette.ink)
                                if let reason = item.reason { Text(reason).font(.subheadline) }
                                Text(item.actor_name + " · " + nativeDate(item.created_at)).font(.caption).foregroundStyle(.secondary)
                            }
                        }.padding(.vertical, 2)
                    }
                }
            }
        }.navigationTitle("Project details").navigationBarTitleDisplayMode(.inline)
        .task { await contact.load(project, session: session) }
        .task {
            do {
                forms = try await session.api.request("project-form")
                if project.customerId == session.workspace?.user.id || project.proId == session.workspace?.user.id {
                    activity = try await session.api.request("projects/\(project.id)/activity")
                }
            } catch { self.error = error.localizedDescription }
        }
    }
}

@MainActor final class NativeProjectContactModel: ObservableObject {
    @Published var contact: NativeProjectContact?
    @Published var available = false
    @Published var error: String?
    func load(_ project: Project, session: SessionStore) async {
        do {
            if project.customerId == session.workspace?.user.id { contact = try await session.api.request("projects/\(project.id)/contact") }
            else {
                struct Preview: Decodable { let available: Bool }
                let preview: Preview? = try await session.api.request("projects/\(project.id)/contact", query: [.init(name: "preview", value: "1")])
                available = preview?.available ?? false
            }
            error = nil
        } catch { self.error = error.localizedDescription }
    }
}

/// Contact rows for a project; the screen that shows them owns and loads the model.
struct NativeProjectContactView: View {
    @EnvironmentObject private var session: SessionStore
    let project: Project
    @ObservedObject var model: NativeProjectContactModel
    var body: some View {
        if let contact = model.contact {
            if project.customerId == session.workspace?.user.id {
                NativeDetail("Project contact", value: contact.phone, icon: "phone")
                NavigationLink { NativeContactSettings(project: project) } label: {
                    NativeRowLabel("Phone sharing", icon: "hand.raised", detail: contact.consentAt == nil ? "Private. Professionals message you in Aplime." : "Shared with matching professionals for calls and texts.")
                }
            } else if let url = URL(string: "tel:" + contact.phone) { Link(destination: url) { NativeRowLabel("Call " + contact.phone, icon: "phone", action: true) } }
        } else if model.available {
            Button { Task { await session.perform {
                model.contact = try await session.api.request("projects/\(project.id)/contact/reveal", method: "POST", body: [:])
            } } } label: { NativeRowLabel("Reveal customer contact", icon: "eye", action: true) }.disabled(session.busy)
        }
        if let error = model.error { Text(error).font(.footnote).foregroundStyle(.secondary) }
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

/// Message and call rows for a project; the screen that shows them presents `thread`.
struct NativeProjectCommunication: View {
    @EnvironmentObject private var session: SessionStore
    let project: Project
    @Binding var thread: Discussion?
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
    }
}
