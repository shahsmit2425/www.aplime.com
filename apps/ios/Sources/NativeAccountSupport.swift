import SwiftUI
import FirebaseAuth
import UniformTypeIdentifiers

struct AccountExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct NativeAccountSecurity: View {
    @EnvironmentObject private var session: SessionStore
    @State private var password = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var deleteText = ""
    @State private var action: String?
    @State private var export: AccountExportDocument?
    @State private var exporting = false
    private var usesPassword: Bool { Auth.auth().currentUser?.providerData.contains { $0.providerID == "password" } == true }
    var body: some View {
        AplimeForm {
            Section("Confirm your identity") {
                Text("These actions require a recent sign-in. Confirm with your password or your Google account.")
                if usesPassword { SecureField("Current password", text: $password).textContentType(.password) }
            }
            if usesPassword {
                Section("Change password") {
                    SecureField("New password", text: $newPassword).textContentType(.newPassword)
                    SecureField("Confirm new password", text: $confirmPassword).textContentType(.newPassword)
                    Text("Use at least 12 characters. After changing your password, verify your email again before signing in.").font(.footnote)
                    Button("Change password and sign out") { action = "password" }.disabled(session.busy || newPassword.count < 12 || newPassword != confirmPassword || password.isEmpty)
                }
            }
            Section("Blocked conversations") {
                ForEach(session.workspace?.blocked ?? [], id: \.self) { id in
                    HStack {
                        Text(session.workspace?.profiles?.first(where: { $0.id == id })?.business ?? "Project participant")
                        Spacer()
                        Button("Unblock") { Task { await session.perform {
                            let _: EmptyResponse = try await session.api.request("blocked/" + id, method: "POST", body: ["blocked": false]); await session.refresh()
                        } } }.disabled(session.busy)
                    }
                }
                if session.workspace?.blocked?.isEmpty != false { Text("No blocked conversations.").foregroundStyle(.secondary) }
            }
            Section("Privacy and security") {
                Button("Export my account data") { Task { await session.perform {
                    try await session.reauthenticate(password: password); password = ""
                    let result: JSONValue = try await session.api.request("account/export")
                    export = AccountExportDocument(data: try JSONEncoder().encode(result)); exporting = true
                } } }.disabled(session.busy || (usesPassword && password.isEmpty))
                Button("Sign out all sessions") { action = "sessions" }.disabled(session.busy || (usesPassword && password.isEmpty))
            }
            Section("Delete account") {
                Text("This permanently removes your account according to Aplime's retention policy. Resolve active work and billing obligations first. This action cannot be undone.")
                TextField("Type DELETE", text: $deleteText).textInputAutocapitalization(.characters).autocorrectionDisabled()
                Button("Delete my account", role: .destructive) { action = "delete" }.disabled(session.busy || deleteText != "DELETE" || (usesPassword && password.isEmpty))
            }
        }.navigationTitle("Privacy & security").nativeErrors()
            .confirmationDialog(action == "delete" ? "Permanently delete your account?" : "Confirm this security action?", isPresented: Binding(get: { action != nil }, set: { if !$0 { action = nil } }), titleVisibility: .visible) {
                Button("Confirm", role: .destructive) { guard let action else { return }; Task { await session.perform {
                    try await session.reauthenticate(password: password); password = ""
                    try await session.detachPushBeforeRevocation()
                    if action == "password" {
                        try await Auth.auth().currentUser?.updatePassword(to: newPassword)
                        newPassword = ""; confirmPassword = ""
                        do { let _: EmptyResponse = try await session.api.request("account/password-changed", method: "POST", body: [:]) }
                        catch { throw APIError(status: 0, message: "Your password changed, but session cleanup did not finish. Use your new password with Sign out all sessions.") }
                        session.notice = "Password updated. Open the verification link we emailed you, then sign in with your new password."
                    } else if action == "delete" {
                        let _: EmptyResponse = try await session.api.request("account/delete", method: "POST", body: ["confirm": "DELETE"])
                    } else { let _: EmptyResponse = try await session.api.request("account/revoke-sessions", method: "POST", body: [:]) }
                    self.action = nil; try session.endRevokedSession()
                } } }
            }
            .fileExporter(isPresented: $exporting, document: export, contentType: .json, defaultFilename: "Aplime-account-export") { result in
                export = nil
                if case .failure(let error) = result { session.error = error.localizedDescription }
            }
    }
}

