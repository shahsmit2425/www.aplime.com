import SwiftUI
import PhotosUI

struct NativeBusinessView: View {
    @EnvironmentObject private var session: SessionStore
    private var pro: Professional? { session.workspace?.profiles?.first { $0.id == session.workspace?.user.id } }
    var body: some View {
        AplimeList {
            if let pro {
                Section {
                    ProfessionalRow(pro: pro)
                    HStack {
                        Text("Marketplace review").foregroundStyle(NativePalette.ink)
                        Spacer(minLength: 8)
                        NativeBadge(title: (pro.reviewStatus ?? "draft").replacingOccurrences(of: "_", with: " ").capitalized, status: pro.reviewStatus ?? "draft")
                    }
                    if let note = pro.reviewNote, !note.isEmpty { NativeNote(text: note) }
                    if let note = pro.suspensionNote, !note.isEmpty { NativeNote(text: note, icon: "exclamationmark.triangle.fill", tone: NativePalette.danger) }
                }
            } else {
                Section { NativeHero(title: "Your business on Aplime", subtitle: "Keep your services, availability, and portfolio ready for your next customer.") }
            }
            if !(session.workspace?.discoveryRequirements ?? []).isEmpty {
                Section("Remaining setup steps") {
                    ForEach(session.workspace?.discoveryRequirements ?? [], id: \.self) { requirement in
                        Label { Text(requirement).font(.subheadline).foregroundStyle(NativePalette.ink) } icon: { Image(systemName: "circle").foregroundStyle(NativePalette.warning) }
                    }
                }
            }
            Section("Business setup") {
                NavigationLink { NativeBusinessEditor() } label: { NativeRowLabel("Business details", icon: "building.2", detail: pro == nil ? "Add your name, services and location." : "Name, rate, location and public information.") }
                if let pro {
                    NavigationLink { NativeBusinessImages() } label: { NativeRowLabel("Logo, cover and work photos", icon: "photo.on.rectangle", detail: (pro.images ?? []).isEmpty ? "No images uploaded yet." : "\((pro.images ?? []).count) uploaded") }
                    NavigationLink { NativePreferences() } label: { NativeRowLabel("Services and working hours", icon: "clock", detail: "\((pro.serviceCategories ?? [pro.category]).count) selected · within \(pro.serviceRadiusMiles ?? 25) miles") }
                    NavigationLink { NativeIdentity() } label: { NativeRowLabel("Identity verification", icon: "checkmark.shield", detail: pro.verified ? "Verified" : "Not verified") }
                    NavigationLink { NativeSubscriptionView() } label: { NativeRowLabel("Subscription", icon: "creditcard", detail: session.workspace?.membershipActive.map { $0 ? "Active" : "Not active" }) }
                }
            }
            if pro != nil {
                Section { Button("Submit business for review") { Task { await session.perform {
                    let _: EmptyResponse = try await session.api.request("profile/submit-review", method: "POST", body: [:])
                    await session.refresh(); session.notice = "Your business was submitted for review."
                } } }.disabled(session.busy || ["pending", "approved"].contains(pro?.reviewStatus ?? "")).nativePrimaryAction() }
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
        if !selectedAddress.isEmpty { NativeRowLabel(selectedAddress, icon: "mappin.circle.fill", tone: NativePalette.success, detail: "Selected address") }
        NativeInput("Search street address", text: $query, prompt: "Street, city and state").onChange(of: query) { _, _ in options = [] }
        Button { Task {
            busy = true; defer { busy = false }
            let searched = query
            do {
                let result: [AddressSuggestion] = try await session.api.request("locations/autocomplete", query: [.init(name: "q", value: searched), .init(name: "sessionToken", value: token)])
                if query == searched { options = result; error = nil }
            } catch { self.error = error.localizedDescription }
        } } label: { NativeRowLabel(busy ? "Searching…" : "Find address", icon: "magnifyingglass", action: true) }.disabled(busy || query.count < 3 || query.count > 200)
        ForEach(options) { option in
            Button { placeID = option.placeId; selectedAddress = option.label; options = [] } label: { NativeRowLabel(option.label, icon: "mappin.and.ellipse") }
        }
        if let error { Label(error, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(NativePalette.danger) }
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
            if let error {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(NativePalette.danger)
                    Button { Task { await load() } } label: { NativeRowLabel("Retry", icon: "arrow.clockwise", action: true) }
                }
            }
            Section("Your business") {
                NativeInput("Business name", text: $business)
                Picker("Primary service", selection: $category) { ForEach(form?.categories ?? [], id: \.self) { Text($0).tag($0) } }
                NativeInput("About your business", text: $bio, prompt: "Experience, specialties and what customers can expect.", lines: 4...10)
                NativeInput("Starting hourly rate ($)", text: $rate, prompt: "0.00").keyboardType(.decimalPad)
                Stepper("Service radius: \(radius) miles", value: $radius, in: 1...100)
                Toggle("Available for projects", isOn: $available)
            }
            Section("Private business location") { NativeAddressPicker(placeID: $placeID, selectedAddress: $address) }
            Section {
                ForEach(form?.fields ?? []) { field in
                    NativeInput(field.label, text: Binding(get: { details[field.key]?.text ?? "" }, set: { details[field.key] = .string($0) }), lines: 1...5)
                }
                NativeInput("Years of experience (optional)", text: numberField("yearsExperience")).keyboardType(.numberPad)
                NativeInput("Team size (optional)", text: numberField("teamSize")).keyboardType(.numberPad)
                Picker("Business type", selection: Binding(get: { details["businessType"]?.text ?? "" }, set: { if $0.isEmpty { details.removeValue(forKey: "businessType") } else { details["businessType"] = .string($0) } })) {
                    Text("Not specified").tag("")
                    ForEach(["Sole proprietor", "LLC", "Corporation", "Partnership", "Other"], id: \.self) { Text($0).tag($0) }
                }
            } header: { Text("Public business information") } footer: { Text("License, insurance and qualifications are self-reported. Identity verification is a separate step.") }
            Section { Button("Save business details") { Task { await session.perform {
                let _: EmptyResponse = try await session.api.request("profile", method: "PUT", body: [
                    "business": business, "category": category, "bio": bio, "rate": Double(rate) ?? 0,
                    "serviceRadiusMiles": radius, "available": available, "availability": pro?.availability ?? ["Mon", "Tue", "Wed", "Thu", "Fri"],
                    "placeId": placeID, "address": address, "details": details.mapValues(\.value)
                ])
                await session.refresh(); dismiss()
            } } }.disabled(session.busy || form == nil || business.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || placeID.isEmpty || Double(rate) == nil).nativePrimaryAction() }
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
    private let dayNames = ["Mon": "Monday", "Tue": "Tuesday", "Wed": "Wednesday", "Thu": "Thursday", "Fri": "Friday", "Sat": "Saturday", "Sun": "Sunday"]
    private var hoursValid: Bool { hours.values.allSatisfy { $0.start < $0.end } }
    private func time(_ day: String, _ part: WritableKeyPath<Professional.Hours, String>) -> Binding<Date> {
        Binding(get: { NativeClock.date(hours[day]?[keyPath: part] ?? "") }, set: { value in
            guard var entry = hours[day] else { return }
            entry[keyPath: part] = NativeClock.text(value)
            hours[day] = entry
        })
    }
    var body: some View {
        AplimeForm {
            Section("Project preferences") {
                Toggle("Available for new projects", isOn: $available)
                Stepper("Within \(radius) miles", value: $radius, in: 1...100)
            }
            Section {
                NativeFlow {
                    ForEach(forms) { item in
                        NativeChip(title: item.category, icon: NativeService.icon(item.category), selected: services.contains(item.category)) {
                            if services.contains(item.category) { services.remove(item.category) } else { services.insert(item.category) }
                        }
                    }
                }.padding(.vertical, 6)
            } header: { Text("Services you offer") } footer: { Text("Choose at least one service.") }
            Section {
                Picker("Time zone", selection: $zone) { ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { Text($0.replacingOccurrences(of: "_", with: " ")).tag($0) } }.pickerStyle(.navigationLink)
                ForEach(days, id: \.self) { day in
                    Toggle(dayNames[day] ?? day, isOn: Binding(get: { hours[day] != nil }, set: { hours[day] = $0 ? .init(start: "09:00", end: "17:00") : nil }))
                    if hours[day] != nil {
                        HStack(spacing: 8) {
                            Text("From").foregroundStyle(.secondary)
                            DatePicker((dayNames[day] ?? day) + " start time", selection: time(day, \.start), displayedComponents: .hourAndMinute).labelsHidden()
                            Spacer(minLength: 8)
                            Text("to").foregroundStyle(.secondary)
                            DatePicker((dayNames[day] ?? day) + " end time", selection: time(day, \.end), displayedComponents: .hourAndMinute).labelsHidden()
                        }
                    }
                }
            } header: { Text("Call availability") } footer: { Text(hoursValid ? "Call times are offered within these hours." : "Each end time must be later than its start time.") }
            Section { Button("Save preferences") { Task { await session.perform {
                let _: EmptyResponse = try await session.api.request("profile/preferences", method: "PUT", body: ["serviceCategories": services.sorted(), "serviceRadiusMiles": radius, "available": available, "timeZone": zone, "weeklyHours": hours.mapValues { ["start": $0.start, "end": $0.end] }])
                await session.refresh(); session.notice = "Preferences saved."
            } } }.disabled(session.busy || services.isEmpty || forms.isEmpty || !hoursValid).nativePrimaryAction() }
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
            Section {
                Picker("Image position", selection: $slot) { Text("Logo").tag("logo"); Text("Cover").tag("cover"); ForEach(1...30, id: \.self) { Text("Work photo \($0)").tag("work-\($0)") } }
                PhotosPicker(selection: $selection, matching: .images) { NativeRowLabel("Upload or replace photo", icon: "photo.badge.plus", action: true) }.disabled(session.busy)
                if pendingData != nil {
                    Button { Task { await session.perform { try await uploadPending() } } } label: { NativeRowLabel("Retry uploading selected photo", icon: "arrow.clockwise", detail: "The selected photo stays available while this screen is open.", action: true) }.disabled(session.busy)
                }
            } header: { Text("Branding and portfolio") } footer: { Text("Save your business first. Updated portfolio images follow the same marketplace review process as the website.") }
            ForEach(images) { photo in
                Section(photo.slot.replacingOccurrences(of: "-", with: " ").capitalized) {
                    NativeRemotePhoto(path: photo.url)
                    Button(role: .destructive) { removal = photo } label: { NativeRowLabel("Remove photo", icon: "trash", tone: NativePalette.danger, action: true) }.disabled(session.busy)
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
            Section { NativeHero(title: "Verify your identity", subtitle: "Verify your identity securely with Stripe. Aplime receives the verification result; never send identity documents through chat.") }
            if let state {
                Section {
                    HStack {
                        Text("Status").foregroundStyle(NativePalette.ink)
                        Spacer(minLength: 8)
                        NativeBadge(title: state.status.replacingOccurrences(of: "_", with: " ").capitalized, status: state.status)
                    }
                    if let message = state.message { Text(message).font(.subheadline) }
                }
            }
            if state?.status != "verified" && state?.status != "processing" {
                Section { Button("Start or continue verification") { Task { await session.perform {
                    let result: State = try await session.api.request("profile/identity", method: "POST", body: [:])
                    state = result
                    if let value = result.url { try openStripe(value, open: openURL) }
                } } }.disabled(session.busy).nativePrimaryAction() }
            }
            Section {
                Button { Task { await load() } } label: { NativeRowLabel("Refresh status", icon: "arrow.clockwise", action: true) }
            } footer: { Text("Verification completes only after Stripe confirms the result. It does not verify licenses or insurance.") }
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
