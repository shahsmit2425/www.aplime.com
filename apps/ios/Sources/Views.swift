import SwiftUI
import FirebaseAuth

struct SignInView: View {
    var allowProjectStart = true
    @EnvironmentObject private var session: SessionStore
    @State private var email = ""
    @State private var password = ""
    var body: some View {
        NavigationStack {
            NativeAuthScreen(title: "Welcome back", subtitle: "Sign in to your home projects, trusted local professionals, and conversations.") {
                NativeField(label: "Email address") {
                    TextField("", text: $email).textContentType(.username).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityLabel("Email address")
                }
                NativePasswordField(label: "Password", text: $password)
                HStack {
                    Spacer()
                    Button("Forgot password?") {
                        if email.isEmpty { session.notice = "Enter your email address, then choose Forgot password." }
                        else { Task { await session.resetPassword(email: email) } }
                    }.font(.subheadline.weight(.semibold)).disabled(session.busy)
                }
                Button("Sign in") { Task { await session.signIn(email: email, password: password) } }
                    .buttonStyle(NativePrimaryButton()).disabled(email.isEmpty || password.isEmpty || session.busy)
                HStack(spacing: 12) {
                    Rectangle().fill(NativePalette.border).frame(height: 1)
                    Text("or").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Rectangle().fill(NativePalette.border).frame(height: 1)
                }.accessibilityHidden(true)
                Button("Continue with Google") { Task { await session.googleSignIn() } }
                    .buttonStyle(NativeSecondaryButton()).disabled(session.busy)
                if session.busy { ProgressView().frame(maxWidth: .infinity) }
                HStack(spacing: 4) {
                    Text("New to Aplime?").foregroundStyle(.secondary)
                    NavigationLink("Create an account") { NativeRegistrationView() }.fontWeight(.semibold)
                }.font(.subheadline).frame(maxWidth: .infinity).padding(.top, 4)
                if allowProjectStart {
                    NavigationLink { PostProjectView() } label: {
                        HStack(spacing: 12) {
                            NativeIconTile(icon: "square.and.pencil", size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Start a project").font(.headline).foregroundStyle(NativePalette.ink)
                                Text("Describe the job now and sign in before publishing.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        }.nativeCard()
                    }.buttonStyle(.plain)
                }
                NavigationLink("Send feedback") { NativeFeedback() }.font(.subheadline).frame(maxWidth: .infinity)
                if session.api.config.environment != "production" {
                    Text(session.api.config.environment.capitalized + " environment").font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Sign in").toolbar(.hidden, for: .navigationBar)
        }
    }
}

struct VerificationView: View {
    @EnvironmentObject private var session: SessionStore
    var body: some View {
        NavigationStack {
            NativeAuthScreen(title: "Check your inbox", subtitle: "Verify your email to access your projects and messages.") {
                Button("I've verified my email") { Task { await session.checkVerification() } }.buttonStyle(NativePrimaryButton())
                Button("Send verification email") {
                    Task { await session.perform {
                        try await Auth.auth().currentUser?.sendEmailVerification()
                        session.notice = "Check your inbox for your verification email."
                    } }
                }.buttonStyle(NativeSecondaryButton())
                Button("Sign out") { Task { await session.signOut() } }.font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(.top, 4)
                NavigationLink("Send feedback") { NativeFeedback() }.font(.subheadline).frame(maxWidth: .infinity)
            }
            .disabled(session.busy)
            .navigationTitle("Verify email").toolbar(.hidden, for: .navigationBar)
        }
    }
}

struct AccountSetupView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var name = ""
    @State private var role = "customer"
    var body: some View {
        NavigationStack {
            NativeAuthScreen(title: "Finish your account", subtitle: "Tell us your name and how you will use Aplime.") {
                NativeField(label: "Your name") {
                    TextField("", text: $name).textContentType(.name).accessibilityLabel("Your name")
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Account type").font(.subheadline.weight(.semibold)).foregroundStyle(NativePalette.ink)
                    Picker("Account type", selection: $role) {
                        Text("Customer").tag("customer")
                        Text("Professional").tag("pro")
                    }.pickerStyle(.segmented)
                    Text("Professionals must complete their business profile and approval steps before responding to projects.").font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Button("Create account") { Task { await session.completeAccount(name: name.trimmingCharacters(in: .whitespacesAndNewlines), role: role) } }
                    .buttonStyle(NativePrimaryButton())
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name.count > 80 || session.busy)
                Button("Sign out") { Task { await session.signOut() } }.font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(.top, 4)
                NavigationLink("Send feedback") { NativeFeedback() }.font(.subheadline).frame(maxWidth: .infinity)
            }
            .navigationTitle("Your account").toolbar(.hidden, for: .navigationBar)
        }
    }
}

struct MainTabs: View {
    var body: some View {
        TabView {
            ProjectsView().tabItem { Label("Home", systemImage: "house") }
            NativeScheduleView().tabItem { Label("Schedule", systemImage: "calendar") }
            ChatsView().tabItem { Label("Messages", systemImage: "bubble.left.and.bubble.right") }
            ProfileView().tabItem { Label("Account", systemImage: "person.crop.circle") }
        }.tint(NativePalette.blue).toolbarBackground(.visible, for: .tabBar)
    }
}

struct NativeService: Identifiable {
    let category: String
    let title: String
    var id: String { category }
    var slug: String { category.lowercased().replacingOccurrences(of: " ", with: "-") }
    static func icon(_ category: String) -> String {
        switch category {
        case "Handyman": return "wrench.and.screwdriver"
        case "Cleaning": return "sparkles"
        case "Plumbing": return "drop"
        case "Electrical": return "bolt"
        case "Painting": return "paintbrush"
        case "Landscaping": return "leaf"
        case "Junk Removal": return "trash"
        case "HVAC": return "fan"
        case "Roofing": return "house"
        case "Tree Services": return "tree"
        case "Appliance Repair": return "washer"
        case "Pest Control": return "ant"
        default: return "hammer"
        }
    }
    static let all = [
        NativeService(category: "Handyman", title: "Handyman"), NativeService(category: "Cleaning", title: "Cleaning"),
        NativeService(category: "Plumbing", title: "Plumbing"), NativeService(category: "Electrical", title: "Electrical"),
        NativeService(category: "Painting", title: "Painting"), NativeService(category: "Landscaping", title: "Landscaping"),
        NativeService(category: "Junk Removal", title: "Junk removal"), NativeService(category: "HVAC", title: "Heating & cooling"),
        NativeService(category: "Roofing", title: "Roofing"), NativeService(category: "Tree Services", title: "Tree services"),
        NativeService(category: "Appliance Repair", title: "Appliance repair"), NativeService(category: "Pest Control", title: "Pest control"),
    ]
}

/// Service photo card using the same images as the website's service grid.
struct NativeServiceCard: View {
    @EnvironmentObject private var session: SessionStore
    let service: NativeService
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AsyncImage(url: session.api.config.siteURL.appendingPathComponent("services").appendingPathComponent(service.slug + ".webp")) { phase in
                if let image = phase.image { image.resizable().scaledToFill() }
                else { Image(systemName: "wrench.and.screwdriver").foregroundStyle(NativePalette.blue.opacity(0.6)) }
            }
            .frame(width: 148, height: 96).background(NativePalette.blue.opacity(0.08)).clipped().accessibilityHidden(true)
            Text(service.title).font(.subheadline.weight(.semibold)).foregroundStyle(NativePalette.ink).lineLimit(1)
                .padding(.horizontal, 12).padding(.vertical, 10)
        }
        .frame(width: 148, alignment: .leading)
        .background(NativePalette.surface).clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(NativePalette.border))
        .shadow(color: NativePalette.blue.opacity(0.07), radius: 10, x: 0, y: 4)
    }
}

struct NativeProjectRow: View {
    let project: Project
    var body: some View {
        HStack(spacing: 12) {
            NativeIconTile(icon: NativeService.icon(project.category), size: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(project.title).font(.headline).foregroundStyle(NativePalette.ink).lineLimit(1)
                Text(project.category + " · " + project.zip).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            NativeBadge(title: project.statusLabel, status: project.status).fixedSize()
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }.padding(.vertical, 12).contentShape(Rectangle())
    }
}

/// One card listing projects separated by hairlines.
struct NativeProjectGroup: View {
    let projects: [Project]
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(projects.enumerated()), id: \.element.id) { item in
                if item.offset > 0 { Divider().padding(.leading, 56) }
                NavigationLink { ProjectDetailView(project: item.element) } label: { NativeProjectRow(project: item.element) }.buttonStyle(.plain)
            }
        }.padding(.horizontal, 14).nativeCard(padding: 0)
    }
}