struct NativeSupportConversation: View {
    struct Ticket: Decodable { let subject: String; let body: String; let status: String; let resolution: String?; let unreadNoticeIds: [String]? }
    struct Message: Decodable, Identifiable { let id: String; let body: String; let senderName: String; let senderRole: String; let createdAt: String }
    struct Page: Decodable { let ticket: Ticket; let messages: [Message]; let total: Int }
    @EnvironmentObject private var session: SessionStore
    @Environment(\.scenePhase) private var scenePhase
    let id: String
    @State private var loading = false
    @State private var detail: Page?
    @State private var messages: [Message] = []
    @State private var page = 1
    @State private var text = ""
    @State private var lastBody = ""
    @State private var key = UUID().uuidString
    @State private var error: String?
    var body: some View {
        AplimeList {
            if let detail {
                Section(detail.ticket.subject) { Text(detail.ticket.body); Text(detail.ticket.status.capitalized).foregroundStyle(.blue) }
                if messages.count < detail.total { Button("Load older messages") { Task { await load(more: true) } } }
                ForEach(messages) { message in
                    VStack(alignment: .leading) { Text(message.senderRole == "admin" ? "Aplime support" : message.senderName).font(.caption.bold()); Text(message.body); Text(nativeDate(message.createdAt)).font(.caption).foregroundStyle(.secondary) }
                }
                if let resolution = detail.ticket.resolution { Text(resolution) }
                if detail.ticket.status == "open" {
                    TextField("Reply to support", text: $text, axis: .vertical).lineLimit(2...8)
                    Button("Send reply") { Task { await session.perform {
                        if text != lastBody { key = UUID().uuidString; lastBody = text }
                        let _: EmptyResponse = try await session.api.request("support/conversations/\(id)/messages", method: "POST", body: ["body": text, "clientKey": key])
                        text = ""; key = UUID().uuidString; await load(); await session.refresh()
                    } } }.disabled(session.busy || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || text.count > 4000)
                } else {
                    Button("Reopen conversation") { Task { await session.perform {
                        let _: EmptyResponse = try await session.api.request("support/conversations/\(id)/reopen", method: "POST", body: [:]); await load()
                    } } }.disabled(session.busy)
                }
            }
            if let error { Text(error).foregroundStyle(.red); Button("Retry") { Task { await load() } } }
        }.navigationTitle("Support conversation").nativeErrors().task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await load()
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(20)) } catch { return }
                await load()
            }
        }.refreshable { await load() }
    }
    private func load(more: Bool = false) async {
        guard !loading else { return }; loading = true; defer { loading = false }
        do {
            let next = more ? page + 1 : 1
            let result: Page = try await session.api.request("support/conversations/\(id)", query: [.init(name: "page", value: String(next))])
            detail = result
            if more { page = next }
            var byID = Dictionary(messages.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
            for message in result.messages { byID[message.id] = message }
            messages = byID.values.sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
            let _: EmptyResponse = try await session.api.request("support/conversations/\(id)/read", method: "POST", body: ["noticeIds": result.ticket.unreadNoticeIds ?? []])
            error = nil
        } catch is CancellationError { }
        catch { self.error = error.localizedDescription }
    }
}

struct NativeSafetyActions: View {
    @EnvironmentObject private var session: SessionStore
    let otherID: String
    @State private var confirmBlock = false
    @State private var report = ""
    @State private var reporting = false
    private var blocked: Bool { session.workspace?.blocked?.contains(otherID) == true }
    var body: some View {
        if otherID != session.workspace?.user.id {
            Button(blocked ? "Unblock account" : "Block account", role: .destructive) { confirmBlock = true }
            Button("Report account") { reporting = true }
        }
        Color.clear.frame(height: 0).confirmationDialog(blocked ? "Unblock this account?" : "Block further contact from this account?", isPresented: $confirmBlock, titleVisibility: .visible) {
            Button(blocked ? "Unblock" : "Block", role: .destructive) { Task { await session.perform {
                let _: EmptyResponse = try await session.api.request("blocked/" + otherID, method: "POST", body: ["blocked": !blocked]); await session.refresh()
            } } }
        }.sheet(isPresented: $reporting) { NavigationStack { AplimeForm {
            TextField("Describe what happened", text: $report, axis: .vertical).lineLimit(4...12)
            Button("Send report to support") { Task { await session.perform {
                let _: EmptyResponse = try await session.api.request("support/conversations", method: "POST", body: ["subject": "Report an account", "body": "Account: \(otherID)\n\n" + report])
                reporting = false; report = ""; await session.refresh(); session.notice = "Your report was sent to support."
            } } }.disabled(session.busy || report.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || report.count > 3000)
        }.navigationTitle("Report account").toolbar { Button("Cancel") { reporting = false } }.nativeErrors() }.environmentObject(session) }
    }
}
