import SwiftUI
import FirebaseAuth

enum AplimeStyle {
    static let blue = NativePalette.blue
    static let navy = NativePalette.ink
}

struct BusinessPhoto: View {
    @EnvironmentObject private var session: SessionStore
    let path: String?
    var size: CGFloat = 72
    var body: some View {
        Group {
            if let path, let url = URL(string: path, relativeTo: session.api.config.apiURL)?.absoluteURL, url.scheme == "https" {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() }
                    else if phase.error != nil { Image(systemName: "photo").foregroundStyle(.secondary) }
                    else { ProgressView() }
                }
            } else { Image(systemName: "building.2.fill").font(.system(size: size * 0.4)).foregroundStyle(AplimeStyle.blue.opacity(0.55)) }
        }
        .frame(width: size, height: size).background(NativePalette.blue.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).stroke(NativePalette.border))
        .accessibilityHidden(true)
    }
}

struct ProfessionalRow: View {
    let pro: Professional
    var body: some View {
        HStack(spacing: 14) {
            BusinessPhoto(path: pro.images?.first(where: { $0.slot == "logo" })?.url, size: 60)
            VStack(alignment: .leading, spacing: 4) {
                Text(pro.business).font(.headline).foregroundStyle(NativePalette.ink).lineLimit(2).multilineTextAlignment(.leading)
                Text(pro.category + " · " + pro.zip).font(.subheadline).foregroundStyle(.secondary)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { rating; verified }
                    VStack(alignment: .leading, spacing: 3) { rating; verified }
                }.font(.footnote)
            }
            Spacer(minLength: 0)
        }.padding(.vertical, 4).accessibilityElement(children: .combine)
    }
    @ViewBuilder private var rating: some View {
        if pro.reviewCount > 0 {
            HStack(spacing: 4) {
                Image(systemName: "star.fill").foregroundStyle(NativePalette.amber)
                Text(String(format: "%.1f", pro.rating)).fontWeight(.semibold).foregroundStyle(NativePalette.ink)
                Text("(" + pro.reviewCount.formatted() + ")").foregroundStyle(.secondary)
            }.accessibilityElement(children: .ignore).accessibilityLabel(String(format: "%.1f stars, %d reviews", pro.rating, pro.reviewCount))
        } else { Text("No reviews yet").foregroundStyle(.secondary) }
    }
    @ViewBuilder private var verified: some View {
        if pro.verified {
            HStack(spacing: 3) {
                Image(systemName: "checkmark.shield.fill")
                Text("Identity verified").fontWeight(.medium)
            }.foregroundStyle(NativePalette.success)
        }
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
    @State private var requesting = false
    private var customer: Bool { session.workspace?.user.role == "customer" }
    private var saved: Bool { session.workspace?.saved?.contains(pro.id) == true }
    private var workPhotos: [Professional.Photo] { (pro.images ?? []).filter { $0.slot != "logo" } }
    private var openProjects: [Project] {
        (session.workspace?.projects ?? []).filter { ["requested", "quoted"].contains($0.status) && ($0.proId == nil || $0.proId == pro.id) }
    }
    @ViewBuilder private var rating: some View {
        if pro.reviewCount > 0 {
            HStack(spacing: 5) {
                Image(systemName: "star.fill").foregroundStyle(NativePalette.amber)
                Text(String(format: "%.1f", pro.rating) + " (" + pro.reviewCount.formatted() + (pro.reviewCount == 1 ? " review)" : " reviews)")).foregroundStyle(NativePalette.ink)
            }
        } else { Text("No reviews yet").foregroundStyle(.secondary) }
    }
    @ViewBuilder private var verified: some View {
        if pro.verified {
            HStack(spacing: 5) {
                Image(systemName: "checkmark.shield.fill")
                Text("Identity verified").fontWeight(.medium)
            }.foregroundStyle(NativePalette.success)
        }
    }
    var body: some View {
        AplimeList {
            if !workPhotos.isEmpty {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) { ForEach(workPhotos) { NativeRemotePhoto(path: $0.url, tile: CGSize(width: 300, height: 210)) } }
                            .padding(.horizontal, 6)
                    }.padding(.vertical, 6).nativeBareRow()
                }
            }
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        BusinessPhoto(path: pro.images?.first(where: { $0.slot == "logo" })?.url, size: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pro.business).font(.title.weight(.bold)).foregroundStyle(NativePalette.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                            Text(pro.category + " · " + pro.zip).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 14) { rating; verified }
                        VStack(alignment: .leading, spacing: 6) { rating; verified }
                    }.font(.subheadline)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(pro.rate.formatted(.currency(code: "USD").precision(.fractionLength(pro.rate == pro.rate.rounded() ? 0 : 2)))).font(.largeTitle.weight(.bold)).monospacedDigit().foregroundStyle(NativePalette.ink)
                        Text("/ hour starting rate").foregroundStyle(.secondary)
                    }.accessibilityElement(children: .combine)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 4).nativeBareRow()
            }
            if customer {
                Section { Button { requesting = true } label: { Label("Request a project", systemImage: "plus") }.nativePrimaryAction() }
            }
            if !pro.bio.isEmpty {
                Section("About the business") { Text(pro.bio).foregroundStyle(NativePalette.ink).fixedSize(horizontal: false, vertical: true) }
            }
            Section("Services offered") {
                NativeFlow { ForEach(pro.serviceCategories ?? [pro.category], id: \.self) { NativeFact($0, icon: NativeService.icon($0)) } }.padding(.vertical, 6)
            }
            Section { NavigationLink { NativeReviewsView(proID: pro.id) } label: { NativeRowLabel("Customer reviews", icon: "star.bubble", detail: pro.reviewCount > 0 ? pro.reviewCount.formatted() + (pro.reviewCount == 1 ? " review" : " reviews") : "No reviews yet") } }
            Section {
                ForEach(NativeBusinessEditor.publicFields, id: \.key) { field in
                    if let value = pro.details?[field.key], !value.displayText.isEmpty {
                        NativeDetail(field.label, value: value.displayText).textSelection(.enabled)
                    }
                }
            } header: { Text("Business information") } footer: { Text("Licenses, insurance and qualifications are self-reported. Identity verification is separate.") }
            if customer && !openProjects.isEmpty {
                Section("Discuss a project") {
                    ForEach(openProjects) { project in
                        NavigationLink { NativeCallBooking(projectID: project.id, proID: pro.id) } label: { NativeRowLabel("Schedule a call", icon: "video", detail: project.title) }
                        Button { Task { await session.perform {
                            struct Created: Decodable { let id: String }
                            let created: Created = try await session.api.request("projects/\(project.id)/discussions/\(pro.id)", method: "POST", body: [:])
                            await session.refresh()
                            conversation = session.discussions.first { $0.id == created.id || $0.project_id == project.id && $0.pro_id == pro.id }
                            if conversation == nil { session.notice = "Conversation created. Open Messages to continue." }
                        } } } label: { NativeRowLabel("Send a message", icon: "bubble.left.and.bubble.right", detail: project.title, action: true) }.disabled(session.busy)
                    }
                }
            }
        if pro.id != session.workspace?.user.id { Section("Safety") { NativeSafetyActions(otherID: pro.id) } }
        }.navigationTitle("Professional").navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $requesting) { PostProjectView(preferredProID: pro.id) }
            .toolbar {
                if customer {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { Task { await session.perform {
                            let _: OKResponse = try await session.api.request("saved/" + pro.id, method: "POST", body: ["saved": !saved])
                            await session.refresh()
                        } } } label: { Label(saved ? "Remove from saved pros" : "Save professional", systemImage: saved ? "heart.fill" : "heart") }
                            .tint(saved ? Color.red : NativePalette.blue).disabled(session.busy)
                    }
                }
            }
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
            Section("Account details") { NativeInput("Name", text: $name); NativeDetail("Email", value: session.workspace?.user.email ?? "") }
            Section("Notifications") {
                Toggle("Email notifications", isOn: $emailAlerts)
                ForEach(categoryKeys, id: \.self) { key in Toggle(key.capitalized, isOn: Binding(get: { categories[key] ?? true }, set: { categories[key] = $0 })).disabled(!emailAlerts) }
            }
            Section { Button("Save changes") { Task { await session.perform {
                let _: OKResponse = try await session.api.request("account", method: "PUT", body: ["name": name.trimmingCharacters(in: .whitespacesAndNewlines), "emailAlerts": emailAlerts, "emailCategories": Dictionary(uniqueKeysWithValues: categoryKeys.map { ($0, categories[$0] ?? true) })])
                await session.refresh()
                session.notice = "Your settings were saved."
            } } }.disabled(session.busy || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name.count > 80).nativePrimaryAction() }
            Section("Security") {
                Button { Task { await session.resetPassword(email: session.workspace?.user.email ?? "") } } label: { NativeRowLabel("Send password reset email", icon: "envelope", action: true) }.disabled(session.busy)
                NavigationLink { NativeAccountSecurity() } label: { NativeRowLabel("Privacy and account security", icon: "lock.shield") }
            }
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
                NativeInput("Subject", text: $subject)
                NativeInput("How can we help?", text: $bodyText, lines: 4...10)
            }
            Section { Button("Send request") { Task { await session.perform {
                    struct Created: Decodable { let id: String }
                    let result: Created = try await session.api.request("support/conversations", method: "POST", body: ["subject": subject, "body": bodyText])
                    opened = SupportTicket(id: result.id, subject: subject, body: bodyText, status: "open", resolution: nil)
                    subject = ""; bodyText = ""; await load(); await session.refresh()
                } } }.disabled(session.busy || subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || subject.count > 120 || bodyText.count > 4000).nativePrimaryAction()
            }
            Section("Your requests") {
                ForEach(tickets) { ticket in
                    NavigationLink { NativeSupportConversation(id: ticket.id) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(ticket.subject).font(.headline).foregroundStyle(NativePalette.ink)
                            Text(ticket.body).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                            NativeBadge(title: ticket.status.capitalized, status: ticket.status)
                        }.padding(.vertical, 2)
                    }
                }
                if tickets.count < total { Button { Task { await load(more: true) } } label: { NativeRowLabel("Load more requests", icon: "arrow.down.circle", action: true) }.disabled(loading) }
                if loading { ProgressView() }
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(NativePalette.danger)
                    Button { Task { await load() } } label: { NativeRowLabel("Retry", icon: "arrow.clockwise", action: true) }
                }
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
