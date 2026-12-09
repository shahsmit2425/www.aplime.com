import SwiftUI

struct NativeQuestion: View {
    let question: ServiceForm.Question
    @Binding var value: String
    private func choices(_ options: [String]) -> [NativeOption] {
        var result = [NativeOption(value: "", title: "Choose")]
        result += options.map { NativeOption(value: $0, title: $0) }
        if !options.contains("Other") { result.append(NativeOption(value: "Other", title: "Other")) }
        return result
    }
    var body: some View {
        if let options = question.options {
            NativeChoice(
                label: question.label,
                selection: Binding(get: { value.hasPrefix("Other:") ? "Other" : value }, set: { value = $0 == "Other" ? "Other: " : $0 }),
                options: choices(options)
            )
            if value.hasPrefix("Other:") {
                TextField("Please describe", text: Binding(get: { String(value.dropFirst(7)) }, set: { value = "Other: " + $0 }), axis: .vertical).lineLimit(2...6)
            }
        } else { TextField(question.label, text: $value, axis: .vertical).lineLimit(2...6) }
        if let help = question.help { Text(help).font(.footnote).foregroundStyle(.secondary) }
    }
}
