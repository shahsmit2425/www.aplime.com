import SwiftUI
import PhotosUI

struct ServiceForm: Decodable, Identifiable {
    struct Question: Decodable, Identifiable {
        let id: String; let label: String; let type: String; let help: String?; let options: [String]?; let required: Bool?
    }
    let category: String; let questions: [Question]
    var id: String { category }
}
struct AddressSuggestion: Decodable, Identifiable {
    let placeId: String; let label: String
    enum CodingKeys: String, CodingKey { case placeId; case label = "address" }
    var id: String { placeId }
}

struct PostProjectView: View {
    var preferredProID: String? = nil
    var initialCategory: String? = nil
    @EnvironmentObject private var session: SessionStore
    @Environment(\.dismiss) private var dismiss
    @State private var forms: [ServiceForm] = []
    @State private var category = "Handyman"
    @State private var title = ""
    @State private var details = ""
    @State private var answers: [String: String] = [:]
    @State private var address = ""
    @State private var selected: AddressSuggestion?
    @State private var suggestions: [AddressSuggestion] = []
    @State private var phone = ""
    @State private var consent = ""
    @State private var property = "home"
    @State private var timing = "flexible"
    @State private var error: String?
    @State private var lookupBusy = false
    @State private var requestKey = UUID().uuidString
    @State private var lastPayload: Data?
    @State private var addressSession = UUID().uuidString
    @State private var unit = ""
    @State private var budgetMin = ""
    @State private var budgetMax = ""
    @State private var picks: [PhotosPickerItem] = []
    @State private var photos: [PendingPhoto] = []
    @State private var createdID: String?
    @State private var draft: [String: JSONValue]?
    @State private var draftDate: String?
    @State private var loaded = false
    @State private var confirmPost = false
    @State private var authenticate = false
    private var guest: Bool { session.workspace == nil }
    @State private var projectZIP = ""
    @State private var proID: String?
    struct PendingPhoto: Identifiable { let id = UUID().uuidString; let data: Data; var uploadID: String? }
    private var questions: [ServiceForm.Question] { forms.first(where: { $0.category == category })?.questions ?? [] }
    private var submittedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? category + " project" : title }
    private var submittedDescription: String {
        if !details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return details }
        return String(("I need help with a " + category.lowercased() + " project. " + questions.map { $0.label + ": " + (answers[$0.id] ?? "Not specified") + "." }.joined(separator: " ")).prefix(4000))
    }
    private var submittedProperty: String {
        guard let answer = answers["propertyType"], !answer.isEmpty else { return property }
        return answer.contains("Commercial") ? "commercial" : answer.contains("Apartment") ? "apartment" : answer.hasPrefix("Other") ? "other" : "home"
    }
    private var ready: Bool {
        !forms.isEmpty && selected != nil && !consent.isEmpty && !phone.isEmpty &&
        title.count <= 120 && details.count <= 4000 &&
        (timing != "urgent" || !details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) &&
        (timing == "urgent" || ((budgetMin.isEmpty || cents(budgetMin) != nil) && (budgetMax.isEmpty || cents(budgetMax) != nil) &&
        (budgetMin.isEmpty || budgetMax.isEmpty || (cents(budgetMin) ?? 0) <= (cents(budgetMax) ?? 0)))) &&
        (timing == "urgent" || questions.allSatisfy { question in
            let answer = (answers[question.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return answer.count <= 1500 && (question.required != true || !answer.isEmpty) && answer != "Other" && answer != "Other:"
        })
    }
    var body: some View {
        AplimeForm {
            Section { NativeHero(title: "Tell us about your project", subtitle: "Share the details once. Connect with local professionals and compare your options.") }
            if let error { Text(error).foregroundStyle(.red); Button("Reload form") { Task { await load() } } }
            if draft != nil { Button("Resume saved project draft") { resumeDraft() } }
            Group {
            Section("Tell us what you need") {
                TextField("Project title (optional)", text: $title)
                TextField("Describe your project", text: $details, axis: .vertical).lineLimit(3...8)
                Picker("Service", selection: Binding(get: { category }, set: { category = $0; answers = [:] })) { ForEach(forms) { Text($0.category).tag($0.category) } }
                if !questions.contains(where: { $0.id == "propertyType" }) || timing == "urgent" {
                    Picker("Property", selection: $property) { Text("Home").tag("home"); Text("Apartment").tag("apartment"); Text("Condo").tag("condo"); Text("Commercial").tag("commercial"); Text("Other").tag("other") }
                }
                Picker("Timing", selection: $timing) { Text("Urgent").tag("urgent"); Text("This week").tag("this_week"); Text("This month").tag("this_month"); Text("Flexible").tag("flexible") }
            }
            if timing != "urgent" { Section("Project details") {
                ForEach(questions) { question in
                    let value = Binding(get: { answers[question.id] ?? "" }, set: { answers[question.id] = $0 })
                    NativeQuestion(question: question, value: value)
                }
            }
            }
            if timing != "urgent" { Section("Budget (optional)") {
                TextField("Minimum ($)", text: $budgetMin).keyboardType(.decimalPad)
                TextField("Maximum ($)", text: $budgetMax).keyboardType(.decimalPad)
            } }
            Section("Service address") {
                TextField("Street address", text: Binding(get: { address }, set: { address = $0; selected = nil; suggestions = []; projectZIP = "" }))
                Button(lookupBusy ? "Searching…" : "Find address") { Task {
                    lookupBusy = true; defer { lookupBusy = false }
                    do { suggestions = try await session.api.request(guest ? "intake/locations/autocomplete" : "locations/autocomplete", query: [.init(name: "q", value: address), .init(name: "sessionToken", value: addressSession)], anonymous: guest) }
                    catch { self.error = error.localizedDescription }
                } }.disabled(lookupBusy || address.count < 3 || address.count > 200)
                ForEach(suggestions) { suggestion in
                    Button { Task {
                        lookupBusy = true; defer { lookupBusy = false }
                        do {
                            struct Location: Decodable { let zip: String; let label: String; let placeId: String }
                            let location: Location = try await session.api.request(guest ? "intake/locations/details" : "locations/details", query: [.init(name: "placeId", value: suggestion.placeId), .init(name: "sessionToken", value: addressSession)], anonymous: guest)
                            selected = AddressSuggestion(placeId: location.placeId, label: location.label); projectZIP = location.zip; suggestions = []; error = nil
                        } catch { self.error = error.localizedDescription }
                    } } label: { Text(suggestion.label) }.disabled(lookupBusy)
                }
                if let selected { Label(selected.label, systemImage: "checkmark.circle.fill").foregroundStyle(.blue) }
                TextField("Unit / apartment (optional)", text: $unit)
            }
            Section("Project contact") {
                TextField("US phone number", text: $phone).keyboardType(.phonePad)
                NativeChoice(label: "Share your number with matching professionals?", selection: $consent, options: [
                    NativeOption(value: "", title: "Choose"), NativeOption(value: "yes", title: "Yes, allow calls and texts"), NativeOption(value: "no", title: "No, keep my number private"),
                ])
            }
            Section("Optional photos (\(photos.count)/5)") {
                ForEach(photos) { photo in
                    if let image = UIImage(data: photo.data) { Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 140) }
                    Button("Remove photo", role: .destructive) { photos.removeAll { $0.id == photo.id } }
                }
                if photos.count < 5 { PhotosPicker(selection: $picks, maxSelectionCount: 5 - photos.count, matching: .images) { Label("Add photos", systemImage: "photo.badge.plus") } }
            }
            }.disabled(session.busy || createdID != nil)
            if let createdID { Text("Your project was created. Finish the remaining photo uploads below."); Text(createdID).font(.caption).foregroundStyle(.secondary) }
            Section {
                Button(guest ? "Sign in to review and publish" : createdID == nil ? "Review and post project" : "Retry finishing photo uploads") { if guest { prepareAuthentication() } else if createdID == nil { confirmPost = true } else { Task { await submit() } } }.disabled((createdID == nil && !ready) || session.busy).buttonStyle(NativePrimaryButton())
            }.nativeBareRow()
            if createdID == nil { Button(guest ? "Sign in to save for later" : "Save for later") { if guest { prepareAuthentication() } else { Task { await saveDraft() } } }.disabled(session.busy) }
        }.navigationTitle("Post project").navigationBarTitleDisplayMode(.inline).nativeErrors().task { if !loaded { proID = preferredProID; if let initialCategory { category = initialCategory }; await load(); loaded = true } }
            .onChange(of: authenticate) { _, visible in if !visible && !session.signedIn { session.pendingIntake = nil } }
            .sheet(isPresented: $authenticate) { SignInView(allowProjectStart: false).environmentObject(session) }
            .confirmationDialog("Publish this project?", isPresented: $confirmPost, titleVisibility: .visible) {
                Button("Publish project") { Task { await submit() } }
            } message: { Text(submittedTitle + "\n" + (selected?.label ?? "") + "\n" + (consent == "yes" ? "Phone sharing: allowed" : "Phone sharing: private") + "\nPhotos: \(photos.count)") }
            .onChange(of: picks) { _, items in guard !items.isEmpty else { return }; Task { await session.perform {
                for item in items.prefix(5 - photos.count) { photos.append(PendingPhoto(data: try await NativeImages.jpeg(item))) }
                picks = []
            } } }
    }
    private func load() async {
        do {
            forms = try await session.api.request(guest ? "intake/form" : "project-form", anonymous: guest); error = nil
            if guest { return }
            if let pending = session.pendingIntake, pending.ownerID == session.workspace?.user.id, pending.createdAt > Date().addingTimeInterval(-86400) {
                draft = pending.payload; photos = pending.photos.map { PendingPhoto(data: $0) }
                session.pendingIntake = nil; resumeDraft(); return
            }
            struct Draft: Decodable { let payload: [String: JSONValue]?; let updatedAt: String? }
            let saved: Draft = try await session.api.request("project-draft"); draft = saved.payload; draftDate = saved.updatedAt
        }
        catch { self.error = error.localizedDescription }
    }
    private func submit() async {
        await session.perform {
            guard let selected else { return }
            var body: [String: Any] = ["title": submittedTitle, "description": submittedDescription, "category": category,
                "intake": timing == "urgent" ? [:] : answers.filter { entry in questions.contains { $0.id == entry.key } && !entry.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty },
                "placeId": selected.placeId, "address": selected.label, "propertyType": submittedProperty, "urgency": timing,
                "proId": proID.map { $0 as Any } ?? NSNull(), "addressUnit": unit, "budgetMin": timing == "urgent" ? NSNull() : cents(budgetMin).map { $0 as Any } ?? NSNull(), "budgetMax": timing == "urgent" ? NSNull() : cents(budgetMax).map { $0 as Any } ?? NSNull(), "contactPhone": phone, "contactConsent": consent == "yes"]
            if !projectZIP.isEmpty { body["expectedZip"] = projectZIP }
            let fingerprint = try JSONSerialization.data(withJSONObject: body, options: .sortedKeys)
            if lastPayload != fingerprint { requestKey = UUID().uuidString; lastPayload = fingerprint }
            body["clientKey"] = requestKey
            struct Created: Decodable { let id: String }
            if createdID == nil { let result: Created = try await session.api.request("projects", method: "POST", body: body); createdID = result.id }
            guard let id = createdID else { return }
            for index in photos.indices {
                if photos[index].uploadID == nil {
                    let reserved: Created = try await session.api.request("projects/\(id)/photos/reservations", method: "POST", body: ["name": "Project photo.jpg", "contentType": "image/jpeg", "size": photos[index].data.count, "clientKey": photos[index].id])
                    photos[index].uploadID = reserved.id
                }
                let _: EmptyResponse = try await session.api.request("project-photos/\(photos[index].uploadID!)/content", method: "PUT", imageData: photos[index].data)
            }
            if !photos.isEmpty { let _: EmptyResponse = try await session.api.request("projects/\(id)/photos/complete", method: "POST", body: ["photoIds": photos.compactMap(\.uploadID)]) }
            if let draftDate {
                do { let _: EmptyResponse = try await session.api.request("project-draft", method: "DELETE", body: ["updatedAt": draftDate]) }
                catch { session.notice = "Project posted. Your saved draft changed elsewhere and was kept." }
            }
            await session.refresh(); session.notice = session.notice ?? "Your project has been posted."; dismiss()
        }
    }
    private func saveDraft() async {
        await session.perform {
            let payload = draftPayload()
            struct Saved: Decodable { let updatedAt: String }
            let saved: Saved = try await session.api.request("project-draft", method: "PUT", body: payload); draftDate = saved.updatedAt
            session.notice = "Draft details saved to your account. Selected photos remain here until you publish or leave this screen."
        }
    }
    private func draftPayload() -> [String: Any] {
        var payload: [String: Any] = ["title": title, "description": details, "category": category, "intake": answers, "propertyType": submittedProperty, "urgency": timing, "emergency": timing == "urgent", "placeId": selected?.placeId ?? "", "address": selected?.label ?? address, "addressUnit": unit, "contactPhone": phone, "budgetMin": cents(budgetMin).map { $0 as Any } ?? NSNull(), "budgetMax": cents(budgetMax).map { $0 as Any } ?? NSNull()]
        var savedAnswers = answers
        if savedAnswers["propertyType"] == nil {
            savedAnswers["propertyType"] = ["home": "Single-family home", "apartment": "Apartment or condo", "condo": "Apartment or condo", "commercial": "Commercial property", "other": "Other"][property]
        }
        payload["intake"] = savedAnswers
        payload["zip"] = projectZIP; payload["addressZip"] = projectZIP; payload["proId"] = proID.map { $0 as Any } ?? NSNull()
        if !consent.isEmpty { payload["sharePhone"] = consent == "yes" }
        return payload
    }
    private func prepareAuthentication() {
        do {
            let payload = try JSONDecoder().decode([String: JSONValue].self, from: JSONSerialization.data(withJSONObject: draftPayload()))
            session.pendingIntake = .init(ownerID: nil, payload: payload, photos: photos.map(\.data))
            authenticate = true
        } catch { self.error = error.localizedDescription }
    }
    private func resumeDraft() {
        guard let draft else { return }
        title = draft["title"]?.text ?? ""; details = draft["description"]?.text ?? ""; category = draft["category"]?.text ?? "Handyman"
        let values: [String: String]
        if case .object(let raw) = draft["intake"] { values = raw.mapValues(\.text) } else { values = [:] }
        answers = values
        address = draft["address"]?.text ?? ""
        selected = nil; consent = ""; budgetMin = ""; budgetMax = ""
        if let place = draft["placeId"]?.text, !place.isEmpty {
            let chosen = AddressSuggestion(placeId: place, label: address)
            selected = chosen
        }
        projectZIP = draft["addressZip"]?.text ?? draft["zip"]?.text ?? ""
        proID = draft["proId"]?.text
        unit = draft["addressUnit"]?.text ?? ""; phone = draft["contactPhone"]?.text ?? ""
        if case .bool(let value) = draft["sharePhone"] { consent = value ? "yes" : "no" }
        let savedTiming = draft["urgency"]?.text ?? ""
        timing = ["urgent", "this_week", "this_month", "flexible"].contains(savedTiming) ? savedTiming : "flexible"
        if case .bool(true) = draft["emergency"] { timing = "urgent" }
        property = draft["propertyType"]?.text ?? "home"
        if let answer = answers["propertyType"], !questions.contains(where: { $0.id == "propertyType" }) {
            property = answer.contains("Commercial") ? "commercial" : answer.contains("Apartment") ? "apartment" : answer.hasPrefix("Other") ? "other" : "home"
            answers.removeValue(forKey: "propertyType")
        }
        if case .number(let value) = draft["budgetMin"] { budgetMin = String(value / 100) }
        if case .number(let value) = draft["budgetMax"] { budgetMax = String(value / 100) }
        self.draft = nil
    }

}