struct NativeProjectList: View {
    @EnvironmentObject private var session: SessionStore
    @State private var scope: String
    init(scope: String = "active") { _scope = State(initialValue: scope) }
    private var items: [Project] {
        let projects = session.workspace?.projects ?? []
        switch scope {
        case "past": return projects.filter { !$0.isActive }
        case "available": return session.workspace?.leads ?? []
        default: return projects.filter(\.isActive)
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Projects", selection: $scope) {
                    Text("Active").tag("active")
                    if session.workspace?.user.role == "pro" { Text("Available").tag("available") }
                    Text("Past").tag("past")
                }.pickerStyle(.segmented)
                if items.isEmpty {
                    ContentUnavailableView("No projects here", systemImage: "briefcase", description: Text("Projects appear here when available."))
                        .frame(maxWidth: .infinity).padding(.top, 40)
                } else { NativeProjectGroup(projects: items) }
            }.padding(16)
        }
        .background(NativePalette.canvas).tint(NativePalette.blue)
        .navigationTitle("Projects").navigationBarTitleDisplayMode(.inline).refreshable { await session.refresh() }
    }
}

struct ProjectsView: View {
    @EnvironmentObject private var session: SessionStore
    private var role: String { session.workspace?.user.role ?? "customer" }
    private var active: [Project] { (session.workspace?.projects ?? []).filter(\.isActive) }
    private var leads: [Project] { session.workspace?.leads ?? [] }
    private var hasUnreadNotices: Bool { (session.workspace?.notices ?? []).contains { !$0.read } }
    private var firstName: String { (session.workspace?.user.name ?? "").split(separator: " ").first.map(String.init) ?? "" }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    if role == "customer" { customerHero; quickActions; services } else if role == "pro" { professionalBanner; quickActions }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) { dashboardMetrics }
                        VStack(spacing: 12) { dashboardMetrics }
                    }
                    if role == "pro" && !leads.isEmpty { projectList("Available projects", items: leads, scope: "available") }
                    projectList("Your projects", items: active, scope: "active")
                    if session.api.config.environment != "production" {
                        Text(session.api.config.environment.capitalized + " environment").font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
            }
            .background(NativePalette.canvas).tint(NativePalette.blue)
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await session.refresh() }
        }
    }
    private var header: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                AplimeWordmark()
                Spacer(minLength: 8)
                NavigationLink { NativeNotifications() } label: {
                    Image(systemName: "bell").font(.headline).foregroundStyle(NativePalette.ink)
                        .frame(width: 46, height: 46).background(NativePalette.surface, in: Circle()).overlay(Circle().stroke(NativePalette.border))
                        .overlay(alignment: .topTrailing) {
                            if hasUnreadNotices { Circle().fill(Color.red).frame(width: 11, height: 11).offset(x: -1, y: 1) }
                        }
                }.buttonStyle(.plain).accessibilityLabel(hasUnreadNotices ? "Notifications, unread" : "Notifications")
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(firstName.isEmpty ? "Welcome" : "Hi, " + firstName).font(.largeTitle.weight(.bold)).foregroundStyle(NativePalette.ink)
                    .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text(role == "pro" ? "Manage your business and projects." : "Find the right help for your home projects.").foregroundStyle(.secondary)
            }
        }
    }
    private var customerHero: some View {
        VStack(spacing: 14) {
            Color.clear.frame(maxWidth: .infinity).frame(height: 180)
                .overlay {
                    AsyncImage(url: session.api.config.siteURL.appendingPathComponent("services").appendingPathComponent("handyman.webp")) { phase in
                        if let image = phase.image { image.resizable().scaledToFill() } else { NativeBrandBackground() }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)).accessibilityHidden(true)
            NavigationLink { PostProjectView() } label: { Label("Post a project", systemImage: "plus") }.buttonStyle(NativePrimaryButton())
        }
    }
    private func quick(_ title: String, _ icon: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.title3).foregroundStyle(NativePalette.blue).frame(height: 26)
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(NativePalette.ink).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 14).padding(.horizontal, 4)
        .background(NativePalette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(NativePalette.border))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    private var quickActions: some View {
        HStack(spacing: 10) {
            if role == "pro" {
                NavigationLink { NativeBusinessView() } label: { quick("Business", "building.2") }
                NavigationLink { NativeEstimateHistory() } label: { quick("Estimates", "doc.text") }
                NavigationLink { NativeReviewsView(proID: nil) } label: { quick("Reviews", "star") }
                NavigationLink { NativeSubscriptionView() } label: { quick("Plan", "creditcard") }
            } else {
                NavigationLink { ProfessionalsView() } label: { quick("Find pros", "magnifyingglass") }
                NavigationLink { ProfessionalsView(savedOnly: true) } label: { quick("Saved", "heart") }
                NavigationLink { NativeSupportView() } label: { quick("Help", "questionmark.circle") }
            }
        }.buttonStyle(.plain)
    }
    private func banner(title: String, text: String, action: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title2.weight(.bold)).foregroundStyle(Color.white).fixedSize(horizontal: false, vertical: true)
            Text(text).font(.subheadline).foregroundStyle(Color.white.opacity(0.82)).fixedSize(horizontal: false, vertical: true)
            Text(action).font(.subheadline.weight(.semibold)).foregroundStyle(NativePalette.navy)
                .padding(.horizontal, 16).frame(minHeight: 44)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 12)).padding(.top, 4)
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        .background(NativeBrandBackground()).clipShape(RoundedRectangle(cornerRadius: 20))
        .contentShape(RoundedRectangle(cornerRadius: 20))
    }
    private var professionalBanner: some View {
        NavigationLink { NativeBusinessView() } label: {
            banner(title: "Your business on Aplime", text: "Keep your services, availability, and portfolio ready for your next customer.", action: "Open business setup")
        }.buttonStyle(.plain)
    }
    private var services: some View {
        VStack(alignment: .leading, spacing: 12) {
            NativeHeading("Explore services")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(NativeService.all) { service in
                        NavigationLink { PostProjectView(initialCategory: service.category) } label: { NativeServiceCard(service: service) }
                            .buttonStyle(.plain).accessibilityLabel("Post a " + service.title + " project")
                    }
                }
            }.scrollClipDisabled()
        }
    }
    @ViewBuilder private var dashboardMetrics: some View {
        NativeMetric(value: (session.workspace?.projects ?? []).filter(\.isActive).count, title: "Active projects", icon: "briefcase")
        NativeMetric(value: session.discussions.reduce(0) { $0 + $1.unread_count }, title: "Unread messages", icon: "bubble.left.and.bubble.right")
    }
    private func projectList(_ title: String, items: [Project], scope: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                NativeHeading(title)
                Spacer(minLength: 8)
                NavigationLink { NativeProjectList(scope: scope) } label: {
                    HStack(spacing: 4) { Text("View all"); Image(systemName: "arrow.right") }.font(.subheadline.weight(.semibold))
                }
            }
            if items.isEmpty {
                Text(role == "pro" ? "Projects you are working on appear here." : "Post a project to get started. Your active projects appear here.")
                    .font(.subheadline).foregroundStyle(.secondary).nativeCard()
            } else { NativeProjectGroup(projects: Array(items.prefix(5))) }
        }
    }
}

