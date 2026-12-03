import SwiftUI
import PhotosUI

struct NativeBusinessView: View {
    @EnvironmentObject private var session: SessionStore
    private var pro: Professional? { session.workspace?.profiles?.first { $0.id == session.workspace?.user.id } }
    var body: some View {
        AplimeList {
            Section { NativeHero(title: "Your business on Aplime", subtitle: "Keep your services, availability, and portfolio ready for your next customer.", icon: "building.2.fill") }
            Section("Business setup") {
                if let pro {
                    ProfessionalRow(pro: pro)
                    LabeledContent("Marketplace review", value: (pro.reviewStatus ?? "draft").replacingOccurrences(of: "_", with: " ").capitalized)
                    if let note = pro.reviewNote, !note.isEmpty { Text(note) }
                    if let note = pro.suspensionNote, !note.isEmpty { Text(note).foregroundStyle(.red) }
                }
                ForEach(session.workspace?.discoveryRequirements ?? [], id: \.self) { Text($0).font(.footnote) }
                NavigationLink("Business details", destination: NativeBusinessEditor())
                if pro != nil {
                    NavigationLink("Logo, cover and work photos", destination: NativeBusinessImages())
                    NavigationLink("Services, availability and working hours", destination: NativePreferences())
                    NavigationLink("Identity verification", destination: NativeIdentity())
                    NavigationLink("Subscription", destination: NativeSubscriptionView())
                    Button("Submit business for review") { Task { await session.perform {
                        let _: EmptyResponse = try await session.api.request("profile/submit-review", method: "POST", body: [:])
                        await session.refresh(); session.notice = "Your business was submitted for review."
                    } } }.disabled(session.busy || ["pending", "approved"].contains(pro?.reviewStatus ?? ""))
                }
            }
        }.navigationTitle("My business").nativeErrors().refreshable { await session.refresh() }
    }
}

struct NativeAddressPicker: View {
    @EnvironmentObject private var session: SessionStore
    @Binding var placeID: String
    @Binding var selectedAddress: String
    @State private var query = ""
    @State private var options: [AddressSuggestion] = []
    @State private var token = UUID().uuidString
    @State private var error: String?
    @State private var busy = false
    var body: some View {
        if !selectedAddress.isEmpty { Label(selectedAddress, systemImage: "mappin.circle") }
        TextField("Search street address", text: $query).onChange(of: query) { _, _ in options = [] }
        Button(busy ? "Searching…" : "Find address") { Task {
            busy = true; defer { busy = false }
            let searched = query
            do {
                let result: [AddressSuggestion] = try await session.api.request("locations/autocomplete", query: [.init(name: "q", value: searched), .init(name: "sessionToken", value: token)])
                if query == searched { options = result; error = nil }
            } catch { self.error = error.localizedDescription }
        } }.disabled(busy || query.count < 3 || query.count > 200)
        ForEach(options) { option in
            Button(option.label) { placeID = option.placeId; selectedAddress = option.label; options = [] }
        }
        if let error { Text(error).font(.footnote).foregroundStyle(.red) }
    }
}

