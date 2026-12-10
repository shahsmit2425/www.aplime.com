import SwiftUI
import Daily
import AVFoundation
import Combine

struct NativeScheduleView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var meetings: [Meeting] = []
    @State private var error: String?
    @State private var loading = true
    @State private var scope = "upcoming"
    private var shownMeetings: [Meeting] {
        meetings.filter { ["requested", "confirmed"].contains($0.status) == (scope == "upcoming") }
    }
    private var siteVisits: [Project] {
        guard scope == "upcoming" else { return [] }
        return (session.workspace?.projects ?? []).filter { $0.scheduledAt != nil && ["booked", "in_progress"].contains($0.status) }.sorted { ($0.scheduledAt ?? "") < ($1.scheduledAt ?? "") }
    }
    var body: some View {
        NavigationStack {
            AplimeList {
                Section {
                    Picker("Show", selection: $scope) { Text("Upcoming").tag("upcoming"); Text("Past").tag("past") }
                        .pickerStyle(.segmented).nativeBareRow()
                }
                if loading { ProgressView("Loading schedule…") }
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(NativePalette.danger)
                    Button { Task { await load() } } label: { NativeRowLabel("Try again", icon: "arrow.clockwise", action: true) }
                }
                if !shownMeetings.isEmpty { Section("Calls") {
                    ForEach(shownMeetings) { meeting in
                        NavigationLink { NativeMeetingDetail(meeting: meeting) } label: {
                            HStack(alignment: .top, spacing: 12) {
                                NativeIconTile(icon: meeting.mode == "video" ? "video.fill" : "phone.fill", size: 40)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(meeting.title).font(.headline).foregroundStyle(NativePalette.ink).multilineTextAlignment(.leading)
                                    Text(meeting.business).font(.subheadline).foregroundStyle(.secondary)
                                    Text(nativeDate(meeting.startsAt)).font(.subheadline).foregroundStyle(NativePalette.ink)
                                    NativeBadge(title: meeting.mode.capitalized + " · " + meeting.status.capitalized, status: meeting.status)
                                }
                            }.padding(.vertical, 4)
                        }
                    }
                } }
                if !siteVisits.isEmpty { Section("Upcoming site visits") {
                    ForEach(siteVisits) { project in
                        NavigationLink { ProjectDetailView(project: project) } label: {
                            HStack(alignment: .top, spacing: 12) {
                                NativeIconTile(icon: "mappin.and.ellipse", tone: NativePalette.success, size: 40)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(project.title).font(.headline).foregroundStyle(NativePalette.ink).multilineTextAlignment(.leading)
                                    Text(nativeDate(project.scheduledAt ?? "")).font(.subheadline).foregroundStyle(NativePalette.ink)
                                    NativeBadge(title: project.statusLabel, status: project.status)
                                }
                            }.padding(.vertical, 4)
                        }
                    }
                } }
                if !loading && error == nil && shownMeetings.isEmpty && siteVisits.isEmpty {
                    ContentUnavailableView(scope == "upcoming" ? "Nothing scheduled" : "No past calls", systemImage: "calendar", description: Text(scope == "upcoming" ? "Open a project or professional to request a call." : "Completed and cancelled calls appear here."))
                }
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

