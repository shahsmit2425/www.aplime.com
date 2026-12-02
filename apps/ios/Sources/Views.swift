import SwiftUI
import FirebaseAuth

struct WebsiteLink: View {
    @EnvironmentObject private var session: SessionStore
    let title: String
    let path: String
    var icon = "arrow.up.right.square"
    var body: some View {
        Link(destination: session.api.config.website(path)) {
            Label(title + " · Website", systemImage: icon)
        }
    }
}

struct SignInView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var email = ""
    @State private var password = ""
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("Aplime", systemImage: "house.fill").font(.largeTitle.bold()).foregroundStyle(.blue)
                    Text("Your projects and conversations, together.").foregroundStyle(.secondary)
                    if session.api.config.environment != "production" {
                        Text(session.api.config.environment.capitalized + " environment").font(.caption)
                    }
                }
                Section("Sign in") {
                    TextField("Email", text: $email).textContentType(.username).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("Password", text: $password).textContentType(.password)
                    Button("Sign in") { Task { await session.signIn(email: email, password: password) } }
                        .disabled(email.isEmpty || password.isEmpty || session.busy)
                    Button("Continue with Google") { Task { await session.googleSignIn() } }.disabled(session.busy)
                    Button("Forgot password?") { Task { await session.resetPassword(email: email) } }.disabled(email.isEmpty || session.busy)
                }
                Section {
                    WebsiteLink(title: "Create an account", path: "register", icon: "person.badge.plus")
                } footer: { Text("Account creation opens the Aplime website. Return here to sign in after verifying your email.") }
                if session.busy { ProgressView() }
            }
            .navigationTitle("Welcome")
        }
    }
}

struct VerificationView: View {
    @EnvironmentObject private var session: SessionStore
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Verify your email to access your projects and messages.")
                    Button("I've verified my email") { Task { await session.checkVerification() } }
                    Button("Send verification email") {
                        Task { await session.perform {
                            try await Auth.auth().currentUser?.sendEmailVerification()
                            session.notice = "Check your inbox for your verification email."
                        } }
                    }
                    Button("Sign out") { Task { await session.signOut() } }
                }.disabled(session.busy)
            }.navigationTitle("Verify email")
        }
    }
}

struct AccountSetupView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var name = ""
    @State private var role = "customer"
    var body: some View {
        NavigationStack {
            Form {
                TextField("Your name", text: $name).textContentType(.name)
                Picker("Account type", selection: $role) {
                    Text("Customer").tag("customer")
                    Text("Professional").tag("pro")
                }
                Text("Professionals must complete their business profile and approval steps before responding to projects.").font(.footnote).foregroundStyle(.secondary)
                Button("Create account") { Task { await session.completeAccount(name: name.trimmingCharacters(in: .whitespacesAndNewlines), role: role) } }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name.count > 80 || session.busy)
                Button("Sign out") { Task { await session.signOut() } }
            }.navigationTitle("Your account")
        }
    }
}

struct MainTabs: View {
    var body: some View {
        TabView {
            ProjectsView().tabItem { Label("Projects", systemImage: "briefcase") }
            ChatsView().tabItem { Label("Chats", systemImage: "bubble.left.and.bubble.right") }
            ProfileView().tabItem { Label("Account", systemImage: "person.crop.circle") }
        }
    }
}

struct ProjectsView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var status = "all"
    private var projects: [Project] {
        (session.workspace?.projects ?? []).filter { status == "all" || $0.status == status }
    }
    var body: some View {
        NavigationStack {
            List {
                if session.api.config.environment != "production" {
                    Text(session.api.config.environment.capitalized + " environment").font(.caption).foregroundStyle(.secondary)
                }
                Picker("Project status", selection: $status) {
                    Text("All statuses").tag("all")
                    ForEach(["requested", "quoted", "booked", "in_progress", "paused", "completed", "cancelled", "disputed"], id: \.self) {
                        Text($0.replacingOccurrences(of: "_", with: " ").capitalized).tag($0)
                    }
                }
                projectSection("Active projects", items: projects.filter(\.isActive))
                if session.workspace?.user.role == "pro", status == "all" {
                    projectSection("Available projects", items: session.workspace?.leads ?? [])
                }
                projectSection("Past projects", items: projects.filter { !$0.isActive })
                if projects.isEmpty && (session.workspace?.leads.isEmpty ?? true) {
                    ContentUnavailableView("No projects yet", systemImage: "briefcase", description: Text("Your projects will appear here when available."))
                }
            }
            .navigationTitle("Projects")
            .refreshable { await session.refresh() }
            .toolbar {
                if session.workspace?.user.role == "customer" {
                    WebsiteLink(title: "Post project", path: "projects/new", icon: "plus")
                }
            }
        }
    }
    @ViewBuilder private func projectSection(_ title: String, items: [Project]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items) { project in
                    NavigationLink {
                        ProjectDetailView(project: project)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "briefcase.fill").foregroundStyle(.blue).frame(width: 34)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(project.title).font(.headline).lineLimit(2)
                                Text(project.category + " · " + project.zip).font(.subheadline).foregroundStyle(.secondary)
                                Text(project.statusLabel).font(.caption.weight(.semibold)).foregroundStyle(.blue)
                            }.padding(.vertical, 6)
                        }
                    }
                }
            }
        }
    }
}

