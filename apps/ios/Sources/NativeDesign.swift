import SwiftUI

// Shared presentation only: authorization and workflow state remain server-owned.
enum NativePalette {
    static let blue = Color(red: 0.024, green: 0.294, blue: 1)
    static let canvas = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.055, green: 0.065, blue: 0.11, alpha: 1) : UIColor(red: 0.965, green: 0.976, blue: 1, alpha: 1) })
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)
    static let ink = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .label : UIColor(red: 0.04, green: 0.06, blue: 0.23, alpha: 1) })
    static let border = Color.primary.opacity(0.10)
    static let navy = Color(red: 0.035, green: 0.059, blue: 0.259)
    static let teal = Color(red: 0, green: 0.792, blue: 0.733)
    static let fieldBorder = Color.primary.opacity(0.18)
    static let success = adaptive(light: UIColor(red: 0.024, green: 0.463, blue: 0.278, alpha: 1), dark: .systemGreen)
    static let warning = adaptive(light: UIColor(red: 0.576, green: 0.216, blue: 0.051, alpha: 1), dark: .systemOrange)
    static let danger = adaptive(light: UIColor(red: 0.706, green: 0.137, blue: 0.094, alpha: 1), dark: .systemRed)
    private static func adaptive(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
}

// Rows share one grouped container per section, separated by hairlines, as in the system apps.
struct AplimeList<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        List { content().listRowSeparatorTint(NativePalette.border) }
            .listStyle(.insetGrouped).listSectionSpacing(20).headerProminence(.increased)
            .scrollContentBackground(.hidden).background(NativePalette.canvas)
            .tint(NativePalette.blue)
    }
}

struct AplimeForm<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        Form { content().listRowSeparatorTint(NativePalette.border) }
            .formStyle(.grouped).listSectionSpacing(20)
            .scrollContentBackground(.hidden).background(NativePalette.canvas)
            .tint(NativePalette.blue)
    }
}

extension View {
    /// Places content directly on the canvas instead of inside a grouped row.
    func nativeBareRow() -> some View {
        listRowBackground(Color.clear).listRowInsets(EdgeInsets()).listRowSeparator(.hidden)
    }
}

struct NativePrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).frame(maxWidth: .infinity).frame(minHeight: 50)
            .foregroundStyle(.white)
            .background(NativePalette.blue.opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.35), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct NativeBadge: View {
    let title: String
    var status: String? = nil
    private var tone: Color {
        switch (status ?? title).lowercased().replacingOccurrences(of: " ", with: "_") {
        case "booked", "in_progress", "confirmed", "accepted", "active", "completed", "paid", "verified": return NativePalette.success
        case "paused", "pending", "proposed", "past_due", "incomplete": return NativePalette.warning
        case "disputed", "declined", "rejected", "expired": return NativePalette.danger
        case "cancelled", "canceled", "withdrawn", "archived": return Color.secondary
        default: return NativePalette.blue
        }
    }
    var body: some View {
        Text(title).font(.caption.weight(.semibold)).foregroundStyle(tone)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(tone.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
    }
}

/// Screen introduction placed on the canvas above the first group.
struct NativeHero: View {
    let title: String
    let subtitle: String
    var status: String? = nil
    var statusLabel: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.title2.weight(.bold)).foregroundStyle(NativePalette.ink).fixedSize(horizontal: false, vertical: true)
            if !subtitle.isEmpty { Text(subtitle).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            if let statusLabel { NativeBadge(title: statusLabel, status: status).padding(.top, 4) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
        .nativeBareRow()
    }
}

struct NativeMetric: View {
    let value: Int
    let title: String
    let icon: String
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.body.weight(.medium)).foregroundStyle(NativePalette.blue)
                .frame(width: 36, height: 36).background(NativePalette.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 0) {
                Text(value.formatted()).font(.title3.bold()).monospacedDigit().foregroundStyle(NativePalette.ink)
                Text(title).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(NativePalette.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(NativePalette.border))
            .accessibilityElement(children: .combine)
    }
}

