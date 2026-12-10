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
    @State private var step = 1
    struct PendingPhoto: Identifiable { let id = UUID().uuidString; let data: Data; var uploadID: String? }
    private var photoSection: some View {
        Section("Optional photos (\(photos.count)/5)") {
            if !photos.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(photos) { photo in
                            Group {
                                if let image = UIImage(data: photo.data) { Image(uiImage: image).resizable().scaledToFill() }
                                else { Image(systemName: "photo").foregroundStyle(.secondary) }
                            }
                            .frame(width: 104, height: 104).background(NativePalette.blue.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(alignment: .topTrailing) {
                                Button { photos.removeAll { $0.id == photo.id } } label: {
                                    Image(systemName: "xmark.circle.fill").font(.title2).symbolRenderingMode(.palette)
                                        .foregroundStyle(Color.white, Color.black.opacity(0.6))
                                        .frame(width: 40, height: 40).contentShape(Rectangle())
                                }.buttonStyle(.plain).accessibilityLabel("Remove photo")
                            }
                        }
                    }.padding(.vertical, 4)
                }
            }
            if photos.count < 5 {
                PhotosPicker(selection: $picks, maxSelectionCount: 5 - photos.count, matching: .images) { NativeRowLabel("Add photos", icon: "photo.badge.plus", action: true) }
            }
        }
    }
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
    private var detailsReady: Bool {
        title.count <= 120 && details.count <= 4000 &&
        (timing != "urgent" || !details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) &&
        (timing == "urgent" || questions.allSatisfy { question in
            let answer = (answers[question.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return answer.count <= 1500 && (question.required != true || !answer.isEmpty) && answer != "Other" && answer != "Other:"
        })
    }
    private var ready: Bool {
        !forms.isEmpty && selected != nil && !consent.isEmpty && !phone.isEmpty && detailsReady &&
        (timing == "urgent" || ((budgetMin.isEmpty || cents(budgetMin) != nil) && (budgetMax.isEmpty || cents(budgetMax) != nil) &&
        (budgetMin.isEmpty || budgetMax.isEmpty || (cents(budgetMin) ?? 0) <= (cents(budgetMax) ?? 0))))
    }
    private var detailsHint: String? {
        if detailsReady { return nil }
        if title.count > 120 { return "Shorten the project title to 120 characters or fewer." }
        if details.count > 4000 { return "Shorten the project description to 4,000 characters or fewer." }
        if timing == "urgent" && details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Describe your urgent project to continue." }
        return "Answer the required project questions to continue."
    }
    private var missing: String? {
        if forms.isEmpty || ready { return nil }
        if let detailsHint { return detailsHint }
        if selected == nil { return "Find and select your service address to continue." }
        if phone.isEmpty { return "Add a phone number to continue." }
        if consent.isEmpty { return "Choose a phone sharing option to continue." }
        return "Check your budget amounts to continue."
    }
    private var progress: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Text("Step \(step) of 3").font(.footnote.weight(.medium)).foregroundStyle(.secondary).padding(.trailing, 4)
                ForEach(1...3, id: \.self) { index in
                    Capsule().fill(index <= step ? NativePalette.blue : NativePalette.blue.opacity(0.14)).frame(height: 6)
                }
            }.accessibilityElement(children: .ignore).accessibilityLabel("Step \(step) of 3")
            VStack(alignment: .leading, spacing: 6) {
                Text(step == 1 ? "What service do you need?" : step == 2 ? "Tell us the details" : "Location, budget and contact")
                    .font(.title.weight(.bold)).foregroundStyle(NativePalette.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text(step == 1 ? "Choose the type of help for your home project." : step == 2 ? "Describe the work so professionals can respond accurately." : "Add where the work is and how professionals can reach you.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 4)
        .nativeBareRow()
    }
    private var serviceGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
            ForEach(forms) { form in
                let chosen = category == form.category
                Button { if !chosen { category = form.category; answers = [:] } } label: {
                    VStack(spacing: 10) {
                        Image(systemName: NativeService.icon(form.category)).font(.system(size: 30, weight: .medium)).foregroundStyle(NativePalette.blue).frame(height: 36)
                        Text(form.category).font(.headline).foregroundStyle(NativePalette.ink).lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .padding(.horizontal, 8).frame(maxWidth: .infinity).frame(height: 112)
                    .background(chosen ? NativePalette.blue.opacity(0.10) : NativePalette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(chosen ? NativePalette.blue : NativePalette.border, lineWidth: chosen ? 2 : 1))
                    .overlay(alignment: .topTrailing) {
                        if chosen { Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(NativePalette.blue).padding(10) }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        // Keeps the card corners inside the grouped row's rounded mask.
        .padding(6).nativeBareRow()
    }
    var body: some View {
        ScrollViewReader { proxy in
        AplimeForm {
            Section { progress.id("top") }
            if let error {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(NativePalette.danger)
                    Button { Task { await load() } } label: { NativeRowLabel("Reload form", icon: "arrow.clockwise", action: true) }
                }
            }
            if draft != nil && step == 1 {
                Section { Button { resumeDraft() } label: { NativeRowLabel("Resume saved project draft", icon: "arrow.uturn.backward.circle", detail: "Continue where you left off.", action: true) } }
            }
            Group {
            if step == 1 {
                Section {
                    if forms.isEmpty {
                        Text(error == nil ? "Loading services…" : "Services are unavailable. Reload the form to continue.").foregroundStyle(.secondary)
                    } else { serviceGrid }
                }
            }
            if step == 2 {
            Section("Project") {
                NativeInput("Project title (optional)", text: $title, prompt: "e.g. Fix a leaking kitchen faucet")
                NativeInput(timing == "urgent" ? "Describe your project (required)" : "Describe your project", text: $details, prompt: "What needs to be done?", lines: 3...8)
                if !questions.contains(where: { $0.id == "propertyType" }) || timing == "urgent" {
                    NativeChipPicker(label: "Property", selection: $property, options: [
                        NativeOption(value: "home", title: "Home"), NativeOption(value: "apartment", title: "Apartment"), NativeOption(value: "condo", title: "Condo"),
                        NativeOption(value: "commercial", title: "Commercial"), NativeOption(value: "other", title: "Other"),
                    ])
                }
                NativeChipPicker(label: "Timing", selection: $timing, options: [
                    NativeOption(value: "urgent", title: "Urgent"), NativeOption(value: "this_week", title: "This week"),
                    NativeOption(value: "this_month", title: "This month"), NativeOption(value: "flexible", title: "Flexible"),
                ])
            }
            if timing != "urgent" && !questions.isEmpty { Section(category + " questions") {
                ForEach(questions) { question in
                    let value = Binding(get: { answers[question.id] ?? "" }, set: { answers[question.id] = $0 })
                    NativeQuestion(question: question, value: value)
                }
            }
            }
            photoSection
            }
            if step == 3 {
            Section("Service address") {
                NativeInput("Street address", text: Binding(get: { address }, set: { address = $0; selected = nil; suggestions = []; projectZIP = "" }), prompt: "Street, city and state")
                Button { Task {
                    lookupBusy = true; defer { lookupBusy = false }
                    do { suggestions = try await session.api.request(guest ? "intake/locations/autocomplete" : "locations/autocomplete", query: [.init(name: "q", value: address), .init(name: "sessionToken", value: addressSession)], anonymous: guest) }
                    catch { self.error = error.localizedDescription }
                } } label: { NativeRowLabel(lookupBusy ? "Searching…" : "Find address", icon: "magnifyingglass", action: true) }.disabled(lookupBusy || address.count < 3 || address.count > 200)
                ForEach(suggestions) { suggestion in
                    Button { Task {
                        lookupBusy = true; defer { lookupBusy = false }
                        do {
                            struct Location: Decodable { let zip: String; let label: String; let placeId: String }
                            let location: Location = try await session.api.request(guest ? "intake/locations/details" : "locations/details", query: [.init(name: "placeId", value: suggestion.placeId), .init(name: "sessionToken", value: addressSession)], anonymous: guest)
                            selected = AddressSuggestion(placeId: location.placeId, label: location.label); projectZIP = location.zip; suggestions = []; error = nil
                        } catch { self.error = error.localizedDescription }
                    } } label: { NativeRowLabel(suggestion.label, icon: "mappin.and.ellipse") }.disabled(lookupBusy)
                }
                if let selected { NativeRowLabel(selected.label, icon: "checkmark.circle.fill", tone: NativePalette.success, detail: "Selected service address") }
                NativeInput("Unit / apartment (optional)", text: $unit)
            }
            if timing != "urgent" { Section("Budget (optional)") {
                HStack(alignment: .top, spacing: 16) {
                    NativeInput("Minimum ($)", text: $budgetMin, prompt: "0").keyboardType(.decimalPad)
                    Divider()
                    NativeInput("Maximum ($)", text: $budgetMax, prompt: "0").keyboardType(.decimalPad)
                }
            } }
            Section("Project contact") {
                NativeInput("US phone number", text: $phone, prompt: "(555) 555-0123").keyboardType(.phonePad)
            }
            Section {
                NativeOptionRow(title: "Allow calls and texts", detail: "Matching professionals can reveal your number.", selected: consent == "yes") { consent = "yes" }
                NativeOptionRow(title: "Keep my number private", detail: "Professionals can message you in Aplime.", selected: consent == "no") { consent = "no" }
            } header: { Text("Phone sharing") } footer: { Text("Choose one to continue. You can change this later from the project.") }
            }
            }.disabled(session.busy || createdID != nil)
            if let createdID {
                Section {
                    NativeRowLabel("Your project was created", icon: "checkmark.circle.fill", tone: NativePalette.success, detail: "Finish the remaining photo uploads below.")
                    Text(createdID).font(.caption).foregroundStyle(.secondary)
                }
            }
            Section {
                if step < 3 {
                    Button { step += 1 } label: { HStack(spacing: 8) { Text("Continue"); Image(systemName: "arrow.right") } }
                        .disabled(step == 1 ? forms.isEmpty : !detailsReady).buttonStyle(NativePrimaryButton())
                } else {
                    Button(guest ? "Sign in to review and publish" : createdID == nil ? "Review and post project" : "Retry finishing photo uploads") { if guest { prepareAuthentication() } else if createdID == nil { confirmPost = true } else { Task { await submit() } } }.disabled((createdID == nil && !ready) || session.busy).buttonStyle(NativePrimaryButton())
                }
                if createdID == nil && step > 1 {
                    Button(guest ? "Sign in to save for later" : "Save for later") { if guest { prepareAuthentication() } else { Task { await saveDraft() } } }.disabled(session.busy).buttonStyle(NativeSecondaryButton()).padding(.top, 10)
                    Button("Back") { step -= 1 }.font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).frame(minHeight: 44).disabled(session.busy).buttonStyle(.borderless).padding(.top, 4)
                }
            } footer: {
                if createdID == nil {
                    if step == 2, let detailsHint { Text(detailsHint) }
                    if step == 3, let missing { Text(missing) }
                }
            }.nativeBareRow()
        }.onChange(of: step) { _, _ in withAnimation { proxy.scrollTo("top", anchor: .top) } }
        }.navigationTitle("Post a project").navigationBarTitleDisplayMode(.inline).nativeErrors().task { if !loaded { proID = preferredProID; if let initialCategory { category = initialCategory; step = 2 }; await load(); loaded = true } }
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
                session.pendingIntake = nil; resumeDraft(); step = 3; return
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
        if case .number(let value) = draft["budgetMin"], let amount = Int(exactly: value.rounded()) { budgetMin = nativeAmountText(amount) }
        if case .number(let value) = draft["budgetMax"], let amount = Int(exactly: value.rounded()) { budgetMax = nativeAmountText(amount) }
        self.draft = nil
    }

}