struct ProjectDetailView: View {
    @EnvironmentObject private var session: SessionStore
    let project: Project
    var body: some View {
        List {
            Section {
                Text(project.title).font(.title2.bold())
                Text(project.statusLabel).foregroundStyle(.blue)
                Text(project.description)
            }
            Section("Project details") {
                LabeledContent("Service", value: project.category)
                LabeledContent("ZIP code", value: project.zip)
                LabeledContent("Property", value: project.propertyType.capitalized)
                LabeledContent("Timing", value: project.urgency.replacingOccurrences(of: "_", with: " ").capitalized)
            }
            let files = (session.workspace?.uploads ?? []).filter { $0.projectId == project.id && $0.status == "ready" && $0.contentType.hasPrefix("image/") }
            if !files.isEmpty {
                Section("Project photos") { ForEach(files) { ProjectPhotoView(file: $0) } }
            }
            Section {
                WebsiteLink(title: "Manage project and estimates", path: "project/" + project.id)
            } footer: { Text("Editing, estimates, reviews, scheduling and calls currently open on the website. You may need to sign in there.") }
        }
        .navigationTitle("Project").navigationBarTitleDisplayMode(.inline)
    }
}

struct ProjectPhotoView: View {
    @EnvironmentObject private var session: SessionStore
    let file: ProjectFile
    @State private var url: URL?
    @State private var error: String?
    @State private var attempt = 0
    var body: some View {
        VStack(alignment: .leading) {
            if let url {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { image.resizable().scaledToFit().frame(maxHeight: 280).accessibilityLabel(file.name) }
                    else if phase.error != nil { Button("Reload photo") { attempt += 1 } }
                    else { ProgressView() }
                }
            } else if let error {
                Text(error).font(.footnote)
                Button("Reload photo") { attempt += 1 }
            }
            else { ProgressView("Loading photo…") }
        }.task(id: attempt) {
            do {
                error = nil
                url = nil
                let response: FileResponse = try await session.api.request("uploads/" + file.id)
                guard let signedURL = URL(string: response.url), signedURL.scheme == "https" else { throw URLError(.badURL) }
                url = signedURL
            } catch is CancellationError { }
            catch { self.error = error.localizedDescription }
        }
    }
}

struct ChatsView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var search = ""
    var body: some View {
        NavigationStack {
            List {
                ForEach(session.discussions.filter { search.isEmpty || ($0.name(for: session.workspace?.user.role ?? "customer") + " " + $0.title).localizedCaseInsensitiveContains(search) }) { thread in
                    NavigationLink {
                        ConversationView(thread: thread)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "person.crop.circle.fill").font(.largeTitle).foregroundStyle(.blue.opacity(0.7))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(thread.name(for: session.workspace?.user.role ?? "customer")).font(.headline)
                                Text(thread.messages.last?.body ?? thread.title).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                            }
                            Spacer()
                            if thread.unread_count > 0 { Text("\(thread.unread_count)").font(.caption.bold()).padding(7).background(.blue, in: Circle()).foregroundStyle(.white).accessibilityLabel("\(thread.unread_count) unread") }
                        }.padding(.vertical, 5)
                    }
                }
                if session.discussions.isEmpty {
                    ContentUnavailableView("No conversations yet", systemImage: "bubble.left.and.bubble.right", description: Text("Start a conversation from a project on the website. Your messages will appear here."))
                }
            }
            .listStyle(.plain).searchable(text: $search)
            .navigationTitle("Chats")
            .refreshable { await session.refresh() }
        }
    }
}

struct ProfileView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var confirmSignOut = false
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label(session.workspace?.user.name ?? "Account", systemImage: "person.crop.circle.fill").font(.title2.bold())
                    Text(session.workspace?.user.email ?? "").foregroundStyle(.secondary)
                    Text(session.workspace?.user.role == "pro" ? "Professional account" : "Customer account")
                }
                Section("Notifications") {
                    Button { Task { await session.enableNotifications() } } label: { Label("Enable push notifications", systemImage: "bell.badge") }.disabled(session.busy)
                }
                Section("Continue on the website") {
                    WebsiteLink(title: "Schedule", path: "schedule", icon: "calendar")
                    WebsiteLink(title: "Account settings", path: "settings", icon: "gearshape")
                    if session.workspace?.user.role == "pro" {
                        WebsiteLink(title: "My business", path: "profile", icon: "building.2")
                        WebsiteLink(title: "Subscription", path: "subscription", icon: "creditcard")
                    } else { WebsiteLink(title: "Saved professionals", path: "saved", icon: "heart") }
                    WebsiteLink(title: "Help and support", path: "messages/new-support", icon: "questionmark.circle")
                }
                Section {
                    Text("Website links open in your browser and may require a separate sign-in.").font(.footnote).foregroundStyle(.secondary)
                    Text("SwiftUI · Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—") · Build \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—")")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Sign out", role: .destructive) { confirmSignOut = true }.disabled(session.busy)
                }
            }.navigationTitle("Account")
            .confirmationDialog("Sign out of Aplime?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) { Task { await session.signOut() } }
            }
        }
    }
}
