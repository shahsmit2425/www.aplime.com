import SwiftUI

func nativeDate(_ value: String) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let date = formatter.date(from: value) ?? ISO8601DateFormatter().date(from: value)
    return date?.formatted(date: .abbreviated, time: .shortened) ?? value
}

func cents(_ value: String) -> Int? {
    guard value.range(of: "^[0-9]+(?:\\.[0-9]{1,2})?$", options: .regularExpression) != nil else { return nil }
    guard let amount = Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")), amount >= 0, amount <= 100000 else { return nil }
    let raw = amount * 100
    var rounded = Decimal(); var copy = raw
    NSDecimalRound(&rounded, &copy, 0, .plain)
    guard raw == rounded else { return nil }
    return NSDecimalNumber(decimal: raw).intValue
}

func nativeMoney(_ cents: Int) -> String { (Double(cents) / 100).formatted(.currency(code: "USD")) }

func nativeParseDate(_ value: String) -> Date? {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.date(from: value) ?? ISO8601DateFormatter().date(from: value)
}

/// Time for today, "Yesterday", otherwise a short date; for list rows.
func nativeShortDate(_ value: String) -> String {
    guard let date = nativeParseDate(value) else { return "" }
    if Calendar.current.isDateInToday(date) { return date.formatted(date: .omitted, time: .shortened) }
    if Calendar.current.isDateInYesterday(date) { return "Yesterday" }
    return date.formatted(.dateTime.month(.abbreviated).day())
}

/// Editable dollars for a stored amount, in the form `cents(_:)` accepts.
func nativeAmountText(_ cents: Int) -> String {
    cents % 100 == 0 ? String(cents / 100) : String(format: "%.2f", Double(cents) / 100)
}

/// Converts between a time picker and the API's 24-hour "HH:mm" strings.
enum NativeClock {
    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
    static func date(_ text: String) -> Date { formatter.date(from: text) ?? formatter.date(from: "09:00") ?? Date() }
    static func text(_ date: Date) -> String { formatter.string(from: date) }
}

struct NativeErrors: ViewModifier {
    @EnvironmentObject private var session: SessionStore
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom) {
            if let error = session.error {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(NativePalette.danger).accessibilityHidden(true)
                    Text(error).font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                    Button("Dismiss") { session.error = nil }.font(.footnote.weight(.semibold))
                }
                .padding(14).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(NativePalette.border))
                .padding(.horizontal, 16).padding(.bottom, 8).accessibilityElement(children: .contain)
            }
        }
    }
}
extension View { func nativeErrors() -> some View { modifier(NativeErrors()) } }