struct NativeCallBooking: View {
    struct Slots: Decodable { let slots: [String]; let timeZone: String; let minutes: Int }
    @EnvironmentObject private var session: SessionStore
    @Environment(\.dismiss) private var dismiss
    let projectID: String
    let proID: String
    var meeting: Meeting? = nil
    @State private var slots: Slots?
    @State private var selected = ""
    @State private var mode = "video"
    @State private var instant = false
    @State private var error: String?
    @State private var requestID = UUID().uuidString
    @State private var fingerprint = ""
    var body: some View {
        AplimeForm {
            if meeting == nil {
                Section("Call type") {
                    Picker("Call type", selection: $mode) { Text("Video").tag("video"); Text("Audio").tag("audio") }.pickerStyle(.segmented)
                    if session.workspace?.user.role == "customer" && mode == "video" { Toggle("Request a call now", isOn: $instant) }
                }
            }
            if !instant || mode != "video" {
                Section {
                    if let slots {
                        Picker("Available time", selection: $selected) { Text("Choose a time").tag(""); ForEach(slots.slots, id: \.self) { Text(nativeDate($0)).tag($0) } }
                        if slots.slots.isEmpty { Text("No available times. Send a message to discuss availability.").foregroundStyle(.secondary) }
                    } else { ProgressView("Finding available times…") }
                    Button { Task { await load() } } label: { NativeRowLabel("Refresh available times", icon: "arrow.clockwise", action: true) }
                } header: { Text("Time") } footer: {
                    if let slots { Text("\(slots.minutes)-minute calls. Times use your device time zone. Professional's time zone: \(slots.timeZone).") }
                }
            }
            if let error { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(NativePalette.danger) }
            Section { Button(meeting == nil ? "Request call" : "Propose new time") { Task { await session.perform {
                if let meeting {
                    let _: EmptyResponse = try await session.api.request("call-meetings/\(meeting.id)/actions", method: "POST", body: ["type": "reschedule", "startsAt": selected, "expectedVersion": meeting.version])
                } else {
                    let now = instant && mode == "video"
                    let signature = "\(projectID)|\(proID)|\(mode)|\(now)|\(selected)"
                    if signature != fingerprint { requestID = UUID().uuidString; fingerprint = signature }
                    var body: [String: Any] = ["id": requestID, "projectId": projectID, "proId": proID, "mode": mode, "instant": now]
                    if !now { body["startsAt"] = selected }
                    let _: EmptyResponse = try await session.api.request("call-meetings", method: "POST", body: body)
                }
                await session.refresh(); dismiss()
            } } }.disabled(session.busy || (!(instant && mode == "video") && selected.isEmpty)).buttonStyle(NativePrimaryButton())
            } footer: { Text("The other participant must confirm the request. Joining opens at the confirmed start time.") }.nativeBareRow()
        }.navigationTitle(meeting == nil ? "Schedule call" : "Reschedule call").nativeErrors().task { await load() }
    }
    private func load() async {
        do {
            let query = meeting.map { [URLQueryItem(name: "meetingId", value: $0.id)] } ?? []
            slots = try await session.api.request("projects/\(projectID)/professionals/\(proID)/call-slots", query: query)
            if slots?.slots.contains(selected) != true { selected = "" }; error = nil
        } catch { self.error = error.localizedDescription }
    }
}

