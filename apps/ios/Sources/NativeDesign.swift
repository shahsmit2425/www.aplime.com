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
    static let amber = Color(red: 0.96, green: 0.62, blue: 0.04)
    private static func adaptive(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
}

// Rows share one grouped container per section, separated by hairlines, as in the system apps.
struct AplimeList<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        List { content().listRowSeparatorTint(NativePalette.border) }
            .listStyle(.insetGrouped).nativeGroupedChrome()
    }
}

struct AplimeForm<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        Form { content().listRowSeparatorTint(NativePalette.border) }
            .formStyle(.grouped).nativeGroupedChrome().scrollDismissesKeyboard(.interactively)
    }
}

extension View {
    /// Places content directly on the canvas instead of inside a grouped row.
    func nativeBareRow() -> some View {
        listRowBackground(Color.clear).listRowInsets(EdgeInsets()).listRowSeparator(.hidden)
    }
    /// Full-width primary action on the canvas; place it in its own section.
    func nativePrimaryAction() -> some View {
        buttonStyle(NativePrimaryButton()).nativeBareRow()
    }
    fileprivate func nativeGroupedChrome() -> some View {
        listSectionSpacing(24).headerProminence(.increased)
            .contentMargins(.bottom, 24, for: .scrollContent)
            .scrollContentBackground(.hidden).background(NativePalette.canvas)
            .tint(NativePalette.blue)
    }
}

struct NativePrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).multilineTextAlignment(.center)
            .padding(.horizontal, 16).frame(maxWidth: .infinity).frame(minHeight: 54)
            .foregroundStyle(enabled ? Color.white : Color.secondary)
            .background(enabled ? NativePalette.blue : Color.primary.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1).scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct NativeBadge: View {
    let title: String
    var status: String? = nil
    private var tone: Color {
        switch (status ?? title).lowercased().replacingOccurrences(of: " ", with: "_") {
        case "booked", "in_progress", "confirmed", "accepted", "active", "completed", "paid", "verified", "approved", "trialing": return NativePalette.success
        case "paused", "pending", "proposed", "past_due", "incomplete", "processing": return NativePalette.warning
        case "disputed", "declined", "rejected", "expired", "unpaid", "suspended": return NativePalette.danger
        case "cancelled", "canceled", "withdrawn", "archived", "closed", "resolved", "draft": return Color.secondary
        default: return NativePalette.blue
        }
    }
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(tone).frame(width: 6, height: 6)
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(tone)
        }
        .padding(.horizontal, 9).padding(.vertical, 4)
        .background(tone.opacity(0.12), in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

/// Screen introduction placed on the canvas above the first group.
struct NativeHero: View {
    let title: String
    let subtitle: String
    var status: String? = nil
    var statusLabel: String? = nil
    var subtitleLines: Int? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let statusLabel { NativeBadge(title: statusLabel, status: status) }
            Text(title).font(.title2.weight(.bold)).foregroundStyle(NativePalette.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if !subtitle.isEmpty { Text(subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(subtitleLines).fixedSize(horizontal: false, vertical: true) }
        }
        // Inset past the grouped row's rounded mask, which clips glyphs placed at its edge.
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 4)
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

struct NativeIconTile: View {
    let icon: String
    var tone: Color = NativePalette.blue
    var size: CGFloat = 32
    var body: some View {
        Image(systemName: icon).font(.system(size: size * 0.48, weight: .semibold)).foregroundStyle(tone)
            .frame(width: size, height: size)
            .background(tone.opacity(0.12), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Row label with a tinted symbol tile. Navigation rows keep ink titles; `action` rows take the tone.
struct NativeRowLabel: View {
    @Environment(\.isEnabled) private var enabled
    let title: String
    let icon: String
    let tone: Color
    let detail: String?
    let action: Bool
    init(_ title: String, icon: String, tone: Color = NativePalette.blue, detail: String? = nil, action: Bool = false) {
        self.title = title; self.icon = icon; self.tone = tone; self.detail = detail; self.action = action
    }
    var body: some View {
        HStack(spacing: 12) {
            NativeIconTile(icon: icon, tone: tone)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(action ? tone : NativePalette.ink).multilineTextAlignment(.leading)
                if let detail, !detail.isEmpty {
                    Text(detail).font(.footnote).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2).opacity(enabled ? 1 : 0.45).contentShape(Rectangle())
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
            Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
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
            .background(NativePalette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(NativePalette.border))
            .shadow(color: NativePalette.blue.opacity(0.08), radius: 16, x: 0, y: 6)
    }
}

struct NativeSecondaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).multilineTextAlignment(.center)
            .padding(.horizontal, 16).frame(maxWidth: .infinity).frame(minHeight: 54)
            .foregroundStyle(NativePalette.ink.opacity(enabled ? 1 : 0.4))
            .background(NativePalette.surface.opacity(configuration.isPressed ? 0.6 : 1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(NativePalette.fieldBorder))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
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
            content().padding(.horizontal, 16).frame(minHeight: 54)
                .background(NativePalette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(NativePalette.fieldBorder))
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
    var icon: String? = nil
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.footnote.weight(.semibold)) }
                Text(title).font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(selected ? Color.white : NativePalette.ink)
            .padding(.horizontal, 14).frame(minHeight: 38)
            .background(selected ? NativePalette.blue : NativePalette.blue.opacity(0.08), in: Capsule())
            .overlay(Capsule().stroke(selected ? Color.clear : NativePalette.blue.opacity(0.14)))
            .contentShape(Capsule())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Read-only capsule for short facts such as offered services.
struct NativeTag: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title).font(.subheadline.weight(.medium)).foregroundStyle(NativePalette.ink)
            .padding(.horizontal, 12).frame(minHeight: 32)
            .background(NativePalette.blue.opacity(0.08), in: Capsule())
    }
}

struct NativeFlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let result = arrange(subviews, width: width)
        return CGSize(width: width.isFinite ? width : result.width, height: result.height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(subviews, width: bounds.width)
        for index in subviews.indices {
            let frame = result.frames[index]
            subviews[index].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(width: frame.width, height: frame.height))
        }
    }
    private func arrange(_ subviews: Subviews, width: CGFloat) -> (frames: [CGRect], width: CGFloat, height: CGFloat) {
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var used: CGFloat = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            if size.width > width { size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if x > 0 && x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            frames.append(CGRect(x: x, y: y, width: size.width, height: size.height))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            used = max(used, x - spacing)
        }
        return (frames, used, y + rowHeight)
    }
}