struct NativeBusinessEditor: View {
    struct PublicField { let key: String; let label: String }
    static let publicFields: [PublicField] = [
        ("legalName", "Legal name"), ("phone", "Business phone"), ("email", "Business email"),
        ("website", "Website"), ("city", "City"), ("state", "State"), ("serviceAreas", "Service areas"),
        ("specialties", "Specialties"), ("languages", "Languages"), ("hours", "Hours"),
        ("license", "License"), ("insurance", "Insurance"), ("qualifications", "Qualifications"),
        ("warranty", "Warranty"), ("cancellationPolicy", "Cancellation policy"),
        ("yearsExperience", "Years of experience"), ("teamSize", "Team size"), ("businessType", "Business type")
    ].map { PublicField(key: $0.0, label: $0.1) }
    struct FormInfo: Decodable {
        struct Field: Decodable, Identifiable { let key: String; let label: String; let required: Bool?; var id: String { key } }
        let categories: [String]; let fields: [Field]
    }
    @EnvironmentObject private var session: SessionStore
    @Environment(\.dismiss) private var dismiss
    @State private var form: FormInfo?
    @State private var business = ""
    @State private var category = "Handyman"
    @State private var bio = ""
    @State private var rate = ""
    @State private var radius = 25
    @State private var available = true
    @State private var details: [String: JSONValue] = [:]
    @State private var placeID = ""
    @State private var address = ""
    @State private var error: String?
    private var pro: Professional? { session.workspace?.profiles?.first { $0.id == session.workspace?.user.id } }
    var body: some View {
        AplimeForm {
            if let error { Text(error).foregroundStyle(.red); Button("Retry") { Task { await load() } } }
            Section("Your business") {
                TextField("Business name", text: $business)
                Picker("Primary service", selection: $category) { ForEach(form?.categories ?? [], id: \.self) { Text($0).tag($0) } }
                TextField("About your business", text: $bio, axis: .vertical).lineLimit(4...10)
                TextField("Starting hourly rate ($)", text: $rate).keyboardType(.decimalPad)
                Stepper("Service radius: \(radius) miles", value: $radius, in: 1...100)
                Toggle("Available for projects", isOn: $available)
            }
            Section("Private business location") { NativeAddressPicker(placeID: $placeID, selectedAddress: $address) }
            Section("Public business information") {
                ForEach(form?.fields ?? []) { field in
                    TextField(field.label, text: Binding(get: { details[field.key]?.text ?? "" }, set: { details[field.key] = .string($0) }), axis: .vertical).lineLimit(1...5)
                }
                TextField("Years of experience (optional)", text: numberField("yearsExperience")).keyboardType(.numberPad)
                TextField("Team size (optional)", text: numberField("teamSize")).keyboardType(.numberPad)
                Picker("Business type", selection: Binding(get: { details["businessType"]?.text ?? "" }, set: { if $0.isEmpty { details.removeValue(forKey: "businessType") } else { details["businessType"] = .string($0) } })) {
                    Text("Not specified").tag("")
                    ForEach(["Sole proprietor", "LLC", "Corporation", "Partnership", "Other"], id: \.self) { Text($0).tag($0) }
                }
                Text("License, insurance and qualifications are self-reported. Identity verification is a separate step.").font(.footnote)
            }
            Button("Save business details") { Task { await session.perform {
                let _: EmptyResponse = try await session.api.request("profile", method: "PUT", body: [
                    "business": business, "category": category, "bio": bio, "rate": Double(rate) ?? 0,
                    "serviceRadiusMiles": radius, "available": available, "availability": pro?.availability ?? ["Mon", "Tue", "Wed", "Thu", "Fri"],
                    "placeId": placeID, "address": address, "details": details.mapValues(\.value)
                ])
                await session.refresh(); dismiss()
            } } }.disabled(session.busy || form == nil || business.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || placeID.isEmpty || Double(rate) == nil)
        }.navigationTitle("Business details").nativeErrors().task {
            if let pro { business = pro.business; category = pro.category; bio = pro.bio; rate = String(pro.rate); radius = pro.serviceRadiusMiles ?? 25; available = pro.available ?? true; details = pro.details ?? [:]; placeID = pro.placeId ?? ""; address = pro.address ?? "" }
            await load()
        }
    }
    private func load() async { do { form = try await session.api.request("business-form"); error = nil } catch { self.error = error.localizedDescription } }
    private func numberField(_ key: String) -> Binding<String> {
        Binding(get: { if case .number(let value) = details[key] { return String(Int(value)) }; return details[key]?.text ?? "" }, set: {
            if $0.isEmpty { details.removeValue(forKey: key) }
            else if let value = Int($0) { details[key] = .number(Double(value)) }
            else { details[key] = .string($0) }
        })
    }
}

struct NativePreferences: View {
    @EnvironmentObject private var session: SessionStore
    @State private var forms: [ServiceForm] = []
    @State private var services: Set<String> = []
    @State private var hours: [String: Professional.Hours] = [:]
    @State private var radius = 25
    @State private var available = true
    @State private var zone = "America/New_York"
    private let days = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    var body: some View {
        AplimeForm {
            Section("Project preferences") {
                Toggle("Available for new projects", isOn: $available)
                Stepper("Within \(radius) miles", value: $radius, in: 1...100)
                ForEach(forms) { item in
                    Toggle(item.category, isOn: Binding(get: { services.contains(item.category) }, set: { if $0 { services.insert(item.category) } else { services.remove(item.category) } }))
                }
            }
            Section("Call availability") {
                Picker("Time zone", selection: $zone) { ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { Text($0).tag($0) } }
                ForEach(days, id: \.self) { day in
                    Toggle(day, isOn: Binding(get: { hours[day] != nil }, set: { hours[day] = $0 ? .init(start: "09:00", end: "17:00") : nil }))
                    if hours[day] != nil {
                        HStack {
                            TextField("Start HH:MM", text: Binding(get: { hours[day]?.start ?? "" }, set: { hours[day]?.start = $0 })).keyboardType(.numbersAndPunctuation)
                            TextField("End HH:MM", text: Binding(get: { hours[day]?.end ?? "" }, set: { hours[day]?.end = $0 })).keyboardType(.numbersAndPunctuation)
                        }
                    }
                }
            }
            Button("Save preferences") { Task { await session.perform {
                let _: EmptyResponse = try await session.api.request("profile/preferences", method: "PUT", body: ["serviceCategories": services.sorted(), "serviceRadiusMiles": radius, "available": available, "timeZone": zone, "weeklyHours": hours.mapValues { ["start": $0.start, "end": $0.end] }])
                await session.refresh(); session.notice = "Preferences saved."
            } } }.disabled(session.busy || services.isEmpty || forms.isEmpty)
        }.navigationTitle("Project preferences").nativeErrors().task {
            if let pro = session.workspace?.profiles?.first(where: { $0.id == session.workspace?.user.id }) {
                services = Set(pro.serviceCategories ?? [pro.category]); hours = pro.weeklyHours ?? [:]; radius = pro.serviceRadiusMiles ?? 25; available = pro.available ?? true; zone = pro.timeZone ?? zone
            }
            await session.perform { forms = try await session.api.request("project-form") }
        }
    }
}