struct NativeQuoteEditor: View {
    @EnvironmentObject private var session: SessionStore
    @Environment(\.dismiss) private var dismiss
    let project: Project
    @State private var labor = ""
    @State private var materials = "0"
    @State private var details = ""
    @State private var exclusions = ""
    @State private var days = ""
    @State private var timeline = ""
    @State private var assessment = false
    @State private var hasExpiry = false
    @State private var expires = Date().addingTimeInterval(7 * 86400)
    private var total: Int? {
        guard let laborCents = cents(labor), let materialCents = cents(materials) else { return nil }
        return laborCents + materialCents
    }
    var body: some View {
        AplimeForm {
            Section { NativeHero(title: project.title, subtitle: project.category + " · " + project.zip) }
            Section {
                Toggle(isOn: $assessment) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Assessment required before pricing").foregroundStyle(NativePalette.ink)
                        Text("The customer sees “Price pending assessment” until you revise this estimate with a price.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            if !assessment {
                Section {
                    HStack(alignment: .top, spacing: 16) {
                        NativeInput("Labor ($)", text: $labor, prompt: "0.00").keyboardType(.decimalPad)
                        Divider()
                        NativeInput("Materials ($)", text: $materials, prompt: "0.00").keyboardType(.decimalPad)
                    }
                    HStack(alignment: .firstTextBaseline) {
                        Text("Estimate total").font(.headline).foregroundStyle(NativePalette.ink)
                        Spacer(minLength: 8)
                        Text(total.map(nativeMoney) ?? "—").font(.title3.weight(.bold)).monospacedDigit().foregroundStyle(total == nil ? Color.secondary : NativePalette.ink)
                    }.padding(.vertical, 2).accessibilityElement(children: .combine)
                } header: { Text("Price") } footer: { Text("The total must be at least $1.00.") }
                Section {
                    NativeInput("Estimated days to finish", text: $days, prompt: "e.g. 3").keyboardType(.numberPad)
                    Toggle("Estimate expires", isOn: $hasExpiry)
                    if hasExpiry { DatePicker("Valid until", selection: $expires, in: Date()...) }
                } header: { Text("Schedule") } footer: { Text("Enter the estimated days or describe the timeline below.") }
            }
            Section("Scope") {
                NativeInput("Work included", text: $details, prompt: "Describe the work this estimate covers.", lines: 3...8)
                NativeInput("Exclusions", text: $exclusions, prompt: "Anything this estimate does not cover.", lines: 2...6)
                NativeInput("Timeline", text: $timeline, prompt: "When you can start and how long it will take.", lines: 1...4)
            }
            Section { Button("Submit estimate") { Task { await session.perform {
                guard let current = ((session.workspace?.projects ?? []) + (session.workspace?.leads ?? [])).first(where: { $0.id == project.id }), let version = current.version else { return }
                let _: EmptyResponse = try await session.api.request("projects/\(project.id)/actions", method: "POST", body: [
                    "type": "quote", "expectedVersion": version, "assessmentRequired": assessment,
                    "laborAmount": assessment ? 0 : cents(labor) ?? 0, "materialsAmount": assessment ? 0 : cents(materials) ?? 0,
                    "estimatedDays": !assessment ? (Int(days).map { $0 as Any } ?? NSNull()) : NSNull(),
                    "description": details, "exclusions": exclusions, "timeline": timeline,
                    "expiresAt": !assessment && hasExpiry ? ISO8601DateFormatter().string(from: expires) as Any : NSNull()
                ])
                await session.refresh(); dismiss()
            } } }.disabled(session.busy || (!assessment && (cents(labor) == nil || cents(materials) == nil || (cents(labor) ?? 0) + (cents(materials) ?? 0) < 100 || (Int(days) == nil && timeline.isEmpty))) || details.count > 2000 || exclusions.count > 2000 || timeline.count > 300).nativePrimaryAction() }
        }.navigationTitle("Your estimate").navigationBarTitleDisplayMode(.inline).nativeErrors().onAppear {
            if let quote = session.workspace?.quotes?.first(where: { $0.projectId == project.id && $0.proId == session.workspace?.user.id }) {
                labor = (quote.laborAmount ?? 0) == 0 ? "" : nativeAmountText(quote.laborAmount ?? 0); materials = nativeAmountText(quote.materialsAmount ?? 0)
                details = quote.description; exclusions = quote.exclusions; timeline = quote.timeline
                days = quote.estimatedDays.map(String.init) ?? ""; assessment = quote.assessmentRequired ?? false
                if let raw = quote.expiresAt {
                    let formatter = ISO8601DateFormatter(); formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                    if let date = formatter.date(from: raw) ?? ISO8601DateFormatter().date(from: raw) { hasExpiry = true; expires = date }
                }
            }
        }
    }
}

struct NativeEstimateHistory: View {
    @EnvironmentObject private var session: SessionStore
    var body: some View {
        AplimeList {
            let estimates = session.workspace?.quotes ?? []
            ForEach(estimates) { estimate in
                Section(estimate.projectTitle ?? "Project estimate") {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if let amount = estimate.amount { Text(nativeMoney(amount)).font(.title3.bold()).monospacedDigit().foregroundStyle(NativePalette.ink) }
                        else { Text("Price pending assessment").font(.headline).foregroundStyle(NativePalette.ink) }
                        Spacer(minLength: 8)
                        NativeBadge(title: estimate.status.capitalized, status: estimate.status)
                    }
                    if !estimate.description.isEmpty { Text(estimate.description) }
                    if !estimate.timeline.isEmpty { Text(estimate.timeline).foregroundStyle(.secondary) }
                    if let project = ((session.workspace?.projects ?? []) + (session.workspace?.leads ?? [])).first(where: { $0.id == estimate.projectId }) {
                        NavigationLink { ProjectDetailView(project: project) } label: { NativeRowLabel("View project and estimate", icon: "doc.text.magnifyingglass") }
                    }
                }
            }
            if estimates.isEmpty { ContentUnavailableView("No estimates yet", systemImage: "doc.text", description: Text("Estimates you submit will appear here.")) }
        }.navigationTitle("Estimate history").refreshable { await session.refresh() }
    }
}
