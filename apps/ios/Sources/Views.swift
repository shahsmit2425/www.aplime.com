import SwiftUI
import FirebaseAuth

struct SignInView: View {
    var allowProjectStart = true
    @EnvironmentObject private var session: SessionStore
    @State private var email = ""
    @State private var password = ""
    var body: some View {
        NavigationStack {
            AplimeForm {
                Section {
                    NativeHero(title: "Welcome to Aplime", subtitle: "Your home projects, trusted local professionals, and conversations — together.")
                    if session.api.config.environment != "production" {
                        Text(session.api.config.environment.capitalized + " environment").font(.caption)
                    }
                }
                Section("Sign in") {
                    TextField("Email", text: $email).textContentType(.username).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("Password", text: $password).textContentType(.password)
                    Button("Sign in") { Task { await session.signIn(email: email, password: password) } }
                        .buttonStyle(NativePrimaryButton()).disabled(email.isEmpty || password.isEmpty || session.busy)
                    Button("Continue with Google") { Task { await session.googleSignIn() } }.disabled(session.busy)
                    Button("Forgot password?") { Task { await session.resetPassword(email: email) } }.disabled(email.isEmpty || session.busy)
                }
                Section {
                    NavigationLink("Create an account") { NativeRegistrationView() }
                    if allowProjectStart { NavigationLink("Start a project — sign in before publishing", destination: PostProjectView()) }
                }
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
            AplimeForm {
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
            AplimeForm {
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
            ProjectsView().tabItem { Label("Dashboard", systemImage: "house") }
            NativeScheduleView().tabItem { Label("Schedule", systemImage: "calendar") }
            ChatsView().tabItem { Label("Messages", systemImage: "bubble.left.and.bubble.right") }
            ProfileView().tabItem { Label("Account", systemImage: "person.crop.circle") }
        }.tint(NativePalette.blue).toolbarBackground(.visible, for: .tabBar)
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
            AplimeList {
                if session.api.config.environment != "production" {
                    Text(session.api.config.environment.capitalized + " environment").font(.caption).foregroundStyle(.secondary)
                }
                Section {
                    NativeHero(title: "Your projects, together.", subtitle: "Manage your next steps, estimates, and conversations in one place.", icon: "square.grid.2x2.fill")
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { dashboardMetrics }
                        VStack(spacing: 10) { dashboardMetrics }
                    }
                }
                Picker("Project status", selection: $status) {
                    Text("All statuses").tag("all")
                    ForEach(["requested", "quoted", "booked", "in_progress", "paused", "completed", "cancelled", "disputed"], id: \.self) {
                        Text($0.replacingOccurrences(of: "_", with: " ").capitalized).tag($0)
                    }
                }
                projectSection("Active projects", items: projects.filter(\.isActive))
                if session.workspace?.user.role == "pro" {
                    Section { NavigationLink("My business setup", destination: NativeBusinessView()); NavigationLink("Subscription", destination: NativeSubscriptionView()) }
                    projectSection("Available projects", items: (session.workspace?.leads ?? []).filter { status == "all" || $0.status == status })
                }
                projectSection("Past projects", items: projects.filter { !$0.isActive })
                if projects.isEmpty && (session.workspace?.leads.isEmpty ?? true) {
                    ContentUnavailableView("No projects yet", systemImage: "briefcase", description: Text("Your projects will appear here when available."))
                }
            }
            .navigationTitle("Dashboard")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { NavigationLink { NativeNotifications() } label: { Label("Notifications", systemImage: "bell") } } }
            .listRowSeparator(.hidden)
            .scrollContentBackground(.hidden)
            .background(NativePalette.canvas)
            .refreshable { await session.refresh() }
            .toolbar {
                if session.workspace?.user.role == "customer" {
                    ToolbarItem(placement: .topBarLeading) { NavigationLink { ProfessionalsView() } label: { Label("Find pros", systemImage: "person.2") } }
                    ToolbarItem(placement: .topBarTrailing) { NavigationLink { PostProjectView() } label: { Label("Post project", systemImage: "plus") } }
                }
            }
        }
    }
    @ViewBuilder private var dashboardMetrics: some View {
        NativeMetric(value: (session.workspace?.projects ?? []).filter(\.isActive).count, title: "Active projects", icon: "briefcase")
        NativeMetric(value: session.discussions.reduce(0) { $0 + $1.unread_count }, title: "Unread messages", icon: "bubble.left.and.bubble.right")
    }
    @ViewBuilder private func projectSection(_ title: String, items: [Project]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items) { project in
                    NavigationLink {
                        ProjectDetailView(project: project)
                    } label: {
                        HStack(spacing: 12) {
                            if let photo = session.workspace?.uploads.first(where: { $0.projectId == project.id && $0.status == "ready" && $0.contentType.hasPrefix("image/") }) {
                                ProjectPhotoView(file: photo).frame(width: 76, height: 76).clipped().clipShape(RoundedRectangle(cornerRadius: 12))
                            } else {
                                Image(systemName: "briefcase.fill").foregroundStyle(.blue).frame(width: 76, height: 76).background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                            }
                            VStack(alignment: .leading, spacing: 5) {
                                Text(project.title).font(.headline).lineLimit(2)
                                Text(project.category + " · " + project.zip).font(.subheadline).foregroundStyle(.secondary)
                                NativeBadge(title: project.statusLabel)
                            }.padding(.vertical, 6)
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color(.secondarySystemGroupedBackground)))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.blue.opacity(0.15)))
                    }
                }
            }
        }
    }
}