struct NativeBusinessImages: View {
    @EnvironmentObject private var session: SessionStore
    @State private var slot = "logo"
    @State private var selection: PhotosPickerItem?
    @State private var removal: Professional.Photo?
    @State private var pendingData: Data?
    @State private var pendingSlot = ""
    @State private var pendingID: String?
    private var images: [Professional.Photo] { session.workspace?.profiles?.first { $0.id == session.workspace?.user.id }?.images ?? [] }
    var body: some View {
        AplimeList {
            Section("Branding and portfolio") {
                Text("Save your business first. Updated portfolio images follow the same marketplace review process as the website.").font(.footnote)
                Picker("Image position", selection: $slot) { Text("Logo").tag("logo"); Text("Cover").tag("cover"); ForEach(1...30, id: \.self) { Text("Work photo \($0)").tag("work-\($0)") } }
                PhotosPicker(selection: $selection, matching: .images) { Label("Upload or replace photo", systemImage: "photo.badge.plus") }.disabled(session.busy)
                if pendingData != nil {
                    Button("Retry uploading selected photo") { Task { await session.perform { try await uploadPending() } } }.disabled(session.busy)
                    Text("The selected photo stays available for retry while this screen is open.").font(.footnote)
                }
                ForEach(images) { photo in
                    Text(photo.slot.capitalized).font(.headline); NativeRemotePhoto(path: photo.url)
                    Button("Remove photo", role: .destructive) { removal = photo }.disabled(session.busy)
                }
            }
        }.navigationTitle("Business photos").nativeErrors()
            .onChange(of: selection) { _, value in guard let value else { return }; let selectedSlot = slot; Task { await session.perform {
                pendingData = try await NativeImages.jpeg(value); pendingSlot = selectedSlot; pendingID = nil
                selection = nil
                try await uploadPending()
            } } }
            .confirmationDialog("Remove business photo?", isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } }), titleVisibility: .visible) {
                Button("Remove", role: .destructive) { Task { await session.perform {
                    guard let photo = removal else { return }
                    let _: EmptyResponse = try await session.api.request("profile/images/\(photo.slot)", method: "DELETE", body: ["imageId": photo.id])
                    removal = nil; await session.refresh()
                } } }
            }
    }
    private func uploadPending() async throws {
        guard let data = pendingData else { return }
        // A response can be lost after upload/completion. Complete the original
        // reservation first; never replace a successfully published image twice.
        if let id = pendingID {
            do {
                let _: EmptyResponse = try await session.api.request("profile/images/\(id)/complete", method: "POST", body: [:])
                pendingData = nil; pendingID = nil; await session.refresh(); return
            } catch let error as APIError where [400, 404, 409, 500].contains(error.status) {
                // The content did not finish. Reserving this same slot restores
                // its original byte count before retrying the sanitized upload.
            }
        }
        struct Created: Decodable { let id: String }
        let result: Created = try await session.api.request("profile/images", method: "POST", body: ["slot": pendingSlot, "name": "Business photo.jpg", "contentType": "image/jpeg", "size": data.count, "transport": "api"])
        pendingID = result.id
        let _: EmptyResponse = try await session.api.request("profile/images/\(result.id)/content", method: "PUT", imageData: data)
        let _: EmptyResponse = try await session.api.request("profile/images/\(result.id)/complete", method: "POST", body: [:])
        pendingData = nil; pendingID = nil; await session.refresh()
    }

}

struct NativeIdentity: View {
    struct State: Decodable { let status: String; let message: String?; let url: String? }
    @EnvironmentObject private var session: SessionStore
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @SwiftUI.State private var state: State?
    var body: some View {
        AplimeForm {
            Text("Verify your identity securely with Stripe. Aplime receives the verification result; never send identity documents through chat.")
            if let state { LabeledContent("Status", value: state.status.replacingOccurrences(of: "_", with: " ").capitalized); if let message = state.message { Text(message) } }
            if state?.status != "verified" && state?.status != "processing" {
                Button("Start or continue verification") { Task { await session.perform {
                    let result: State = try await session.api.request("profile/identity", method: "POST", body: [:])
                    state = result
                    if let value = result.url { try openStripe(value, open: openURL) }
                } } }.disabled(session.busy)
            }
            Button("Refresh status") { Task { await load() } }
            Text("Verification completes only after Stripe confirms the result. It does not verify licenses or insurance.").font(.footnote)
        }.navigationTitle("Identity verification").nativeErrors().task { await load() }
            .onChange(of: scenePhase) { _, value in if value == .active { Task { await load() } } }
    }
    private func load() async { await session.perform { state = try await session.api.request("profile/identity"); await session.refresh() } }
}

@MainActor func openStripe(_ value: String, open: OpenURLAction) throws {
    guard let url = URL(string: value), url.scheme == "https", let host = url.host,
          ["checkout.stripe.com", "billing.stripe.com", "verify.stripe.com"].contains(host), url.user == nil, url.password == nil else { throw URLError(.badURL) }
    open(url)
}