struct NativeAvatar: View {
    let name: String
    var size: CGFloat = 44
    var onDark = false
    private var initials: String {
        let letters = name.split(separator: " ").prefix(2).compactMap { $0.first }.map { String($0) }.joined().uppercased()
        return letters.isEmpty ? "?" : letters
    }
    var body: some View {
        Text(initials).font(.system(size: size * 0.38, weight: .semibold)).foregroundStyle(onDark ? Color.white : NativePalette.blue)
            .frame(width: size, height: size).background(onDark ? Color.white.opacity(0.16) : NativePalette.blue.opacity(0.12), in: Circle())
            .accessibilityHidden(true)
    }
}

/// Row label with the brand-colored symbol used by navigation rows.
struct NativeRowLabel: View {
    let title: String
    let icon: String
    init(_ title: String, icon: String) { self.title = title; self.icon = icon }
    var body: some View {
        Label { Text(title) } icon: { Image(systemName: icon).foregroundStyle(NativePalette.blue) }
    }
}

struct NativeOption: Hashable {
    let value: String
    let title: String
}

/// Single choice with the question above its answer, so long questions never squeeze the value.
struct NativeChoice: View {
    let label: String
    @Binding var selection: String
    let options: [NativeOption]
    private var current: String { options.first { $0.value == selection }?.title ?? selection }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Menu {
                Picker(label, selection: $selection) { ForEach(options, id: \.self) { Text($0.title).tag($0.value) } }
            } label: {
                HStack(spacing: 8) {
                    Text(current).foregroundStyle(selection.isEmpty ? Color.secondary : NativePalette.ink).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(NativePalette.blue)
                }.frame(minHeight: 32).contentShape(Rectangle())
            }.accessibilityLabel(label).accessibilityValue(current)
        }.padding(.vertical, 2)
    }
}

// MARK: Website identity

