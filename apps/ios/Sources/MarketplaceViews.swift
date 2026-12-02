import SwiftUI
import FirebaseAuth

enum AplimeStyle {
    static let blue = Color(red: 0.02, green: 0.27, blue: 0.98)
    static let navy = Color(red: 0.04, green: 0.06, blue: 0.23)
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
    var body: some View {
        List {
            let pros = (session.workspace?.profiles ?? []).filter {
                (!savedOnly || (session.workspace?.saved ?? []).contains($0.id)) &&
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
        List {
            Section { ProfessionalRow(pro: pro); Text(pro.bio) }
            Section("Services") { Text(pro.category); LabeledContent("Starting rate", value: pro.rate.formatted(.currency(code: "USD")) + "/hr") }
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
            Section("Work photos") {
                ForEach((pro.images ?? []).filter { $0.slot != "logo" }) { photo in
                    if let url = URL(string: photo.url, relativeTo: session.api.config.apiURL)?.absoluteURL, url.scheme == "https" {
                        AsyncImage(url: url) { phase in
                            if let image = phase.image { image.resizable().scaledToFit().frame(maxHeight: 320).accessibilityLabel("Work photo") }
                            else if phase.error != nil { Text("Photo unavailable") }
                            else { ProgressView() }
                        }
                    }
                }
            }
            if session.workspace?.user.role == "customer" {
                Section("Discuss a project") {
                    ForEach((session.workspace?.projects ?? []).filter { ["requested", "quoted"].contains($0.status) && ($0.proId == nil || $0.proId == pro.id) }) { project in
                        Button("Message about " + project.title) { Task { await session.perform {
                            struct Created: Decodable { let id: String }
                            let created: Created = try await session.api.request("projects/\(project.id)/discussions/\(pro.id)", method: "POST", body: [:])
                            await session.refresh()
                            conversation = session.discussions.first { $0.id == created.id || $0.project_id == project.id && $0.business == pro.business }
                            if conversation == nil { session.notice = "Conversation created. Open Messages to continue." }
                        } } }.disabled(session.busy)
                    }
                }
            }
        }.navigationTitle("Professional").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $conversation) { thread in NavigationStack { ConversationView(thread: thread).toolbar { Button("Close") { conversation = nil } } }.environmentObject(session) }
    }
}

struct NativeSubscriptionView: View {
    struct Billing: Decodable {
        let status: String; let cancelAtPeriodEnd: Bool; let canManage: Bool; let periodEnd: String?
    }
    @EnvironmentObject private var session: SessionStore
    @Environment(\.openURL) private var openURL
    @State private var billing: Billing?
    @State private var error: String?
    var body: some View {
        List {
            if let billing {
                Section("Membership") {
                    LabeledContent("Status", value: billing.status.capitalized)
                    if let end = billing.periodEnd { LabeledContent(billing.cancelAtPeriodEnd ? "Ends" : "Renews", value: String(end.prefix(10))) }
                    if billing.canManage {
                        Button("Manage billing securely") { Task { await session.perform {
                            let result: FileResponse = try await session.api.request("subscription/portal", method: "POST", body: [:])
                            guard let url = URL(string: result.url), url.scheme == "https", url.host == "billing.stripe.com" else { throw URLError(.badURL) }
                            openURL(url)
                        } } }.disabled(session.busy)
                        Text("Payment details open in Stripe's secure billing portal.").font(.footnote).foregroundStyle(.secondary)
                    } else { Text("Contact support for help with membership enrollment.") }
                }
            } else if let error { Text(error).foregroundStyle(.red); Button("Try again") { Task { await load() } } }
            else { ProgressView("Loading membership…") }
        }.navigationTitle("Subscription").task { await load() }.refreshable { await load() }
    }
    private func load() async {
        do { billing = try await session.api.request("subscription"); error = nil }
        catch { self.error = error.localizedDescription }
    }
}

struct NativeSettingsView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var name = ""
    @State private var emailAlerts = true
    var body: some View {
        Form {
            Section("Account details") { TextField("Name", text: $name); Text(session.workspace?.user.email ?? "").foregroundStyle(.secondary) }
            Section("Notifications") { Toggle("Email notifications", isOn: $emailAlerts) }
            Button("Save changes") { Task { await session.perform {
                let _: OKResponse = try await session.api.request("account", method: "PUT", body: ["name": name.trimmingCharacters(in: .whitespacesAndNewlines), "emailAlerts": emailAlerts])
                await session.refresh()
                session.notice = "Your settings were saved."
            } } }.disabled(session.busy || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name.count > 80)
            Button("Send password reset email") { Task { await session.resetPassword(email: session.workspace?.user.email ?? "") } }.disabled(session.busy)
        }.navigationTitle("Settings").task {
            name = session.workspace?.user.name ?? ""
            emailAlerts = session.workspace?.user.settings?.emailAlerts ?? true
        }
    }
}

