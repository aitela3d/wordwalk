import SwiftUI
import WordwalkKit

/// Adds a word to My words by hand (SPEC §6.2): English, Russian and an optional example.
struct AddMyWordSheet: View {
    var onAdded: (String) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var english = ""
    @State private var russian = ""
    @State private var example = ""
    @State private var showsProblem = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.l) {
            Text("words.mine.addTitle")
                .font(.title2.bold())
            Form {
                TextField("words.mine.english", text: $english)
                    .accessibilityIdentifier("ui.myWord.english")
                TextField("words.mine.russian", text: $russian)
                    .accessibilityIdentifier("ui.myWord.russian")
                TextField("words.mine.example", text: $example)
            }
            .formStyle(.grouped)
            if showsProblem {
                Text("words.mine.problem")
                    .font(.callout)
                    .foregroundStyle(DS.Palette.danger)
            }
            if model.learner.myWords.contains(where: { $0.id == MyWords.id(for: english) }) {
                Text("words.mine.exists")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("common.cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("words.mine.save") { save() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("ui.myWord.save")
            }
        }
        .padding(DS.Spacing.xl)
        .frame(width: 460)
    }

    private func save() {
        guard model.addMyWord(en: english, ru: russian, example: example) else {
            showsProblem = true
            return
        }
        onAdded(MyWords.id(for: english))
        dismiss()
    }
}