/// The Aplime house mark, drawn from the same paths as the website logo.
struct AplimeMark: View {
    var size: CGFloat = 32
    var onDark = false
    var body: some View {
        Canvas { context, canvas in
            let scale = canvas.width / 64
            let style = StrokeStyle(lineWidth: 7 * scale, lineJoin: .round)
            var left = Path()
            left.move(to: CGPoint(x: 8 * scale, y: 53 * scale))
            left.addLine(to: CGPoint(x: 8 * scale, y: 29 * scale))
            left.addLine(to: CGPoint(x: 32 * scale, y: 9 * scale))
            var right = Path()
            right.move(to: CGPoint(x: 32 * scale, y: 9 * scale))
            right.addLine(to: CGPoint(x: 56 * scale, y: 29 * scale))
            right.addLine(to: CGPoint(x: 56 * scale, y: 53 * scale))
            var base = Path()
            base.move(to: CGPoint(x: 23 * scale, y: 53 * scale))
            base.addLine(to: CGPoint(x: 42 * scale, y: 53 * scale))
            context.stroke(left, with: .color(NativePalette.teal), style: style)
            context.stroke(right, with: .color(onDark ? Color.white : NativePalette.blue), style: style)
            context.stroke(base, with: .color(NativePalette.teal), style: style)
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct AplimeWordmark: View {
    var onDark = false
    var body: some View {
        HStack(spacing: 8) {
            AplimeMark(size: 30, onDark: onDark)
            Text("Aplime").font(.title2.weight(.bold)).foregroundStyle(onDark ? Color.white : NativePalette.ink)
        }.accessibilityElement(children: .combine)
    }
}

/// Navy panel with the blue and teal glows used on the website's sign-in and call-to-action areas.
struct NativeBrandBackground: View {
    var body: some View {
        ZStack {
            NativePalette.navy
            RadialGradient(colors: [NativePalette.blue.opacity(0.72), Color.clear], center: UnitPoint(x: 0.1, y: 0.06), startRadius: 0, endRadius: 280)
            RadialGradient(colors: [NativePalette.teal.opacity(0.32), Color.clear], center: UnitPoint(x: 0.98, y: 0.98), startRadius: 0, endRadius: 240)
        }
        .overlay(alignment: .topTrailing) {
            Circle().stroke(Color.white.opacity(0.14), lineWidth: 1).frame(width: 230, height: 230).offset(x: 95, y: -115)
        }
        .overlay(alignment: .topTrailing) {
            Circle().stroke(Color.white.opacity(0.05), lineWidth: 44).frame(width: 320, height: 320).offset(x: 140, y: -160)
        }
        .accessibilityHidden(true)
    }
}

extension View {
    /// White card with a hairline border and the soft blue shadow used across the website.
    func nativeCard(padding: CGFloat = 16) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .background(NativePalette.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(NativePalette.border))
            .shadow(color: NativePalette.blue.opacity(0.07), radius: 12, x: 0, y: 4)
    }
}

struct NativeSecondaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).frame(maxWidth: .infinity).frame(minHeight: 50)
            .foregroundStyle(NativePalette.ink.opacity(enabled ? 1 : 0.4))
            .background(NativePalette.surface.opacity(configuration.isPressed ? 0.6 : 1), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(NativePalette.fieldBorder))
            .contentShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// Label above a bordered input, matching the website's form fields.
struct NativeField<Content: View>: View {
    let label: String
    var help: String? = nil
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.subheadline.weight(.semibold)).foregroundStyle(NativePalette.ink)
            content().padding(.horizontal, 14).frame(minHeight: 52)
                .background(NativePalette.surface, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(NativePalette.fieldBorder))
            if let help { Text(help).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

struct NativePasswordField: View {
    let label: String
    @Binding var text: String
    var contentType: UITextContentType = .password
    var help: String? = nil
    @State private var visible = false
    var body: some View {
        NativeField(label: label, help: help) {
            HStack(spacing: 8) {
                Group {
                    if visible { TextField("", text: $text) } else { SecureField("", text: $text) }
                }.textContentType(contentType).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityLabel(label)
                Button { visible.toggle() } label: {
                    Image(systemName: visible ? "eye.slash" : "eye").foregroundStyle(.secondary).frame(width: 44, height: 44)
                }.buttonStyle(.plain).accessibilityLabel(visible ? "Hide password" : "Show password")
            }
        }
    }
}

/// Branded header followed by the form, used for sign-in, registration and account setup.
struct NativeAuthScreen<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 20) {
                    AplimeWordmark(onDark: true)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(title).font(.title.weight(.bold)).foregroundStyle(Color.white).fixedSize(horizontal: false, vertical: true)
                        Text(subtitle).font(.subheadline).foregroundStyle(Color.white.opacity(0.82)).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(24).frame(maxWidth: .infinity, alignment: .leading)
                .background(NativeBrandBackground()).clipShape(RoundedRectangle(cornerRadius: 20))
                VStack(alignment: .leading, spacing: 16) { content() }
            }
            .padding(16).frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
        .background(NativePalette.canvas).scrollDismissesKeyboard(.interactively).tint(NativePalette.blue)
    }
}

struct NativeChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(.semibold))
                .foregroundStyle(selected ? Color.white : NativePalette.ink)
                .padding(.horizontal, 14).frame(minHeight: 36)
                .background(selected ? NativePalette.blue : NativePalette.surface, in: Capsule())
                .overlay(Capsule().stroke(selected ? Color.clear : NativePalette.border))
                .contentShape(Capsule())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Section heading placed on the canvas, in the website's heading style.
struct NativeHeading: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title).font(.title3.weight(.bold)).foregroundStyle(NativePalette.ink).accessibilityAddTraits(.isHeader)
    }
}
