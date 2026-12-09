import SwiftUI
import FirebaseAuth

enum AplimeStyle {
    static let blue = NativePalette.blue
    static let navy = NativePalette.ink
}

struct BusinessPhoto: View {
    @EnvironmentObject private var session: SessionStore
    let path: String?
    var body: some View {
        Group {
            if let path, let url = URL(string: path, relativeTo: session.api.config.apiURL)?.absoluteURL, url.scheme == "https" {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() }
                    else if phase.error != nil { Image(systemName: "photo").foregroundStyle(.secondary) }
                    else { ProgressView() }
                }
            } else { Image(systemName: "building.2.crop.circle.fill").resizable().scaledToFit().foregroundStyle(AplimeStyle.blue.opacity(0.5)) }
        }.frame(width: 72, height: 72).background(Color(.secondarySystemBackground)).clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct ProfessionalRow: View {
    let pro: Professional
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            BusinessPhoto(path: pro.images?.first(where: { $0.slot == "logo" })?.url)
            VStack(alignment: .leading, spacing: 5) {
                Text(pro.business).font(.headline)
                Text(pro.category + " · " + pro.zip).font(.caption).foregroundStyle(.secondary)
                if pro.reviewCount > 0 { Label(String(format: "%.1f (%d reviews)", pro.rating, pro.reviewCount), systemImage: "star.fill").font(.caption).foregroundStyle(.orange) }
                if pro.verified { Label("Identity verified", systemImage: "checkmark.shield").font(.caption).foregroundStyle(.teal) }
            }
        }.padding(.vertical, 8)
    }
}

struct ProfessionalsView: View {
    @EnvironmentObject private var session: SessionStore
    var savedOnly = false
    @State private var search = ""
    @State private var projectID = ""
    var body: some View {
        AplimeList {
            if !savedOnly && session.workspace?.discoveryMode != "open" {
                Picker("Match to project", selection: $projectID) {
                    Text("All active projects").tag("")
                    ForEach((session.workspace?.projects ?? []).filter(\.isActive)) { Text($0.title).tag($0.id) }
                }
            }
            let pros = (session.workspace?.profiles ?? []).filter {
                (savedOnly ? (session.workspace?.saved ?? []).contains($0.id) :
                    session.workspace?.discoveryMode == "open" ? $0.discoverable == true :
                    projectID.isEmpty ? !($0.matchedProjectIds ?? []).isEmpty : ($0.matchedProjectIds ?? []).contains(projectID)) &&
                (search.isEmpty || ($0.business + " " + $0.category).localizedCaseInsensitiveContains(search))
            }
            ForEach(pros) { pro in NavigationLink { ProfessionalDetail(pro: pro) } label: { ProfessionalRow(pro: pro) } }
            if pros.isEmpty { ContentUnavailableView(savedOnly ? "No saved professionals" : "No professionals found", systemImage: "person.2", description: Text("Try another search or return when more professionals are available.")) }
        }.searchable(text: $search).navigationTitle(savedOnly ? "Saved pros" : "Find professionals")
            .refreshable { await session.refresh() }
    }
}

struct ProfessionalDetail: View {
    @EnvironmentObject private var session: SessionStore
    let pro: Professional
    @State private var conversation: Discussion?
    var body: some View {
        AplimeList {
            Section { ProfessionalRow(pro: pro); Text(pro.bio) }
            Section { NavigationLink("Customer reviews", destination: NativeReviewsView(proID: pro.id)) }
            Section("Services") { Text((pro.serviceCategories ?? [pro.category]).joined(separator: ", ")); LabeledContent("Starting rate", value: pro.rate.formatted(.currency(code: "USD")) + "/hr") }
            if session.workspace?.user.role == "customer" {
                Section {
                    let saved = session.workspace?.saved?.contains(pro.id) == true
                    Button(saved ? "Remove from saved pros" : "Save professional", systemImage: saved ? "heart.fill" : "heart") {
                        Task { await session.perform {
                            let _: OKResponse = try await session.api.request("saved/" + pro.id, method: "POST", body: ["saved": !saved])
                            await session.refresh()
                        } }
                    }.disabled(session.busy)
                }
            }
            Section("Business information") {
                ForEach(NativeBusinessEditor.publicFields, id: \.key) { field in
                    if let value = pro.details?[field.key], !value.displayText.isEmpty {
                        LabeledContent(field.label, value: value.displayText).textSelection(.enabled)
                    }
                }
                Text("Licenses, insurance and qualifications are self-reported. Identity verification is separate.").font(.footnote).foregroundStyle(.secondary)
            }
            Section("Work photos") {
                ForEach((pro.images ?? []).filter { $0.slot != "logo" }) { photo in
                    if let url = URL(string: photo.url, relativeTo: session.api.config.apiURL)?.absoluteURL, url.scheme == "https" {
                        NativeRemotePhoto(path: url.absoluteString)
                    }
                }
            }
            if session.workspace?.user.role == "customer" {
                Section("Discuss a project") {
                    NavigationLink("Request a new project with this professional", destination: PostProjectView(preferredProID: pro.id))
                    ForEach((session.workspace?.projects ?? []).filter { ["requested", "quoted"].contains($0.status) && ($0.proId == nil || $0.proId == pro.id) }) { project in
                        NavigationLink("Schedule call about " + project.title, destination: NativeCallBooking(projectID: project.id, proID: pro.id))
                        Button("Message about " + project.title) { Task { await session.perform {
                            struct Created: Decodable { let id: String }
                            let created: Created = try await session.api.request("projects/\(project.id)/discussions/\(pro.id)", method: "POST", body: [:])
                            await session.refresh()
                            conversation = session.discussions.first { $0.id == created.id || $0.project_id == project.id && $0.pro_id == pro.id }
                            if conversation == nil { session.notice = "Conversation created. Open Messages to continue." }
                        } } }.disabled(session.busy)
                    }
                }
            }
        Section("Safety") { NativeSafetyActions(otherID: pro.id) }
        }.navigationTitle("Professional").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $conversation) { thread in NavigationStack { ConversationView(thread: thread).toolbar { Button("Close") { conversation = nil } } }.environmentObject(session) }
    }
}

