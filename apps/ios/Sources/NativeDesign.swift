import SwiftUI

// Shared presentation only: authorization and workflow state remain server-owned.
// Values mirror src/shared/tokens.css one-to-one so iOS, web, Android and admin match.

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
    static func adaptive(light: UInt32, dark: UInt32) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) }
    }
}

enum NativeTokens {
    enum Space {
        static let s1: CGFloat = 4
        static let s2: CGFloat = 8
        static let s3: CGFloat = 12
        static let s4: CGFloat = 16
        static let s5: CGFloat = 20
        static let s6: CGFloat = 24
        static let s8: CGFloat = 32
    }
    enum Radius {
        static let xs: CGFloat = 6
        static let sm: CGFloat = 8
        static let md: CGFloat = 10
        static let lg: CGFloat = 14
        static let xl: CGFloat = 20
    }
    enum Control {
        static let sm: CGFloat = 36
        static let md: CGFloat = 44
        static let lg: CGFloat = 52
    }
    enum Motion {
        static let fast = Animation.timingCurve(0.2, 0, 0, 1, duration: 0.14)
        static let base = Animation.timingCurve(0.2, 0, 0, 1, duration: 0.20)
    }
}

enum NativePalette {
    // --color-primary (#1f4fe0) / --ap-blue-500 in dark for contrast
    static let blue = Color(uiColor: .adaptive(light: 0x1F4FE0, dark: 0x5B80F5))
    static let blueSoft = Color(uiColor: .adaptive(light: 0xEEF3FF, dark: 0x1A2550))
    // --color-secondary
    static let navy = Color(uiColor: .adaptive(light: 0x111D3D, dark: 0x111D3D))
    // --color-bg / --color-surface
    static let canvas = Color(uiColor: .adaptive(light: 0xF7F8FA, dark: 0x0A0F1E))
    static let surface = Color(uiColor: .adaptive(light: 0xFFFFFF, dark: 0x141B2D))
    static let surfaceMuted = Color(uiColor: .adaptive(light: 0xF1F3F7, dark: 0x1B2338))
    // --color-ink / --color-ink-muted
    static let ink = Color(uiColor: .adaptive(light: 0x0A1530, dark: 0xF1F3F7))
    static let inkMuted = Color(uiColor: .adaptive(light: 0x4A5570, dark: 0xB9C0CD))
    // --color-border
    static let border = Color(uiColor: .adaptive(light: 0xE6E9EF, dark: 0x252E45))
    // Status
    static let success = Color(uiColor: .adaptive(light: 0x15803D, dark: 0x4ADE80))
    static let warning = Color(uiColor: .adaptive(light: 0xB45309, dark: 0xFBBF24))
    static let danger = Color(uiColor: .adaptive(light: 0xB91C1C, dark: 0xF87171))
}

struct AplimeList<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        List {
            content()
                .listRowBackground(NativePalette.surface)
                .listRowSeparatorTint(NativePalette.border)
                .listRowInsets(EdgeInsets(top: NativeTokens.Space.s3, leading: NativeTokens.Space.s4,
                                          bottom: NativeTokens.Space.s3, trailing: NativeTokens.Space.s4))
        }
            .listStyle(.insetGrouped).listSectionSpacing(NativeTokens.Space.s5)
            .scrollContentBackground(.hidden).background(NativePalette.canvas)
            .tint(NativePalette.blue).foregroundStyle(NativePalette.ink)
    }
}

struct AplimeForm<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        Form { content().listRowBackground(NativePalette.surface).listRowSeparatorTint(NativePalette.border) }
            .formStyle(.grouped).listSectionSpacing(NativeTokens.Space.s5)
            .scrollContentBackground(.hidden).background(NativePalette.canvas)
            .tint(NativePalette.blue).foregroundStyle(NativePalette.ink)
    }
}

struct NativePrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: NativeTokens.Control.lg)
            .foregroundStyle(.white)
            .background(NativePalette.blue.opacity(enabled ? (configuration.isPressed ? 0.82 : 1) : 0.4),
                        in: RoundedRectangle(cornerRadius: NativeTokens.Radius.md, style: .continuous))
            .animation(NativeTokens.Motion.fast, value: configuration.isPressed)
    }
}

struct NativeSecondaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: NativeTokens.Control.lg)
            .foregroundStyle(NativePalette.ink)
            .background(configuration.isPressed ? NativePalette.surfaceMuted : NativePalette.surface,
                        in: RoundedRectangle(cornerRadius: NativeTokens.Radius.md, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: NativeTokens.Radius.md, style: .continuous)
                .stroke(NativePalette.border))
    }
}

struct NativeBadge: View {
    let title: String
    var body: some View {
        Text(title).font(.caption.weight(.semibold)).foregroundStyle(NativePalette.blue)
            .padding(.horizontal, NativeTokens.Space.s2).padding(.vertical, NativeTokens.Space.s1)
            .background(NativePalette.blueSoft, in: RoundedRectangle(cornerRadius: NativeTokens.Radius.xs, style: .continuous))
    }
}

struct NativeHero: View {
    let title: String
    let subtitle: String
    var icon = "house.fill"
    var body: some View {
        VStack(alignment: .leading, spacing: NativeTokens.Space.s2) {
            Image(systemName: icon).font(.title3.weight(.semibold)).foregroundStyle(NativePalette.blue)
                .accessibilityHidden(true)
            Text(title).font(.title.weight(.bold)).tracking(-0.4).fixedSize(horizontal: false, vertical: true)
            Text(subtitle).font(.subheadline).foregroundStyle(NativePalette.inkMuted).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, NativeTokens.Space.s2)
    }
}

struct NativeMetric: View {
    let value: Int
    let title: String
    let icon: String
    var body: some View {
        VStack(alignment: .leading, spacing: NativeTokens.Space.s1) {
            Label(title, systemImage: icon).font(.caption).foregroundStyle(NativePalette.inkMuted)
                .labelStyle(.titleAndIcon).lineLimit(2)
            Text(value.formatted()).font(.title2.weight(.semibold)).monospacedDigit().foregroundStyle(NativePalette.ink)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(NativeTokens.Space.s3)
            .background(NativePalette.surface, in: RoundedRectangle(cornerRadius: NativeTokens.Radius.md, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: NativeTokens.Radius.md, style: .continuous).stroke(NativePalette.border))
            .accessibilityElement(children: .combine)
    }
}

struct NativeEmptyState: View {
    let title: String
    let message: String
    var icon = "tray"
    var body: some View {
        ContentUnavailableView(title, systemImage: icon, description: Text(message))
            .foregroundStyle(NativePalette.inkMuted)
    }
}