struct ProjectDetailView: View {
    @EnvironmentObject private var session: SessionStore
    let project: Project
    private var current: Project { ((session.workspace?.projects ?? []) + (session.workspace?.leads ?? [])).first(where: { $0.id == project.id }) ?? project }
    @StateObject private var contact = NativeProjectContactModel()
    @State private var thread: Discussion?
    @State private var estimating = false
    private var professionals: [Professional] {
        (session.workspace?.profiles ?? []).filter { pro in
            pro.id == current.proId || pro.matchedProjectIds?.contains(current.id) == true ||
            (session.workspace?.quotes ?? []).contains(where: { $0.projectId == current.id && $0.proId == pro.id })
        }
    }
    private var photos: [ProjectFile] {
        (session.workspace?.uploads ?? []).filter { $0.projectId == current.id && $0.status == "ready" && $0.contentType.hasPrefix("image/") }
    }
    private var hasOwnEstimate: Bool {
        (session.workspace?.quotes ?? []).contains { $0.projectId == current.id && $0.proId == session.workspace?.user.id }
    }
    private var timing: String {
        ["urgent": "Urgent", "this_week": "This week", "this_month": "This month", "flexible": "Flexible"][current.urgency]
            ?? current.urgency.replacingOccurrences(of: "_", with: " ").capitalized
    }
    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            NativeBadge(title: current.statusLabel, status: current.status)
            Text(current.title).font(.title.weight(.bold)).foregroundStyle(NativePalette.ink)
                .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if !current.description.isEmpty { Text(current.description).foregroundStyle(.secondary).lineLimit(4) }
            NativeFlow {
                NativeFact(current.category, icon: NativeService.icon(current.category))
                NativeFact(current.zip, icon: "mappin.and.ellipse")
                NativeFact(timing, icon: "clock")
                NativeFact(current.propertyType.capitalized, icon: "building.2")
                if let scheduled = current.scheduledAt { NativeFact(nativeDate(scheduled), icon: "calendar") }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 4)
        .nativeBareRow()
    }
    var body: some View {
        AplimeList {
            Section { header }
            if !photos.isEmpty {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(photos) { photo in
                                ProjectPhotoView(file: photo, thumbnail: true)
                                    .frame(width: 132, height: 132).background(NativePalette.blue.opacity(0.08))
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                        }.padding(.horizontal, 20)
                    }.nativeBareRow()
                }
            }
            if current.allowedActions?.contains("quote") == true {
                Section { Button(hasOwnEstimate ? "Revise your estimate" : "Send an estimate") { estimating = true }.nativePrimaryAction() }
            }
            Section {
                NavigationLink { NativeProjectOverview(project: current) } label: { NativeRowLabel("Details, photos and activity", icon: "doc.text.magnifyingglass") }
                NativeProjectContactView(project: current, model: contact)
                NativeProjectCommunication(project: current, thread: $thread)
            }
            NativeEstimates(project: current)
            ProjectManagement(project: current)
            if current.status == "completed" {
                Section("Review") {
                    if current.customerId == session.workspace?.user.id && !(session.workspace?.reviews ?? []).contains(where: { $0.projectId == current.id }) {
                        NavigationLink { NativeReviewEditor(project: current) } label: { NativeRowLabel("Review this completed project", icon: "star") }
                    } else { NavigationLink { NativeReviewsView(proID: nil) } label: { NativeRowLabel("View reviews", icon: "star.bubble") } }
                }
            }
            if !professionals.isEmpty {
                Section("Professionals for this project") {
                    ForEach(professionals) { pro in
                        NavigationLink { ProfessionalDetail(pro: pro) } label: { ProfessionalRow(pro: pro) }
                    }
                }
            }
        }
        .navigationTitle("Project").navigationBarTitleDisplayMode(.inline).nativeErrors().refreshable { await session.refresh() }
        .navigationDestination(isPresented: $estimating) { NativeQuoteEditor(project: current) }
        .sheet(item: $thread) { value in NavigationStack { ConversationView(thread: value).toolbar { Button("Close") { thread = nil } } }.environmentObject(session) }
        .task { await contact.load(current, session: session) }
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
    @State private var unreadOnly = false
    private var role: String { session.workspace?.user.role ?? "customer" }
    private var threads: [Discussion] {
        session.discussions.filter { thread in
            (!unreadOnly || thread.unread_count > 0) &&
            (search.isEmpty || (thread.name(for: role) + " " + thread.title).localizedCaseInsensitiveContains(search))
        }
    }
    private func logo(_ thread: Discussion) -> String? {
        guard role != "pro", let id = thread.pro_id else { return nil }
        return session.workspace?.profiles?.first(where: { $0.id == id })?.images?.first(where: { $0.slot == "logo" })?.url
    }
    var body: some View {
        NavigationStack {
            AplimeList {
                Section {
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Messages").font(.largeTitle.weight(.bold)).foregroundStyle(NativePalette.ink).accessibilityAddTraits(.isHeader)
                            Text(role == "pro" ? "Chat with customers about their projects." : "Chat with professionals about your projects.").foregroundStyle(.secondary)
                        }
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                            TextField("Search conversations", text: $search).autocorrectionDisabled()
                        }
                        .padding(.horizontal, 14).frame(minHeight: 46)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        HStack(spacing: 8) {
                            NativeChip(title: "All", selected: !unreadOnly) { unreadOnly = false }
                            NativeChip(title: "Unread", selected: unreadOnly) { unreadOnly = true }
                        }
                    }
                    // Inset past the grouped row's rounded mask.
                    .padding(.horizontal, 8).padding(.vertical, 14).nativeBareRow()
                }
                Section {
                    ForEach(threads) { thread in
                        NavigationLink {
                            ConversationView(thread: thread)
                        } label: {
                            let name = thread.name(for: role)
                            HStack(alignment: .top, spacing: 12) {
                                if let path = logo(thread) { BusinessPhoto(path: path, size: 52) } else { NativeAvatar(name: name, size: 52) }
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                        Text(name).font(.headline).foregroundStyle(NativePalette.ink).lineLimit(1)
                                        Spacer(minLength: 0)
                                        if let last = thread.messages.last { Text(nativeShortDate(last.created_at)).font(.caption).foregroundStyle(.secondary) }
                                    }
                                    HStack(alignment: .top, spacing: 8) {
                                        Text(thread.messages.last?.body ?? thread.title).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                                        Spacer(minLength: 0)
                                        if thread.unread_count > 0 { Text("\(thread.unread_count)").font(.caption.bold()).monospacedDigit().padding(.horizontal, 7).padding(.vertical, 3).frame(minWidth: 22).background(NativePalette.blue, in: Capsule()).foregroundStyle(.white).accessibilityLabel("\(thread.unread_count) unread") }
                                    }
                                }
                            }.padding(.vertical, 4)
                        }
                    }
                    if threads.isEmpty {
                        if session.discussions.isEmpty {
                            ContentUnavailableView("No conversations yet", systemImage: "bubble.left.and.bubble.right", description: Text("Open a professional's profile and choose a project to start a conversation."))
                        } else {
                            ContentUnavailableView("No matching conversations", systemImage: "magnifyingglass", description: Text("Try another search or show all conversations."))
                        }
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await session.refresh() }
        }
    }
}