struct NativeSettingsView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var name = ""
    @State private var emailAlerts = true
    @State private var categories: [String: Bool] = [:]
    private let categoryKeys = ["projects", "messages", "meetings", "business", "reviews", "support"]
    var body: some View {
        AplimeForm {
            Section("Account details") { TextField("Name", text: $name); Text(session.workspace?.user.email ?? "").foregroundStyle(.secondary) }
            Section("Notifications") {
                Toggle("Email notifications", isOn: $emailAlerts)
                ForEach(categoryKeys, id: \.self) { key in Toggle(key.capitalized, isOn: Binding(get: { categories[key] ?? true }, set: { categories[key] = $0 })).disabled(!emailAlerts) }
            }
            Button("Save changes") { Task { await session.perform {
                let _: OKResponse = try await session.api.request("account", method: "PUT", body: ["name": name.trimmingCharacters(in: .whitespacesAndNewlines), "emailAlerts": emailAlerts, "emailCategories": Dictionary(uniqueKeysWithValues: categoryKeys.map { ($0, categories[$0] ?? true) })])
                await session.refresh()
                session.notice = "Your settings were saved."
            } } }.disabled(session.busy || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name.count > 80)
            Button("Send password reset email") { Task { await session.resetPassword(email: session.workspace?.user.email ?? "") } }.disabled(session.busy)
        NavigationLink("Privacy and account security", destination: NativeAccountSecurity())
        }.navigationTitle("Settings").nativeErrors().task {
            name = session.workspace?.user.name ?? ""
            emailAlerts = session.workspace?.user.settings?.emailAlerts ?? true
            categories = session.workspace?.user.settings?.emailCategories ?? [:]
        }
    }
}

struct NativeSupportView: View {
    struct Page: Decodable { let rows: [SupportTicket]; let total: Int; let page: Int }
    @EnvironmentObject private var session: SessionStore
    @State private var subject = ""
    @State private var bodyText = ""
    @State private var tickets: [SupportTicket] = []
    @State private var total = 0
    @State private var page = 0
    @State private var loading = false
    @State private var error: String?
    @State private var opened: SupportTicket?
    var body: some View {
        AplimeForm {
            Section("Contact support") {
                TextField("Subject", text: $subject)
                TextField("How can we help?", text: $bodyText, axis: .vertical).lineLimit(4...10)
                Button("Send request") { Task { await session.perform {
                    struct Created: Decodable { let id: String }
                    let result: Created = try await session.api.request("support/conversations", method: "POST", body: ["subject": subject, "body": bodyText])
                    opened = SupportTicket(id: result.id, subject: subject, body: bodyText, status: "open", resolution: nil)
                    subject = ""; bodyText = ""; await load(); await session.refresh()
                } } }.disabled(session.busy || subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || subject.count > 120 || bodyText.count > 4000)
            }
            Section("Your requests") {
                ForEach(tickets) { ticket in
                    NavigationLink { NativeSupportConversation(id: ticket.id) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(ticket.subject).font(.headline); Text(ticket.status.capitalized).font(.caption).foregroundStyle(.blue)
                            Text(ticket.body).lineLimit(2)
                        }
                    }
                }
                if tickets.count < total { Button("Load more requests") { Task { await load(more: true) } }.disabled(loading) }
                if loading { ProgressView() }
                if let error { Text(error).foregroundStyle(.red); Button("Retry") { Task { await load() } } }
                if !loading && tickets.isEmpty && error == nil { Text("No support requests yet.").foregroundStyle(.secondary) }
            }
        }.navigationTitle("Help & support").nativeErrors().task { await load() }.refreshable { await load() }
            .sheet(item: $opened) { ticket in NavigationStack { NativeSupportConversation(id: ticket.id).toolbar { Button("Close") { opened = nil } } }.environmentObject(session) }
    }
    private func load(more: Bool = false) async {
        guard !loading else { return }; loading = true; defer { loading = false }
        do {
            let result: Page = try await session.api.request("support/conversations", query: [.init(name: "page", value: String(more ? page + 1 : 1))])
            tickets = more ? tickets + result.rows.filter { row in !tickets.contains { $0.id == row.id } } : result.rows
            total = result.total; page = result.page; error = nil
        } catch is CancellationError { }
        catch { self.error = error.localizedDescription }
    }
}

struct NativeRegistrationView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var email = ""
    @State private var password = ""
    var body: some View {
        NativeAuthScreen(title: "Create your account", subtitle: "Verify your email, then choose Customer or Professional and finish your account details.") {
            NativeField(label: "Email address") {
                TextField("", text: $email).keyboardType(.emailAddress).textContentType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityLabel("Email address")
            }
            NativePasswordField(label: "Password", text: $password, contentType: .newPassword, help: "Use at least 12 characters.")
            Button("Create account") { Task { await session.perform {
                let result = try await Auth.auth().createUser(withEmail: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
                try await result.user.sendEmailVerification()
                session.notice = "Check your email to verify your account."
            } } }.buttonStyle(NativePrimaryButton()).disabled(session.busy || email.isEmpty || password.count < 12)
        }.navigationTitle("Create account").navigationBarTitleDisplayMode(.inline)
    }
}
