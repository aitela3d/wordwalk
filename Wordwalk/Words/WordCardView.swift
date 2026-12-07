import SwiftUI
import WordwalkKit

/// The word card (SPEC §6.3): headword, rank, band, part of speech, meanings, audio, verb forms,
/// collocations, synonyms, examples and the easy-English definition. No pictures or emoji.
/// Phrases and contractions use the same card with their list, register, full forms and a note.
struct WordCardView: View {
    var word: Word
    var card: CardState?
    /// Hides the extras (collocations, synonyms, definition) for the short card in a session.
    var compact = false

    @Environment(AppModel.self) private var model

    /// A leech keeps its collocations and every example on the short card (SPEC §7.1).
    private var showsAllExamples: Bool { !compact || card?.isWeak == true }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.l) {
            header
            if let full = word.full {
                HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.s) {
                    Text("word.fullForm")
                        .font(.caption.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(.secondary)
                    Text(verbatim: full.joined(separator: "  ·  "))
                        .font(.title3.weight(.semibold))
                        .textSelection(.enabled)
                }
            }
            meanings
            if let note = word.note {
                Label {
                    Text(verbatim: note).textSelection(.enabled)
                } icon: {
                    Image(systemName: "lightbulb")
                }
                .foregroundStyle(.secondary)
            }
            if let verb = word.verb {
                VerbFormsView(lemma: word.lemma, forms: verb)
            }
            if showsAllExamples, !word.collocations.isEmpty {
                section("word.collocations") {
                    ForEach(word.collocations, id: \.self) { collocation in
                        PairRow(english: collocation.en, russian: collocation.ru, level: word.level)
                    }
                }
            }
            if !compact, !word.synonyms.isEmpty {
                section("word.synonyms") {
                    Text(word.synonyms.joined(separator: ", "))
                        .textSelection(.enabled)
                }
            }
            if !word.examples.isEmpty {
                section("word.examples") {
                    ForEach(showsAllExamples ? word.examples : Array(word.examples.prefix(1)), id: \.self) { example in
                        PairRow(english: example.en, russian: example.ru, level: word.level)
                    }
                }
            }
            if !compact, word.level >= .b1, !word.definition.isEmpty {
                section("word.definition") {
                    Text(word.definition)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.m) {
                Text(verbatim: word.lemma)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .textSelection(.enabled)
                SpeakButton(text: word.lemma)
                Spacer(minLength: 0)
                StatusBadge(card: card, retention: model.settings.desiredRetention, today: model.today)
            }
            HStack(spacing: DS.Spacing.s) {
                switch word.kind {
                case .word:
                    Text(verbatim: "#\(word.rank)")
                        .monospacedDigit()
                    Text(verbatim: "·")
                    Text(verbatim: word.band.title)
                case .spoken:
                    Text("word.spokenRank \(word.spokenRank ?? 0)")
                        .monospacedDigit()
                case .phrase, .contraction:
                    if let category = word.category {
                        Text(category.titleKey)
                    }
                case .mine:
                    Text("word.mine")
                }
                if word.kind != .mine {
                    Text(verbatim: "·")
                    Text(verbatim: word.level.rawValue)
                }
                ForEach(word.pos, id: \.self) { pos in
                    Text(verbatim: "·")
                    Text(pos.titleKey)
                }
                if let register = word.register, register != .neutral {
                    TagChip(key: register.titleKey)
                }
                ForEach(tags, id: \.self) { tag in
                    if let key = Self.tagKey(tag) {
                        TagChip(key: key)
                    }
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
    }

    static func tagKey(_ tag: String) -> LocalizedStringKey? {
        switch tag {
        case "spoken": "tag.spoken"
        case "informal": "tag.informal"
        case "weak": "tag.weak"
        default: nil
        }
    }

    private var tags: [String] {
        // Phrases and contractions show their register instead of the "informal" tag.
        var tags = word.register == nil ? word.tags : word.tags.filter { $0 != "informal" }
        if card?.isWeak == true { tags.append("weak") }
        return tags
    }

    private var meanings: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            ForEach(Array(word.meanings.enumerated()), id: \.offset) { index, meaning in
                HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.s) {
                    Text(verbatim: "\(index + 1).")
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                    Text(verbatim: meaning.ru)
                        .font(index == 0 ? .title3.weight(.semibold) : .body.weight(.medium))
                    Text(verbatim: meaning.hint)
                        .foregroundStyle(.secondary)
                }
                .textSelection(.enabled)
            }
        }
    }

    private func section(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text(title)
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(.secondary)
            content()
        }
    }
}