struct ProfileView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var confirmSignOut = false
    private var pro: Bool { session.workspace?.user.role == "pro" }
    var body: some View {
        NavigationStack {
            AplimeList {
                Section {
                    NavigationLink { NativeSettingsView() } label: {
                        HStack(spacing: 14) {
                            NativeAvatar(name: session.workspace?.user.name ?? "", size: 64)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(session.workspace?.user.name ?? "Account").font(.title3.weight(.bold)).foregroundStyle(NativePalette.ink)
                                Text(session.workspace?.user.email ?? "").font(.subheadline).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                                Text(pro ? "Professional account" : "Customer account").font(.caption.weight(.semibold)).foregroundStyle(NativePalette.blue)
                                    .padding(.horizontal, 10).padding(.vertical, 4).background(NativePalette.blue.opacity(0.10), in: Capsule())
                            }
                        }.padding(.vertical, 6).accessibilityElement(children: .combine).accessibilityHint("Opens settings")
                    }
                }
                if pro {
                    Section {
                        NavigationLink { NativeSubscriptionView() } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Label("Aplime membership", systemImage: "crown.fill").font(.headline).foregroundStyle(Color.white)
                                Text("View your plan, billing dates and options.").font(.subheadline).foregroundStyle(Color.white.opacity(0.82))
                                if let active = session.workspace?.membershipActive {
                                    Text(active ? "Active" : "Not active").font(.caption.weight(.semibold)).foregroundStyle(Color.white)
                                        .padding(.horizontal, 10).padding(.vertical, 4).background(Color.white.opacity(0.18), in: Capsule())
                                }
                            }.padding(.vertical, 8)
                        }
                    }.listRowBackground(NativeBrandBackground())
                }
                Section {
                    NavigationLink { NativeNotifications() } label: { NativeRowLabel("Notifications", icon: "bell", detail: "Updates about projects, messages and calls") }
                    Button { Task { await session.enableNotifications() } } label: { NativeRowLabel("Enable push notifications", icon: "bell.badge", action: true) }.disabled(session.busy)
                    NavigationLink { NativeSettingsView() } label: { NativeRowLabel("Settings", icon: "gearshape", detail: "Your name, email alerts and security") }
                    if pro {
                        NavigationLink { NativeBusinessView() } label: { NativeRowLabel("My business", icon: "building.2", detail: "Profile, photos, services and verification") }
                        NavigationLink { NativeEstimateHistory() } label: { NativeRowLabel("Estimate history", icon: "doc.text", detail: "Estimates you have sent") }
                        NavigationLink { NativeReviewsView(proID: nil) } label: { NativeRowLabel("Reviews", icon: "star", detail: "Customer reviews and your replies") }
                    } else { NavigationLink { ProfessionalsView(savedOnly: true) } label: { NativeRowLabel("Saved pros", icon: "heart", detail: "Professionals you saved") } }
                    NavigationLink { NativeSupportView() } label: { NativeRowLabel("Help & support", icon: "questionmark.circle", detail: "Contact support and view your requests") }
                    NavigationLink { NativeFeedback() } label: { NativeRowLabel("Feedback", icon: "text.bubble", detail: "Tell us what to improve") }
                }
                Section {
                    Button(role: .destructive) { confirmSignOut = true } label: { NativeRowLabel("Sign out", icon: "rectangle.portrait.and.arrow.right", tone: NativePalette.danger, action: true) }.disabled(session.busy)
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
