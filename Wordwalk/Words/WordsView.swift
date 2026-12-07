import SwiftUI
import WordwalkKit

/// Words (SPEC §5): NGSL by band, Spoken extras, Phrases, Contractions and Weak words, with search,
/// a word card and "Learn new" for each list.
struct WordsView: View {
    enum ListChoice: Hashable {
        case list(WordList)
        case weak
    }

    @Environment(AppModel.self) private var model
    @State private var choice: ListChoice = .list(DebugLaunchOptions.wordList ?? .band(.top100))
    @State private var query = ""
    @State private var selectedID: String?
    @State private var addsWord = DebugLaunchOptions.opensAddMyWord

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                controls
                Divider()
                wordList
            }
            .frame(width: 330)
            Divider()
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onChange(of: choice) { selectedID = words.first?.id }
        .sheet(isPresented: $addsWord) {
            AddMyWordSheet { id in
                choice = .list(.mine)
                selectedID = id
            }
        }
        .onAppear { if selectedID == nil { selectedID = words.first?.id } }
    }

    private var controls: some View {
        VStack(spacing: DS.Spacing.s) {
            Picker("words.list", selection: $choice) {
                Section("words.section.ngsl") {
                    ForEach(Band.allCases) { band in
                        Text(verbatim: title(for: .band(band))).tag(ListChoice.list(.band(band)))
                    }
                }
                Section("words.section.spoken") {
                    Text(verbatim: title(for: .spoken)).tag(ListChoice.list(.spoken))
                }
                Section("words.section.phrases") {
                    ForEach(WordList.phrases, id: \.self) { list in
                        Text(verbatim: title(for: list)).tag(ListChoice.list(list))
                    }
                }
                Section("words.section.contractions") {
                    ForEach(WordList.contractions, id: \.self) { list in
                        Text(verbatim: title(for: list)).tag(ListChoice.list(list))
                    }
                }
                Section("words.section.mine") {
                    Text(verbatim: title(for: .mine)).tag(ListChoice.list(.mine))
                }
                Divider()
                Text("words.weak").tag(ListChoice.weak)
            }
            .labelsHidden()
            .accessibilityIdentifier("ui.words.list")
            TextField("words.search", text: $query)
                .textFieldStyle(.roundedBorder)
            if case .list(let list) = choice {
                Button {
                    model.startSession(.learnNew(list))
                } label: {
                    Label("words.learnNew", systemImage: "plus.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .disabled(!hasNewItems(in: list))
                .accessibilityIdentifier("ui.words.learnNew")
            }
            if choice == .list(.mine) {
                HStack(spacing: DS.Spacing.s) {
                    Button {
                        addsWord = true
                    } label: {
                        Label("words.mine.add", systemImage: "square.and.pencil")
                            .frame(maxWidth: .infinity)
                    }
                    .keyboardShortcut("n", modifiers: .command)
                    .accessibilityIdentifier("ui.words.addMine")
                    Button {
                        Task { await model.importMyWords() }
                    } label: {
                        Label("words.mine.import", systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity)
                    }
                    .help(Text("words.mine.importHelp"))
                }
            }
        }
        .padding(DS.Spacing.m)
    }

    private var wordList: some View {
        List(words, selection: $selectedID) { word in
            WordRow(word: word, card: model.learner.memory[word.id])
                .tag(word.id)
        }
        .listStyle(.plain)
        .overlay {
            if words.isEmpty {
                Text(
                    choice == .weak
                        ? "words.noWeak" : choice == .list(.mine) ? "words.mine.empty" : "words.nothingFound"
                )
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding()
            }
        }
    }

    @ViewBuilder private var detail: some View {
        if let id = selectedID, let word = model.library.word(id) {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                    WordCardView(word: word, card: model.learner.memory[word.id])
                    if word.kind == .mine {
                        Button(role: .destructive) {
                            model.removeMyWord(word.id)
                            selectedID = nil
                        } label: {
                            Label("words.mine.remove", systemImage: "trash")
                        }
                    }
                }
                .padding(DS.Spacing.xxl)
                .frame(maxWidth: 720, alignment: .leading)
            }
            .id(id)
        } else {
            Text("words.pick")
                .foregroundStyle(.secondary)
        }
    }

    /// Search covers every list (English, Russian or a contraction's full form); otherwise the chosen list.
    private var words: [Word] {
        let text = query.trimmingCharacters(in: .whitespaces).lowercased()
        if !text.isEmpty {
            return model.library.words.filter { word in
                word.lemma.lowercased().hasPrefix(text) || word.forms.contains(text)
                    || word.meanings.contains { $0.ru.lowercased().contains(text) }
                    || (word.full ?? []).contains { $0.lowercased().hasPrefix(text) }
            }
        }
        switch choice {
        case .list(let list):
            return model.library.words(in: list)
        case .weak:
            return model.library.words.filter { model.learner.memory[$0.id]?.isWeak == true }
        }
    }

    /// "Top 100  ·  12/100", "Phrasal verbs  ·  3/150".
    private func title(for list: WordList) -> String {
        let items = model.library.words(in: list)
        let learned = items.filter { model.learner.memory[$0.id]?.isLearned == true }.count
        let name: String
        switch list {
        case .band(let band): name = band.title
        case .spoken: name = model.text("words.list.spoken")
        case .category(let category): name = model.text(category.textKey)
        case .items: name = model.text("section.path")
        case .mine: name = model.text("words.list.mine")
        }
        return "\(name)  ·  \(learned)/\(items.count)"
    }

    private func hasNewItems(in list: WordList) -> Bool {
        model.library.words(in: list).contains { model.learner.memory[$0.id] == nil }
    }
}

private struct WordRow: View {
    var word: Word
    var card: CardState?

    var body: some View {
        HStack(spacing: DS.Spacing.s) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(verbatim: word.lemma)
                .fontWeight(.medium)
            Text(verbatim: word.mainFull ?? word.mainMeaning?.ru ?? "")
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: DS.Spacing.s)
            if word.kind == .word {
                Text(verbatim: "\(word.rank)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.tertiary)
            } else if word.kind != .mine {
                Text(verbatim: word.level.rawValue)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, DS.Spacing.xxs)
    }

    private var color: Color {
        guard let card else { return Color.primary.opacity(0.15) }
        if card.isWeak { return DS.Palette.danger }
        return card.isLearned ? DS.Palette.success : Color.accentColor
    }
}
