import SwiftUI

struct NativeQuestion: View {
    let question: ServiceForm.Question
    @Binding var value: String
    var body: some View {
        if let options = question.options {
            Picker(question.label, selection: Binding(get: { value.hasPrefix("Other:") ? "Other" : value }, set: { value = $0 == "Other" ? "Other: " : $0 })) {
                Text("Choose").tag("")
                ForEach(options, id: \.self) { Text($0).tag($0) }
                if !options.contains("Other") { Text("Other").tag("Other") }
            }
            if value.hasPrefix("Other:") {
                TextField("Please describe", text: Binding(get: { String(value.dropFirst(7)) }, set: { value = "Other: " + $0 }), axis: .vertical).lineLimit(2...6)
            }
        } else { TextField(question.label, text: $value, axis: .vertical).lineLimit(2...6) }
        if let help = question.help { Text(help).font(.footnote).foregroundStyle(.secondary) }
    }
}