struct NativeMeetingDetail: View {
    @EnvironmentObject private var session: SessionStore
    let meeting: Meeting
    @State private var current: Meeting?
    @State private var join = false
    @State private var action: String?
    private var value: Meeting { current ?? meeting }
    var body: some View {
        AplimeForm {
            Section {
                HStack(alignment: .top, spacing: 12) {
                    NativeIconTile(icon: value.mode == "audio" ? "phone.fill" : "video.fill", size: 44)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(value.title).font(.headline).foregroundStyle(NativePalette.ink).fixedSize(horizontal: false, vertical: true)
                        NativeBadge(title: value.status.capitalized, status: value.status)
                    }
                }.padding(.vertical, 4)
                LabeledContent("Starts", value: nativeDate(value.startsAt))
                LabeledContent("Mode", value: value.mode.capitalized)
                if let proposed = value.proposedAt { LabeledContent("Proposed time", value: nativeDate(proposed)) }
            }
            if ["requested", "confirmed"].contains(value.status) {
                if value.status == "confirmed" {
                    Section {
                        Button { join = true } label: { Label("Join call", systemImage: value.mode == "audio" ? "phone.fill" : "video.fill") }.buttonStyle(NativePrimaryButton())
                    } footer: { Text("Join opens at the confirmed start time and closes after 10 minutes.") }.nativeBareRow()
                }
                Section {
                    if value.proposedBy != nil && value.proposedBy != session.workspace?.user.id {
                        Button { action = "accept" } label: { NativeRowLabel("Confirm proposed time", icon: "checkmark.circle", tone: NativePalette.success, action: true) }
                        Button(role: .destructive) { action = "decline" } label: { NativeRowLabel("Decline proposed time", icon: "xmark.circle", tone: NativePalette.danger, action: true) }
                    }
                    if value.status == "confirmed" {
                        Button { action = "complete" } label: { NativeRowLabel("Mark call completed", icon: "checkmark.seal", action: true) }
                    }
                    NavigationLink { NativeCallBooking(projectID: value.projectId, proID: value.proId, meeting: value) } label: { NativeRowLabel("Propose another time", icon: "calendar.badge.clock") }
                    Button(role: .destructive) { action = "cancel" } label: { NativeRowLabel("Cancel call", icon: "trash", tone: NativePalette.danger, action: true) }
                }
            }
        }.navigationTitle("Call details").nativeErrors().task { await load() }.refreshable { await load() }
            .fullScreenCover(isPresented: $join, onDismiss: { Task { await load() } }) { NativeDailyCall(meetingID: value.id).environmentObject(session) }
            .confirmationDialog("Confirm this call update?", isPresented: Binding(get: { action != nil }, set: { if !$0 { action = nil } }), titleVisibility: .visible) {
                Button("Confirm") { guard let action else { return }; Task { await session.perform {
                    var body: [String: Any] = ["type": ["accept", "decline"].contains(action) ? "respond" : action, "expectedVersion": value.version]
                    if ["accept", "decline"].contains(action) { body["accept"] = action == "accept" }
                    let _: EmptyResponse = try await session.api.request("call-meetings/\(value.id)/actions", method: "POST", body: body)
                    self.action = nil; await load(); await session.refresh()
                } } }
            }
    }
    private func load() async {
        do { let list: [Meeting] = try await session.api.request("call-meetings"); current = list.first { $0.id == meeting.id } }
        catch { session.error = error.localizedDescription }
    }
}

@MainActor final class NativeCallModel: ObservableObject, CallClientDelegate {
    let client = CallClient()
    @Published var participants: [Participant] = []
    @Published var state: CallState = .initialized
    @Published var error: String?
    @Published var microphone = true
    @Published var camera = true
    @Published var speaker = true
    @Published var audioOnly = false
    @Published var frontCamera = true
    private var observers = Set<AnyCancellable>()
    private var endTask: Task<Void, Never>?
    private var closed = false
    init() {
        client.delegate = self
        client.$participants.sink { [weak self] value in self?.participants = value.all.values.sorted { String(describing: $0.id) < String(describing: $1.id) } }.store(in: &observers)
        client.$callState.sink { [weak self] value in self?.state = value }.store(in: &observers)
    }
    func join(api: APIClient, meetingID: String) async {
        do {
            struct Join: Decodable { let url: String; let mode: String; let endsAt: Double }
            let result: Join = try await api.request("call-meetings/\(meetingID)/join", method: "POST", body: [:])
            audioOnly = result.mode == "audio"; camera = !audioOnly
            guard await AVCaptureDevice.requestAccess(for: .audio) else { throw APIError(status: 0, message: "Allow microphone access in Settings to join this call.") }
            if !audioOnly { guard await AVCaptureDevice.requestAccess(for: .video) else { throw APIError(status: 0, message: "Allow camera access in Settings to join the video call.") } }
            guard !closed else { return }
            guard var parts = URLComponents(string: result.url), parts.scheme == "https", let host = parts.host, host.hasSuffix(".daily.co"),
                  parts.user == nil, parts.password == nil, let token = parts.queryItems?.first(where: { $0.name == "t" })?.value else { throw URLError(.badURL) }
            parts.query = nil
            guard let url = parts.url else { throw URLError(.badURL) }
            try await client.setInputEnabled(.camera, camera)
            _ = try await client.join(url: url, token: MeetingToken(stringValue: token))
            if closed { try await client.leave(); return }
            // Respect headsets/default audio routing until the user selects speaker.
            speaker = false
            let seconds = max(0, result.endsAt / 1000 - Date().timeIntervalSince1970)
            endTask = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(seconds)); await self?.leave() } catch { }
            }
        } catch is CancellationError { }
        catch { self.error = error.localizedDescription }
    }
    nonisolated func callClient(_ callClient: CallClient, error: CallClientError) {
        let message = error.localizedDescription
        Task { @MainActor [weak self] in self?.error = message }
    }
    func toggleMicrophone() async {
        do { try await client.setInputEnabled(.microphone, !microphone); microphone.toggle() } catch { self.error = error.localizedDescription }
    }
    func toggleCamera() async {
        do { try await client.setInputEnabled(.camera, !camera); camera.toggle() } catch { self.error = error.localizedDescription }
    }
    func flipCamera() async {
        do {
            _ = try await client.updateInputs(.set(camera: .set(settings: .set(facingMode: .set(frontCamera ? .environment : .user)))))
            frontCamera.toggle()
        } catch { self.error = error.localizedDescription }
    }
    func toggleSpeaker() async {
        do { try await client.setPreferredAudioDevice(speaker ? nil : .speakerphone); speaker.toggle() } catch { self.error = error.localizedDescription }
    }
    func leave() async {
        closed = true; endTask?.cancel(); endTask = nil
        do { try await client.leave() } catch { self.error = error.localizedDescription }
    }
}

