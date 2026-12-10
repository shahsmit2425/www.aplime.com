import SwiftUI

struct NativeNotifications: View {
    @EnvironmentObject private var session: SessionStore
    var body: some View {
        AplimeList {
            Section {
                Button { Task { await session.perform {
                    let _: EmptyResponse = try await session.api.request("notifications/read", method: "POST", body: [:]); await session.refresh()
                } } } label: { NativeRowLabel("Mark all as read", icon: "checkmark.circle", action: true) }.disabled(session.busy)
                if let newest = (session.workspace?.notices ?? []).map(\.createdAt).max() {
                    Button { Task { await session.perform {
                        let _: EmptyResponse = try await session.api.request("notifications/clear", method: "POST", body: ["through": newest]); await session.refresh()
                    } } } label: { NativeRowLabel("Clear shown notifications", icon: "tray", action: true) }.disabled(session.busy)
                }
            }
            Section {
                ForEach(session.workspace?.notices ?? []) { notice in
                    NavigationLink { NativeNoticeDestination(notice: notice) } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Circle().fill(notice.read ? Color.clear : NativePalette.blue).frame(width: 8, height: 8).padding(.top, 6).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(notice.title).font(.subheadline.weight(notice.read ? .regular : .semibold)).foregroundStyle(NativePalette.ink)
                                Text(notice.body).font(.subheadline).foregroundStyle(.secondary)
                                Text(nativeDate(notice.createdAt)).font(.caption).foregroundStyle(.secondary)
                            }
                        }.padding(.vertical, 2).accessibilityElement(children: .combine).accessibilityValue(notice.read ? "Read" : "Unread")
                    }
                }
                if (session.workspace?.notices ?? []).isEmpty {
                    ContentUnavailableView("No notifications", systemImage: "bell", description: Text("Updates about your projects, messages and calls appear here."))
                }
            }
        }.navigationTitle("Notifications").nativeErrors().refreshable { await session.refresh() }
    }
}

struct NativeNoticeDestination: View {
    @EnvironmentObject private var session: SessionStore
    let notice: NativeNotice
    var body: some View {
        Group {
            if notice.targetPage == "project", let project = ((session.workspace?.projects ?? []) + (session.workspace?.leads ?? [])).first(where: { $0.id == notice.targetId }) {
                ProjectDetailView(project: project)
            } else if notice.targetPage == "messages", let id = notice.targetId, id.hasPrefix("support:") {
                NativeSupportConversation(id: String(id.dropFirst(8)))
            } else if ["help", "support"].contains(notice.targetPage), let id = notice.targetId {
                NativeSupportConversation(id: id)
            } else if notice.targetPage == "messages", let thread = session.discussions.first(where: { $0.id == notice.targetId || $0.aliases?.contains(notice.targetId ?? "") == true }) {
                ConversationView(thread: thread)
            } else if notice.targetPage == "schedule" { NativeScheduleView() }
            else if notice.targetPage == "subscription" { NativeSubscriptionView() }
            else if notice.targetPage == "reviews" { NativeReviewsView(proID: nil) }
            else if notice.targetPage == "availability" { NativePreferences() }
            else if ["profile", "onboarding", "verification"].contains(notice.targetPage) { NativeBusinessView() }
            else if notice.targetPage == "settings" { NativeSettingsView() }
            else { ProjectsView() }
        }.task {
            do { let _: EmptyResponse = try await session.api.request("notifications/\(notice.id)/read", method: "POST", body: [:]) }
            catch { session.error = error.localizedDescription }
        }
    }
}

struct NativeFeedback: View {
    @EnvironmentObject private var session: SessionStore
    @State private var category = "suggestion"
    @State private var text = ""
    @State private var email = ""
    @State private var key = UUID().uuidString
    @State private var lastSignature = ""
    var body: some View {
        AplimeForm {
            Section {
                Picker("Feedback type", selection: $category) { Text("Suggestion").tag("suggestion"); Text("Problem").tag("problem"); Text("Other").tag("other") }.pickerStyle(.segmented)
                NativeInput("Tell us what you think", text: $text, prompt: "At least 10 characters", lines: 4...12)
                NativeInput("Email (optional)", text: $email).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
            } footer: { Text("Please avoid including passwords, payment details or private customer information.") }
            Section { Button("Send feedback") { Task { await session.perform {
                let signature = category + "\n" + text + "\n" + email
                if lastSignature != signature { key = UUID().uuidString; lastSignature = signature }
                let _: EmptyResponse = try await session.api.request("feedback", method: "POST", body: ["id": key, "category": category, "message": text, "email": email, "page": "account", "website": ""], anonymous: true)
                text = ""; email = ""; session.notice = "Thank you. Your feedback has been sent."
            } } }.disabled(session.busy || text.trimmingCharacters(in: .whitespacesAndNewlines).count < 10 || text.count > 2000).nativePrimaryAction() }
        }.navigationTitle("Feedback").nativeErrors()
    }
}
