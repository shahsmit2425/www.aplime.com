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
    var body: some View {
        AplimeForm {
            Section("Estimate") {
                Toggle("Assessment required before pricing", isOn: $assessment)
                if !assessment {
                    NativeInput("Labor ($)", text: $labor, prompt: "0.00").keyboardType(.decimalPad)
                    NativeInput("Materials ($)", text: $materials, prompt: "0.00").keyboardType(.decimalPad)
                    NativeInput("Estimated days to finish", text: $days).keyboardType(.numberPad)
                    Toggle("Estimate expires", isOn: $hasExpiry)
                    if hasExpiry { DatePicker("Expiry", selection: $expires, in: Date()...) }
                }
            }
            Section("Scope") {
                NativeInput("Work included", text: $details, lines: 3...8)
                NativeInput("Exclusions", text: $exclusions, lines: 2...6)
                NativeInput("Timeline", text: $timeline, lines: 1...4)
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
        }.navigationTitle("Your estimate").nativeErrors().onAppear {
            if let quote = session.workspace?.quotes?.first(where: { $0.projectId == project.id && $0.proId == session.workspace?.user.id }) {
                labor = String(Double(quote.laborAmount ?? 0) / 100); materials = String(Double(quote.materialsAmount ?? 0) / 100)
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
                        if let amount = estimate.amount { Text((Double(amount) / 100).formatted(.currency(code: "USD"))).font(.title3.bold()).monospacedDigit().foregroundStyle(NativePalette.ink) }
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