/// English with Russian. SPEC §6.6: Russian is always visible at A1–A2; from B1 it shows on click.
struct PairRow: View {
    var english: String
    var russian: String
    var level: Level
    @State private var revealed = false
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.s) {
            SpeakButton(text: english, small: true)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(verbatim: english)
                    .textSelection(.enabled)
                if russian.isEmpty {
                    EmptyView()
                } else if level.showsRussianFirst || revealed {
                    Text(verbatim: russian)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                } else {
                    Button("word.showTranslation") { revealed = true }
                        .buttonStyle(.link)
                        .font(.callout)
                }
            }
        }
    }
}

struct VerbFormsView: View {
    var lemma: String
    var forms: Word.VerbForms

    var body: some View {
        HStack(spacing: DS.Spacing.s) {
            Text("word.verbForms")
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(.secondary)
            Text(verbatim: lemma)
            Text(verbatim: "–").foregroundStyle(.tertiary)
            form(forms.past)
            Text(verbatim: "–").foregroundStyle(.tertiary)
            form(forms.participle)
            if forms.irregular {
                TagChip(key: "word.irregular")
            }
        }
        .textSelection(.enabled)
    }

    private func form(_ values: [String]) -> some View {
        Text(verbatim: values.joined(separator: " / "))
            .fontWeight(forms.irregular ? .semibold : .regular)
            .foregroundStyle(forms.irregular ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
    }
}

struct SpeakButton: View {
    var text: String
    var small = false
    @Environment(AppModel.self) private var model

    var body: some View {
        Button {
            model.speak(text)
        } label: {
            Image(systemName: "speaker.wave.2.fill")
                .font(small ? .callout : .title3)
                .foregroundStyle(.tint)
        }
        .buttonStyle(.plain)
        .help(Text("word.listen"))
        .accessibilityLabel(Text("word.listen"))
    }
}

struct TagChip: View {
    var key: LocalizedStringKey

    var body: some View {
        Text(key)
            .font(.caption.weight(.medium))
            .padding(.horizontal, DS.Spacing.s)
            .padding(.vertical, DS.Spacing.xxs)
            .background(Capsule().fill(Color.primary.opacity(0.08)))
    }
}

/// New / learning (with the next review) / learned.
struct StatusBadge: View {
    var card: CardState?
    var retention: Double
    var today: Int

    var body: some View {
        Group {
            if let card {
                if card.isLearned {
                    Label("word.status.learned", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(DS.Palette.success)
                } else {
                    let days = card.dueDay(retention: retention) - today
                    if days <= 0 {
                        Label("word.status.due", systemImage: "clock.fill")
                            .foregroundStyle(.tint)
                    } else {
                        Label("word.status.inDays \(days)", systemImage: "clock")
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                Label("word.status.new", systemImage: "sparkle")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.callout.weight(.medium))
    }
}

extension PartOfSpeech {
    var titleKey: LocalizedStringKey {
        switch self {
        case .noun: "pos.noun"
        case .verb: "pos.verb"
        case .adjective: "pos.adjective"
        case .adverb: "pos.adverb"
        case .pronoun: "pos.pronoun"
        case .preposition: "pos.preposition"
        case .conjunction: "pos.conjunction"
        case .determiner: "pos.determiner"
        case .article: "pos.article"
        case .number: "pos.number"
        case .interjection: "pos.interjection"
        case .modal: "pos.modal"
        }
    }
}

extension ItemCategory {
    var textKey: String {
        switch self {
        case .phrasal: "category.phrasal"
        case .chunk: "category.chunk"
        case .idiom: "category.idiom"
        case .standard: "category.standard"
        case .reduction: "category.reduction"
        }
    }

    var titleKey: LocalizedStringKey { LocalizedStringKey(textKey) }
}

extension Register {
    var titleKey: LocalizedStringKey {
        switch self {
        case .neutral: "register.neutral"
        case .formal: "register.formal"
        case .informal: "register.informal"
        case .veryInformal: "register.veryInformal"
        }
    }
}