/// Wraps short items such as chips onto as many lines as they need.
struct NativeFlow<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var content: () -> Content
    var body: some View {
        NativeFlowLayout(spacing: spacing).callAsFunction { content() }
    }
}

/// Text input with its label kept visible above the value.
struct NativeInput: View {
    let label: String
    @Binding var text: String
    let prompt: String
    let lines: ClosedRange<Int>?
    @FocusState private var focused: Bool
    init(_ label: String, text: Binding<String>, prompt: String = "", lines: ClosedRange<Int>? = nil) {
        self.label = label; self._text = text; self.prompt = prompt; self.lines = lines
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption.weight(.medium)).foregroundStyle(focused ? NativePalette.blue : Color.secondary)
                .fixedSize(horizontal: false, vertical: true).accessibilityHidden(true)
            Group {
                if let lines { TextField(prompt, text: $text, axis: .vertical).lineLimit(lines) }
                else { TextField(prompt, text: $text) }
            }.focused($focused).accessibilityLabel(label)
        }
        .padding(.vertical, 3).frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle()).onTapGesture { focused = true }
    }
}

/// Single choice shown as wrapping chips, for short option lists.
struct NativeChipPicker: View {
    let label: String
    @Binding var selection: String
    let options: [NativeOption]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
            NativeFlow {
                ForEach(options, id: \.self) { option in
                    NativeChip(title: option.title, selected: selection == option.value) { selection = option.value }
                }
            }
        }.padding(.vertical, 4)
    }
}

/// Radio-style row for mutually exclusive choices that need an explanation.
struct NativeOptionRow: View {
    let title: String
    var detail: String? = nil
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.title3)
                    .foregroundStyle(selected ? NativePalette.blue : Color.secondary.opacity(0.6))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(NativePalette.ink).multilineTextAlignment(.leading)
                    if let detail { Text(detail).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.leading) }
                }
                Spacer(minLength: 0)
            }.padding(.vertical, 2).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Label above its value, so long values wrap instead of being squeezed beside the label.
struct NativeDetail: View {
    let label: String
    let value: String
    let icon: String?
    init(_ label: String, value: String, icon: String? = nil) { self.label = label; self.value = value; self.icon = icon }
    var body: some View {
        HStack(spacing: 12) {
            if let icon { NativeIconTile(icon: icon) }
            VStack(alignment: .leading, spacing: 3) {
                Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                Text(value).foregroundStyle(NativePalette.ink).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }
}

/// Outlined pill for one key fact, such as a service or a ZIP code.
struct NativeFact: View {
    let title: String
    let icon: String
    init(_ title: String, icon: String) { self.title = title; self.icon = icon }
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.footnote.weight(.semibold)).foregroundStyle(NativePalette.blue).accessibilityHidden(true)
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(NativePalette.ink)
        }
        .padding(.horizontal, 12).frame(minHeight: 34)
        .background(NativePalette.surface, in: Capsule()).overlay(Capsule().stroke(NativePalette.border))
    }
}

/// Tinted callout for a status explanation inside a group.
struct NativeNote: View {
    let text: String
    var icon = "info.circle.fill"
    var tone: Color = NativePalette.blue
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).foregroundStyle(tone).accessibilityHidden(true)
            Text(text).font(.subheadline).foregroundStyle(NativePalette.ink).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12).background(tone.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.vertical, 2)
    }
}

struct NativeStars: View {
    let rating: Double
    var font: Font = .footnote
    private func symbol(_ index: Int) -> String {
        if rating >= Double(index) - 0.25 { return "star.fill" }
        return rating >= Double(index) - 0.75 ? "star.leadinghalf.filled" : "star"
    }
    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { index in Image(systemName: symbol(index)) }
        }
        .font(font).foregroundStyle(NativePalette.amber)
        .accessibilityElement().accessibilityLabel(String(format: "%.1f out of 5 stars", rating))
    }
}

struct NativeStarPicker: View {
    @Binding var rating: Int
    var body: some View {
        HStack(spacing: 4) {
            ForEach(1...5, id: \.self) { value in
                Button { rating = value } label: {
                    Image(systemName: value <= rating ? "star.fill" : "star").font(.title)
                        .foregroundStyle(value <= rating ? NativePalette.amber : Color.secondary.opacity(0.45))
                        .frame(width: 48, height: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(value) + (value == 1 ? " star" : " stars"))
                .accessibilityAddTraits(value == rating ? .isSelected : [])
            }
        }.frame(maxWidth: .infinity)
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
