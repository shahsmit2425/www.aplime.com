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
                Section { NativeHero(title: "Welcome to Aplime", subtitle: "Your home projects, trusted local professionals, and conversations — together.") }
                Section {
                    TextField("Email", text: $email).textContentType(.username).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("Password", text: $password).textContentType(.password)
                }
                Section {
                    Button("Sign in") { Task { await session.signIn(email: email, password: password) } }
                        .buttonStyle(NativePrimaryButton()).disabled(email.isEmpty || password.isEmpty || session.busy)
                }.nativeBareRow()
                Section {
                    Button("Continue with Google") { Task { await session.googleSignIn() } }.disabled(session.busy)
                    Button("Forgot password?") { Task { await session.resetPassword(email: email) } }.disabled(email.isEmpty || session.busy)
                } footer: {
                    Text("Enter your email above to reset your password.")
                }
                Section {
                    NavigationLink("Create an account") { NativeRegistrationView() }
                    if allowProjectStart { NavigationLink("Start a project — sign in before publishing", destination: PostProjectView()) }
                    NavigationLink("Send feedback", destination: NativeFeedback())
                } footer: {
                    if session.api.config.environment != "production" {
                        Text(session.api.config.environment.capitalized + " environment")
                    }
                }
                if session.busy { ProgressView() }
            }
            .navigationTitle("Sign in").navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct VerificationView: View {
    @EnvironmentObject private var session: SessionStore
    var body: some View {
        NavigationStack {
            AplimeForm {
                Section { NativeHero(title: "Check your inbox", subtitle: "Verify your email to access your projects and messages.") }
                Section {
                    Button("I've verified my email") { Task { await session.checkVerification() } }.buttonStyle(NativePrimaryButton())
                }.nativeBareRow().disabled(session.busy)
                Section {
                    Button("Send verification email") {
                        Task { await session.perform {
                            try await Auth.auth().currentUser?.sendEmailVerification()
                            session.notice = "Check your inbox for your verification email."
                        } }
                    }
                    Button("Sign out") { Task { await session.signOut() } }
                }.disabled(session.busy)
                Section { NavigationLink("Send feedback", destination: NativeFeedback()) }
            }.navigationTitle("Verify email").navigationBarTitleDisplayMode(.inline)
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
                Section {
                    TextField("Your name", text: $name).textContentType(.name)
                    Picker("Account type", selection: $role) {
                        Text("Customer").tag("customer")
                        Text("Professional").tag("pro")
                    }
                } footer: {
                    Text("Professionals must complete their business profile and approval steps before responding to projects.")
                }
                Section {
                    Button("Create account") { Task { await session.completeAccount(name: name.trimmingCharacters(in: .whitespacesAndNewlines), role: role) } }
                        .buttonStyle(NativePrimaryButton())
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name.count > 80 || session.busy)
                }.nativeBareRow()
                Section {
                    Button("Sign out") { Task { await session.signOut() } }
                    NavigationLink("Send feedback", destination: NativeFeedback())
                }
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
                Section {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) { dashboardMetrics }
                        VStack(spacing: 12) { dashboardMetrics }
                    }
                } footer: {
                    if session.api.config.environment != "production" {
                        Text(session.api.config.environment.capitalized + " environment").padding(.horizontal, 4).padding(.top, 8)
                    }
                }.nativeBareRow()
                Picker("Project status", selection: $status) {
                    Text("All statuses").tag("all")
                    ForEach(["requested", "quoted", "booked", "in_progress", "paused", "completed", "cancelled", "disputed"], id: \.self) {
                        Text($0.replacingOccurrences(of: "_", with: " ").capitalized).tag($0)
                    }
                }
                projectSection("Active projects", items: projects.filter(\.isActive))
                if session.workspace?.user.role == "pro" {
                    Section {
                        NavigationLink { NativeBusinessView() } label: { NativeRowLabel("My business setup", icon: "building.2") }
                        NavigationLink { NativeSubscriptionView() } label: { NativeRowLabel("Subscription", icon: "creditcard") }
                    }
                    projectSection("Available projects", items: (session.workspace?.leads ?? []).filter { status == "all" || $0.status == status })
                }
                projectSection("Past projects", items: projects.filter { !$0.isActive })
                if projects.isEmpty && (session.workspace?.leads.isEmpty ?? true) {
                    ContentUnavailableView("No projects yet", systemImage: "briefcase", description: Text("Your projects will appear here when available."))
                }
            }
            .navigationTitle("Dashboard")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { NavigationLink { NativeNotifications() } label: { Label("Notifications", systemImage: "bell") } } }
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
                            Group {
                                if let photo = session.workspace?.uploads.first(where: { $0.projectId == project.id && $0.status == "ready" && $0.contentType.hasPrefix("image/") }) {
                                    ProjectPhotoView(file: photo, thumbnail: true)
                                } else {
                                    Image(systemName: "briefcase").foregroundStyle(NativePalette.blue)
                                }
                            }
                            .frame(width: 56, height: 56).background(NativePalette.blue.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 8))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(project.title).font(.headline).foregroundStyle(NativePalette.ink).lineLimit(2)
                                Text(project.category + " · " + project.zip).font(.subheadline).foregroundStyle(.secondary)
                                NativeBadge(title: project.statusLabel, status: project.status)
                            }
                        }.padding(.vertical, 2)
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
            Section { NativeHero(title: current.title, subtitle: current.description, status: current.status, statusLabel: current.statusLabel) }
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
    var thumbnail = false
    @State private var expanded = false
    @State private var url: URL?
    @State private var error: String?
    @State private var attempt = 0
    var body: some View {
        VStack(alignment: .leading) {
            if let url {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        if thumbnail { image.resizable().scaledToFill().accessibilityLabel(file.name) }
                        else if expandable { Button { expanded = true } label: { image.resizable().scaledToFit().frame(maxHeight: 280) }.buttonStyle(.plain).accessibilityLabel("View " + file.name) }
                        else { image.resizable().scaledToFit().frame(maxHeight: 280).accessibilityLabel(file.name) }
                    }
                    else if phase.error != nil { if thumbnail { Image(systemName: "photo").foregroundStyle(.secondary) } else { Button("Reload photo") { attempt += 1 } } }
                    else { ProgressView() }
                }
            } else if thumbnail {
                if error != nil { Image(systemName: "photo").foregroundStyle(.secondary) } else { ProgressView() }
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
                            NativeAvatar(name: thread.name(for: session.workspace?.user.role ?? "customer"))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(thread.name(for: session.workspace?.user.role ?? "customer")).font(.headline).foregroundStyle(NativePalette.ink)
                                Text(thread.messages.last?.body ?? thread.title).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                            }
                            Spacer(minLength: 8)
                            if thread.unread_count > 0 { Text("\(thread.unread_count)").font(.caption.bold()).monospacedDigit().padding(.horizontal, 7).padding(.vertical, 3).frame(minWidth: 22).background(NativePalette.blue, in: Capsule()).foregroundStyle(.white).accessibilityLabel("\(thread.unread_count) unread") }
                        }.padding(.vertical, 2)
                    }
                }
                if session.discussions.isEmpty {
                    ContentUnavailableView("No conversations yet", systemImage: "bubble.left.and.bubble.right", description: Text("Open a professional's profile and choose a project to start a conversation."))
                }
            }
            .searchable(text: $search)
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
                    HStack(spacing: 14) {
                        NativeAvatar(name: session.workspace?.user.name ?? "", size: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.workspace?.user.name ?? "Account").font(.title3.weight(.semibold)).foregroundStyle(NativePalette.ink)
                            Text(session.workspace?.user.email ?? "").font(.subheadline).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            Text(session.workspace?.user.role == "pro" ? "Professional account" : "Customer account").font(.caption).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical, 4).accessibilityElement(children: .combine)
                }
                Section("Notifications") {
                    NavigationLink { NativeNotifications() } label: { NativeRowLabel("Notifications", icon: "bell") }
                    Button { Task { await session.enableNotifications() } } label: { NativeRowLabel("Enable push notifications", icon: "bell.badge") }.disabled(session.busy)
                }
                Section("Your account") {
                    NavigationLink { NativeSettingsView() } label: { NativeRowLabel("Settings", icon: "gearshape") }
                    if session.workspace?.user.role == "pro" {
                        NavigationLink { NativeBusinessView() } label: { NativeRowLabel("My business", icon: "building.2") }
                        NavigationLink { NativeEstimateHistory() } label: { NativeRowLabel("Estimate history", icon: "doc.text") }
                        NavigationLink { NativeReviewsView(proID: nil) } label: { NativeRowLabel("Reviews", icon: "star") }
                        NavigationLink { NativeSubscriptionView() } label: { NativeRowLabel("Subscription", icon: "creditcard") }
                    } else { NavigationLink { ProfessionalsView(savedOnly: true) } label: { NativeRowLabel("Saved pros", icon: "heart") } }
                    NavigationLink { NativeFeedback() } label: { NativeRowLabel("Feedback", icon: "text.bubble") }
                    NavigationLink { NativeSupportView() } label: { NativeRowLabel("Help & support", icon: "questionmark.circle") }
                }
                Section {
                    Button("Sign out", role: .destructive) { confirmSignOut = true }.disabled(session.busy)
                } footer: {
                    Text("SwiftUI · Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—") · Build \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—")")
                }
            }.navigationTitle("Account")
            .confirmationDialog("Sign out of Aplime?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) { Task { await session.signOut() } }
            }
        }
    }
}
