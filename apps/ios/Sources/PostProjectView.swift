import SwiftUI

struct ServiceForm: Decodable, Identifiable {
    struct Question: Decodable, Identifiable {
        let id: String; let label: String; let type: String; let options: [String]?; let required: Bool?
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
    private let addressSession = UUID().uuidString
    private var questions: [ServiceForm.Question] { forms.first(where: { $0.category == category })?.questions ?? [] }
    private var ready: Bool {
        !forms.isEmpty && selected != nil && !consent.isEmpty && !phone.isEmpty &&
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && title.count <= 120 &&
        !details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && details.count <= 4000 &&
        questions.allSatisfy { $0.required != true || !(answers[$0.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
    var body: some View {
        Form {
            if let error { Text(error).foregroundStyle(.red); Button("Reload form") { Task { await load() } } }
            Section("Tell us what you need") {
                TextField("Project title", text: $title)
                TextField("Describe your project", text: $details, axis: .vertical).lineLimit(3...8)
                Picker("Service", selection: $category) { ForEach(forms) { Text($0.category).tag($0.category) } }
                    .onChange(of: category) { _, _ in answers = [:] }
                Picker("Property", selection: $property) { Text("Home").tag("home"); Text("Apartment").tag("apartment"); Text("Condo").tag("condo"); Text("Commercial").tag("commercial"); Text("Other").tag("other") }
                Picker("Timing", selection: $timing) { Text("This week").tag("this_week"); Text("This month").tag("this_month"); Text("Flexible").tag("flexible") }
            }
            Section("Project details") {
                ForEach(questions) { question in
                    let value = Binding(get: { answers[question.id] ?? "" }, set: { answers[question.id] = $0 })
                    if let options = question.options {
                        Picker(question.label, selection: value) { Text("Choose").tag(""); ForEach(options, id: \.self) { Text($0).tag($0) } }
                    } else { TextField(question.label, text: value, axis: .vertical).lineLimit(2...6) }
                }
            }
            Section("Service address") {
                TextField("Street address", text: $address).onChange(of: address) { _, _ in selected = nil; suggestions = [] }
                Button(lookupBusy ? "Searching…" : "Find address") { Task {
                    lookupBusy = true; defer { lookupBusy = false }
                    do { suggestions = try await session.api.request("locations/autocomplete", query: [.init(name: "q", value: address), .init(name: "sessionToken", value: addressSession)]) }
                    catch { self.error = error.localizedDescription }
                } }.disabled(lookupBusy || address.count < 3 || address.count > 200)
                ForEach(suggestions) { suggestion in
                    Button { selected = suggestion; suggestions = [] } label: { Text(suggestion.label) }
                }
                if let selected { Label(selected.label, systemImage: "checkmark.circle.fill").foregroundStyle(.blue) }
            }
            Section("Project contact") {
                TextField("US phone number", text: $phone).keyboardType(.phonePad)
                Picker("Share your number with matching professionals?", selection: $consent) {
                    Text("Choose").tag(""); Text("Yes, allow calls and texts").tag("yes"); Text("No, keep my number private").tag("no")
                }
            }
            Button("Post project") { Task { await submit() } }.disabled(!ready || session.busy).buttonStyle(.borderedProminent)
        }.navigationTitle("Post project").task { await load() }
    }
    private func load() async {
        do { forms = try await session.api.request("project-form"); error = nil }
        catch { self.error = error.localizedDescription }
    }
    private func submit() async {
        await session.perform {
            guard let selected else { return }
            var body: [String: Any] = ["title": title, "description": details, "category": category,
                "intake": answers.filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty },
                "placeId": selected.placeId, "address": selected.label, "propertyType": property, "urgency": timing,
                "budgetMin": NSNull(), "budgetMax": NSNull(), "contactPhone": phone, "contactConsent": consent == "yes"]
            let fingerprint = try JSONSerialization.data(withJSONObject: body, options: .sortedKeys)
            if lastPayload != fingerprint { requestKey = UUID().uuidString; lastPayload = fingerprint }
            body["clientKey"] = requestKey
            let _: EmptyResponse = try await session.api.request("projects", method: "POST", body: body)
            await session.refresh(); session.notice = "Your project has been posted."; dismiss()
        }
    }
}
