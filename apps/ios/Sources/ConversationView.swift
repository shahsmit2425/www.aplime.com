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
    @State private var noticesAcknowledged = false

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
                                Text(message.created_at.prefix(16).replacingOccurrences(of: "T", with: " ")).font(.caption2).foregroundStyle(.secondary)
                            }
                            .padding(12)
                            .background(mine ? Color.blue.opacity(0.13) : Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
                            .accessibilityElement(children: .combine)
                            if !mine { Spacer(minLength: 40) }
                        }.id(message.id)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }.padding()
            }
            .background(Color(.systemGroupedBackground))
            .onChange(of: scrollRequest) { _, _ in withAnimation { proxy.scrollTo("bottom", anchor: .bottom) } }
        }
        .navigationTitle(thread.name(for: session.workspace?.user.role ?? "customer"))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                if let projects = thread.projects, projects.count > 1 {
                    Picker("Message about project", selection: $selectedProject) {
                        ForEach(projects) { Text($0.title).tag($0.id) }
                    }.disabled(sending)
                } else { Text(thread.title).font(.caption).foregroundStyle(.secondary) }
                if let error {
                    Text(error).font(.footnote).foregroundStyle(.red)
                    Button("Retry loading messages") { Task { await load() } }
                }
                if thread.read_only == true { Text("This conversation is read-only.").font(.footnote) }
                else {
                    HStack(alignment: .bottom) {
                        TextField("Message", text: $text, axis: .vertical).lineLimit(1...5).textFieldStyle(.roundedBorder).disabled(sending)
                        Button { Task { await send() } } label: {
                            if sending { ProgressView() } else { Image(systemName: "arrow.up.circle.fill").font(.title) }
                        }.accessibilityLabel("Send message").disabled(sending || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || text.count > 4000)
                    }
                    if text.count > 4000 { Text("Messages can contain up to 4,000 characters.").font(.caption).foregroundStyle(.red) }
                }
            }.padding().background(.bar)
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
            if !older && !noticesAcknowledged && !thread.unread_notice_ids.isEmpty {
                let _: OKResponse = try await session.api.request("discussions/\(thread.id)/read", method: "POST", body: ["noticeIds": thread.unread_notice_ids])
                noticesAcknowledged = true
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
