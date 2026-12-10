import SwiftUI

struct ConversationView: View {
    @EnvironmentObject private var session: SessionStore
    @Environment(\.scenePhase) private var scenePhase
    let thread: Discussion
    @State private var messages: [ChatMessage] = []
    @State private var hasMore = false
    @State private var loading = false
    @State private var text = ""
    @State private var sending = false
    @State private var pending: (body: String, project: String, key: String)?
    @State private var error: String?
    @State private var scrollRequest = 0
    @State private var selectedProject = ""
    @State private var acknowledged: Set<String> = []
    private var current: Discussion { session.discussions.first { $0.id == thread.id } ?? thread }
    private var canSend: Bool { !sending && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && text.count <= 4000 }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    if hasMore { Button("Load earlier messages") { Task { await load(older: true) } }.disabled(loading) }
                    if messages.isEmpty && !loading { Text("No messages yet").foregroundStyle(.secondary).padding() }
                    ForEach(messages) { message in
                        let mine = message.sender_id == session.workspace?.user.id
                        HStack {
                            if mine { Spacer(minLength: 40) }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(message.body).textSelection(.enabled)
                                Text(nativeDate(message.created_at)).font(.caption2).foregroundStyle(mine ? Color.white.opacity(0.85) : Color.secondary)
                            }
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .foregroundStyle(mine ? Color.white : Color.primary)
                            .background(mine ? NativePalette.blue : NativePalette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(mine ? Color.clear : NativePalette.border))
                            .accessibilityElement(children: .combine)
                            if !mine { Spacer(minLength: 40) }
                        }.id(message.id)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }.padding()
            }
            .background(NativePalette.canvas)
            .onChange(of: scrollRequest) { _, _ in withAnimation { proxy.scrollTo("bottom", anchor: .bottom) } }
        }
        .navigationTitle(thread.name(for: session.workspace?.user.role ?? "customer"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if let proID = thread.pro_id {
                        NavigationLink("Schedule call", destination: NativeCallBooking(projectID: selectedProject.isEmpty ? thread.project_id : selectedProject, proID: proID))
                    }
                    if let project = ((session.workspace?.projects ?? []) + (session.workspace?.leads ?? [])).first(where: { $0.id == (selectedProject.isEmpty ? thread.project_id : selectedProject) }) {
                        NavigationLink("Project details", destination: ProjectDetailView(project: project))
                    }
                    NavigationLink("Report or block account", destination: NativeConversationSafety(thread: thread))
                } label: { Label("Conversation actions", systemImage: "ellipsis.circle") }
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                if let projects = current.projects, projects.count > 1 {
                    Picker("Message about project", selection: $selectedProject) {
                        ForEach(projects) { Text($0.title).tag($0.id) }
                    }.disabled(sending)
                } else { Text(thread.title).font(.caption).foregroundStyle(.secondary) }
                if let error {
                    Text(error).font(.footnote).foregroundStyle(.red)
                    Button("Retry loading messages") { Task { await load() } }
                }
                if current.read_only == true { Text("This conversation is read-only.").font(.footnote) }
                else {
                    HStack(alignment: .bottom, spacing: 10) {
                        TextField("Message", text: $text, axis: .vertical).lineLimit(1...5).disabled(sending)
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .background(NativePalette.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(NativePalette.fieldBorder))
                        Button { Task { await send() } } label: {
                            Group {
                                if sending { ProgressView() }
                                else { Image(systemName: "arrow.up").font(.headline).foregroundStyle(Color.white) }
                            }
                            .frame(width: 42, height: 42)
                            .background(sending ? Color.clear : NativePalette.blue.opacity(canSend ? 1 : 0.35), in: Circle())
                        }.buttonStyle(.plain).accessibilityLabel("Send message").disabled(!canSend)
                    }
                    if text.count > 4000 { Text("Messages can contain up to 4,000 characters.").font(.caption).foregroundStyle(.red) }
                }
            }.padding(.horizontal, 16).padding(.vertical, 10).background(.bar)
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            if selectedProject.isEmpty { selectedProject = thread.project_id }
            await load()
            // Foreground polling only; leaving the screen cancels this task.
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(20)) } catch { return }
                await load()
            }
        }
    }

    private func load(older: Bool = false) async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            var query: [URLQueryItem] = []
            if older, let first = messages.first {
                query = [URLQueryItem(name: "beforeAt", value: first.created_at), URLQueryItem(name: "beforeId", value: first.id)]
            }
            let history: MessageHistory = try await session.api.request("discussions/\(thread.id)/history", query: query)
            let initial = messages.isEmpty
            messages = MessageMerge.merge(messages, history.messages)
            if older || initial { hasMore = history.hasMore }
            if initial { scrollRequest += 1 }
            error = nil
            // Mark only notification IDs actually fetched with the thread, never
            // acknowledge unseen notifications arriving while this screen is open.
            let unread = current.unread_notice_ids.filter { !acknowledged.contains($0) }
            if !older && !unread.isEmpty {
                let _: OKResponse = try await session.api.request("discussions/\(thread.id)/read", method: "POST", body: ["noticeIds": unread])
                acknowledged.formUnion(unread)
            }
        } catch is CancellationError { }
        catch { self.error = error.localizedDescription }
    }

    private func send() async {
        guard !sending else { return }
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty && body.count <= 4000 else { return }
        sending = true
        defer { sending = false }
        let project = selectedProject.isEmpty ? thread.project_id : selectedProject
        if pending?.body != body || pending?.project != project { pending = (body, project, UUID().uuidString) }
        do {
            let _: OKResponse = try await session.api.request("discussions/\(thread.id)/messages", method: "POST", body: ["body": body, "clientKey": pending!.key, "projectId": project])
            text = ""
            pending = nil
            await load()
            scrollRequest += 1
        } catch is CancellationError { }
        catch { self.error = error.localizedDescription }
    }
}

struct NativeConversationSafety: View {
    @EnvironmentObject private var session: SessionStore
    let thread: Discussion
    var body: some View {
        AplimeForm {
            if let id = session.workspace?.user.role == "pro" ? thread.customer_id : thread.pro_id {
                NativeSafetyActions(otherID: id)
            }
        }.navigationTitle("Conversation safety").nativeErrors()
    }
}