struct NativeVideoSurface: UIViewRepresentable {
    let participant: Participant
    func makeUIView(context: Context) -> VideoView { VideoView() }
    func updateUIView(_ view: VideoView, context: Context) { view.track = participant.media?.camera.track }
    static func dismantleUIView(_ view: VideoView, coordinator: ()) { view.track = nil }
}

struct NativeDailyCall: View {
    @EnvironmentObject private var session: SessionStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    let meetingID: String
    @StateObject private var model = NativeCallModel()
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text(String(describing: model.state).capitalized).font(.headline)
                if let error = model.error { Text(error).foregroundStyle(.red).padding() }
                ScrollView {
                    ForEach(model.participants, id: \.id) { participant in
                        VStack {
                            if !model.audioOnly { NativeVideoSurface(participant: participant).frame(height: 260).clipShape(RoundedRectangle(cornerRadius: 16)) }
                            else { Image(systemName: "person.crop.circle.fill").font(.system(size: 60)) }
                            Text(participant.info.isLocal ? "You" : participant.info.username ?? "Your call partner")
                        }.padding()
                    }
                }
                if model.state == .joined {
                    HStack(spacing: 16) {
                        Button { Task { await model.toggleMicrophone() } } label: { Label(model.microphone ? "Mute" : "Unmute", systemImage: model.microphone ? "mic.fill" : "mic.slash.fill") }
                        if !model.audioOnly { Button { Task { await model.toggleCamera() } } label: { Label(model.camera ? "Camera off" : "Camera on", systemImage: model.camera ? "video.fill" : "video.slash.fill") } }
                        if !model.audioOnly { Button { Task { await model.flipCamera() } } label: { Label("Switch camera", systemImage: "arrow.triangle.2.circlepath.camera") } }
                        Button { Task { await model.toggleSpeaker() } } label: { Label("Speaker", systemImage: model.speaker ? "speaker.wave.3.fill" : "speaker.fill") }
                    }.labelStyle(.iconOnly).buttonStyle(.bordered).buttonBorderShape(.circle).controlSize(.large).padding(.horizontal)
                }
                Button(role: .destructive) { Task { await model.leave(); dismiss() } } label: { Label("Leave call", systemImage: "phone.down.fill").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.large).tint(.red).padding(.horizontal, 24).padding(.bottom, 8)
            }.navigationTitle("Aplime call").navigationBarTitleDisplayMode(.inline).interactiveDismissDisabled()
        }.task { await model.join(api: session.api, meetingID: meetingID) }
            .onDisappear { Task { await model.leave() } }
            .onChange(of: scenePhase) { _, phase in if phase == .background && model.camera { Task { await model.toggleCamera() } } }
    }
}