struct NativeSupportView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var subject = ""
    @State private var bodyText = ""
    var body: some View {
        Form {
            Section("Contact support") {
                TextField("Subject", text: $subject)
                TextField("How can we help?", text: $bodyText, axis: .vertical).lineLimit(4...10)
                Button("Send request") { Task { await session.perform {
                    let _: OKResponse = try await session.api.request("support", method: "POST", body: ["subject": subject, "body": bodyText])
                    subject = ""; bodyText = ""; await session.refresh()
                    session.notice = "Your support request has been received."
                } } }.disabled(session.busy || subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || subject.count > 120 || bodyText.count > 3000)
            }
            Section("Your requests") {
                ForEach(session.workspace?.tickets ?? []) { ticket in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(ticket.subject).font(.headline); Text(ticket.status.capitalized).font(.caption).foregroundStyle(.blue)
                        Text(ticket.body)
                        if let resolution = ticket.resolution { Text(resolution).foregroundStyle(.secondary) }
                    }
                }
            }
        }.navigationTitle("Help & support")
    }
}

struct NativeScheduleView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var meetings: [Meeting] = []
    @State private var error: String?
    @State private var loading = true
    var body: some View {
        NavigationStack {
            List {
                if loading { ProgressView("Loading schedule…") }
                if let error { Text(error).foregroundStyle(.red); Button("Try again") { Task { await load() } } }
                ForEach(meetings) { meeting in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(meeting.title).font(.headline)
                        Text(meeting.business).foregroundStyle(.secondary)
                        Text(meeting.startsAt.replacingOccurrences(of: "T", with: " ").prefix(16))
                        Label(meeting.mode.capitalized + " · " + meeting.status.capitalized, systemImage: "calendar").foregroundStyle(.blue)
                    }.padding(.vertical, 6)
                }
                if !loading && error == nil && meetings.isEmpty { ContentUnavailableView("No scheduled calls", systemImage: "calendar", description: Text("Your requested and confirmed appointments will appear here.")) }
            }.navigationTitle("Schedule").task { await load() }.refreshable { await load() }
        }
    }
    private func load() async {
        defer { loading = false }
        do { meetings = try await session.api.request("call-meetings"); error = nil }
        catch is CancellationError { }
        catch { self.error = error.localizedDescription }
    }
}

struct NativeRegistrationView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var email = ""
    @State private var password = ""
    var body: some View {
        Form {
            Section("Create your Aplime account") {
                TextField("Email", text: $email).keyboardType(.emailAddress).textContentType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("Password", text: $password).textContentType(.newPassword)
                Text("Verify your email, then choose Customer or Professional and finish your account details.").font(.footnote)
                Button("Create account") { Task { await session.perform {
                    let result = try await Auth.auth().createUser(withEmail: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
                    try await result.user.sendEmailVerification()
                    session.notice = "Check your email to verify your account."
                } } }.disabled(session.busy || email.isEmpty || password.count < 8)
            }
        }.navigationTitle("Create account")
    }
}