struct ProjectDetailView: View {
    @EnvironmentObject private var session: SessionStore
    let project: Project
    private var current: Project { ((session.workspace?.projects ?? []) + (session.workspace?.leads ?? [])).first(where: { $0.id == project.id }) ?? project }
    var body: some View {
        AplimeList {
            Section {
                NativeHero(title: current.title, subtitle: current.description, icon: "briefcase.fill")
                NativeBadge(title: current.statusLabel)
            }
            Section {
                NavigationLink("Project details, photos and activity", destination: NativeProjectOverview(project: current))
                NativeProjectContactView(project: current)
                NativeProjectCommunication(project: current)
            }
            ProjectManagement(project: current)
            NativeEstimates(project: current)
            if current.status == "completed" {
                Section("Review") {
                    if current.customerId == session.workspace?.user.id && !(session.workspace?.reviews ?? []).contains(where: { $0.projectId == current.id }) {
                        NavigationLink("Review this completed project", destination: NativeReviewEditor(project: current))
                    } else { NavigationLink("View reviews", destination: NativeReviewsView(proID: nil)) }
                }
            }
            Section("Professionals for this project") {
                ForEach((session.workspace?.profiles ?? []).filter { pro in
                    pro.id == current.proId || pro.matchedProjectIds?.contains(current.id) == true ||
                    (session.workspace?.quotes ?? []).contains(where: { $0.projectId == current.id && $0.proId == pro.id })
                }) { pro in
                    NavigationLink { ProfessionalDetail(pro: pro) } label: { ProfessionalRow(pro: pro) }
                }
            }
        }
        .navigationTitle("Project").navigationBarTitleDisplayMode(.inline).nativeErrors().refreshable { await session.refresh() }
    }
}

struct ProjectPhotoView: View {
    @EnvironmentObject private var session: SessionStore
    let file: ProjectFile
    var expandable = false
    @State private var expanded = false
    @State private var url: URL?
    @State private var error: String?
    @State private var attempt = 0
    var body: some View {
        VStack(alignment: .leading) {
            if let url {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        if expandable { Button { expanded = true } label: { image.resizable().scaledToFit().frame(maxHeight: 280) }.buttonStyle(.plain).accessibilityLabel("View " + file.name) }
                        else { image.resizable().scaledToFit().frame(maxHeight: 280).accessibilityLabel(file.name) }
                    }
                    else if phase.error != nil { Button("Reload photo") { attempt += 1 } }
                    else { ProgressView() }
                }
            } else if let error {
                Text(error).font(.footnote)
                Button("Reload photo") { attempt += 1 }
            }
            else { ProgressView("Loading photo…") }
        }.sheet(isPresented: $expanded) {
            NavigationStack {
                Group { if let url { NativeImageViewer(url: url) } }
                    .navigationTitle("Project photo").toolbar { Button("Close") { expanded = false } }
            }.environmentObject(session)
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
            AplimeList {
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
                    ContentUnavailableView("No conversations yet", systemImage: "bubble.left.and.bubble.right", description: Text("Open a professional's profile and choose a project to start a conversation."))
                }
            }
            .listStyle(.plain).searchable(text: $search)
            .navigationTitle("Messages")
            .refreshable { await session.refresh() }
        }
    }
}

struct ProfileView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var confirmSignOut = false
    var body: some View {
        NavigationStack {
            AplimeList {
                Section {
                    NativeHero(title: session.workspace?.user.name ?? "Account", subtitle: session.workspace?.user.email ?? "", icon: "person.crop.circle.fill")
                    NativeBadge(title: session.workspace?.user.role == "pro" ? "Professional account" : "Customer account")
                }
                Section("Notifications") {
                    NavigationLink("Notifications", destination: NativeNotifications())
                    Button { Task { await session.enableNotifications() } } label: { Label("Enable push notifications", systemImage: "bell.badge") }.disabled(session.busy)
                }
                Section("Your account") {
                    NavigationLink { NativeSettingsView() } label: { Label("Settings", systemImage: "gearshape") }
                    if session.workspace?.user.role == "pro" {
                        NavigationLink { NativeBusinessView() } label: { Label("My business", systemImage: "building.2") }
                        NavigationLink("Estimate history", destination: NativeEstimateHistory())
                        NavigationLink("Reviews", destination: NativeReviewsView(proID: nil))
                        NavigationLink { NativeSubscriptionView() } label: { Label("Subscription", systemImage: "creditcard") }
                    } else { NavigationLink { ProfessionalsView(savedOnly: true) } label: { Label("Saved pros", systemImage: "heart") } }
                    NavigationLink("Feedback", destination: NativeFeedback())
                    NavigationLink { NativeSupportView() } label: { Label("Help & support", systemImage: "questionmark.circle") }
                }
                Section {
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
