import SwiftUI

// Shared presentation only: authorization and workflow state remain server-owned.
enum NativePalette {
    static let blue = Color(red: 0.024, green: 0.294, blue: 1)
    static let canvas = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.055, green: 0.065, blue: 0.11, alpha: 1) : UIColor(red: 0.965, green: 0.976, blue: 1, alpha: 1) })
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)
    static let ink = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .label : UIColor(red: 0.04, green: 0.06, blue: 0.23, alpha: 1) })
    static let border = Color.primary.opacity(0.10)
}

struct AplimeList<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        List {
            content().listRowBackground(
                RoundedRectangle(cornerRadius: 18).fill(NativePalette.surface)
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(NativePalette.border))
                    .padding(.vertical, 3)
            ).listRowSeparator(.hidden).listRowInsets(EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))
        }
            .listStyle(.insetGrouped).listSectionSpacing(20)
            .scrollContentBackground(.hidden).background(NativePalette.canvas)
            .tint(NativePalette.blue).foregroundStyle(NativePalette.ink)
    }
}

struct AplimeForm<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        Form { content().listRowBackground(NativePalette.surface).listRowSeparatorTint(NativePalette.border) }
            .formStyle(.grouped).listSectionSpacing(20)
            .scrollContentBackground(.hidden).background(NativePalette.canvas)
            .tint(NativePalette.blue).foregroundStyle(NativePalette.ink)
    }
}

struct NativePrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).frame(maxWidth: .infinity).padding(.vertical, 14)
            .foregroundStyle(.white)
            .background(NativePalette.blue.opacity(enabled ? (configuration.isPressed ? 0.75 : 1) : 0.4), in: RoundedRectangle(cornerRadius: 16))
    }
}

struct NativeBadge: View {
    let title: String
    var body: some View {
        Text(title).font(.caption.weight(.semibold)).foregroundStyle(NativePalette.blue)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(NativePalette.blue.opacity(0.10), in: Capsule())
    }
}

struct NativeHero: View {
    let title: String
    let subtitle: String
    var icon = "house.fill"
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: icon).font(.title2).foregroundStyle(NativePalette.blue)
                .frame(width: 50, height: 50).background(NativePalette.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
            Text(title).font(.largeTitle.weight(.bold)).tracking(-0.7).fixedSize(horizontal: false, vertical: true)
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 14)
    }
}

struct NativeMetric: View {
    let value: Int
    let title: String
    let icon: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon).foregroundStyle(NativePalette.blue)
            Text(value.formatted()).font(.title2.bold()).monospacedDigit()
            Text(title).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
            .background(NativePalette.blue.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(NativePalette.border))
            .accessibilityElement(children: .combine)
    }
}
