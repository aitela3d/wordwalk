import SwiftUI
import WordwalkKit

/// Grammar (SPEC §5): the reference by level, then by topic. Each topic page has a Russian explanation,
/// a table of the pattern, examples with audio, typical mistakes and a Practice button.
struct GrammarView: View {
    @Environment(AppModel.self) private var model
    @State private var selectedID: String?

    var body: some View {
        HStack(spacing: 0) {
            topicList
                .frame(width: 330)
            Divider()
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var topicList: some View {
        ScrollViewReader { proxy in
            list
                .task {
                    if let shown = model.grammarTopicToShow {
                        // Opened from a Path unit.
                        selectedID = shown
                        model.grammarTopicToShow = nil
                    } else if selectedID == nil {
                        selectedID = DebugLaunchOptions.grammarTopic ?? firstOpenTopic?.id
                    }
                    // Show the selected topic, which may be far down the list, once the list is laid out.
                    try? await Task.sleep(for: .milliseconds(60))
                    if let id = selectedID {
                        proxy.scrollTo(id, anchor: .center)
                    }
                }
        }
    }

    private var list: some View {
        List(selection: $selectedID) {
            ForEach(Level.allCases, id: \.self) { level in
                let topics = model.library.grammarTopics(at: level)
                if !topics.isEmpty {
                    Section {
                        ForEach(topics) { topic in
                            GrammarTopicRow(topic: topic, progress: model.learner.grammarProgress(topic.id))
                                .tag(topic.id)
                                .id(topic.id)
                        }
                    } header: {
                        Text("grammar.level \(level.rawValue)")
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .accessibilityIdentifier("ui.grammar.topics")
    }

    @ViewBuilder private var detail: some View {
        if let id = selectedID, let topic = model.library.grammarTopic(id) {
            ScrollView {
                GrammarTopicView(topic: topic)
                    .padding(DS.Spacing.xxl)
                    .frame(maxWidth: 760, alignment: .leading)
                    .frame(maxWidth: .infinity)
            }
            .id(id)
        } else {
            Text("grammar.pick")
                .foregroundStyle(.secondary)
        }
    }

    /// The first topic that is not done yet, so the section opens where the learner is.
    private var firstOpenTopic: GrammarTopic? {
        model.library.grammar.first { topic in
            !(model.learner.grammarProgress(topic.id)?.isDone(topic) ?? false)
        } ?? model.library.grammar.first
    }
}

private struct GrammarTopicRow: View {
    var topic: GrammarTopic
    var progress: GrammarProgress?
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: DS.Spacing.s) {
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(verbatim: topic.localizedTitle(model.settings.language))
                    .fontWeight(.medium)
                    .lineLimit(2)
                Text(verbatim: topic.summary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: DS.Spacing.s)
            GrammarProgressBadge(topic: topic, progress: progress)
        }
        .padding(.vertical, DS.Spacing.xs)
    }
}

/// A check mark for a done topic, a small ring for a started one, nothing for a new one.
struct GrammarProgressBadge: View {
    var topic: GrammarTopic
    var progress: GrammarProgress?

    var body: some View {
        if let progress, progress.isDone(topic) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(DS.Palette.success)
                .accessibilityLabel(Text("grammar.topicDone"))
        } else if let progress, progress.answers > 0 {
            ZStack {
                Circle().stroke(Color.primary.opacity(0.12), lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: progress.completion(of: topic))
                    .stroke(.tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 15, height: 15)
            .accessibilityLabel(Text("grammar.topicStarted"))
        }
    }
}

/// One topic page.
struct GrammarTopicView: View {
    var topic: GrammarTopic
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxl) {
            header
            section("grammar.explanation") {
                VStack(alignment: .leading, spacing: DS.Spacing.m) {
                    ForEach(Array(topic.explanation.enumerated()), id: \.offset) { _, paragraph in
                        Text(verbatim: paragraph)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                }
            }
            section("grammar.pattern") {
                PatternTable(table: topic.table)
            }
            section("grammar.examples") {
                VStack(alignment: .leading, spacing: DS.Spacing.m) {
                    ForEach(topic.examples, id: \.self) { example in
                        PairRow(english: example.en, russian: example.ru, level: topic.level)
                    }
                }
            }
            section("grammar.mistakes") {
                VStack(alignment: .leading, spacing: DS.Spacing.l) {
                    ForEach(topic.mistakes, id: \.self) { mistake in
                        MistakeRow(mistake: mistake)
                    }
                }
            }
            practiceButton
                .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ui.grammar.topic")
    }

    private var header: some View {
        HStack(alignment: .top, spacing: DS.Spacing.l) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("grammar.topicNumber \(topic.level.rawValue) \(topic.order)")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(verbatim: topic.localizedTitle(model.settings.language))
                    .font(.largeTitle.bold())
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: topic.summary)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let progress = model.learner.grammarProgress(topic.id), progress.answers > 0 {
                    Label {
                        Text("grammar.progress \(progress.correct.count) \(topic.exercises.count)")
                    } icon: {
                        GrammarProgressBadge(topic: topic, progress: progress)
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.top, DS.Spacing.xs)
                }
            }
            Spacer(minLength: DS.Spacing.l)
            practiceButton
        }
    }

    private var practiceButton: some View {
        Button {
            model.startGrammarPractice(topic)
        } label: {
            Label("grammar.practice", systemImage: "pencil.and.list.clipboard")
                .frame(minWidth: 120)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .keyboardShortcut(.return, modifiers: .command)
        .help(Text("grammar.practice.help"))
        .accessibilityIdentifier("ui.grammar.practice")
    }

    private func section(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            Text(title)
                .font(.title2.weight(.semibold))
            content()
        }
    }
}

private struct PatternTable: View {
    var table: GrammarTopic.Table

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Grid(alignment: .leading, horizontalSpacing: DS.Spacing.l, verticalSpacing: DS.Spacing.s) {
                GridRow {
                    ForEach(Array(table.columns.enumerated()), id: \.offset) { _, column in
                        Text(verbatim: column)
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                Divider()
                ForEach(Array(table.rows.enumerated()), id: \.offset) { _, row in
                    GridRow(alignment: .firstTextBaseline) {
                        ForEach(Array(row.enumerated()), id: \.offset) { index, cell in
                            Text(verbatim: cell)
                                .fontWeight(index == 0 ? .medium : .regular)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                    }
                }
            }
            .card()
            if let caption = table.caption {
                Text(verbatim: caption)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct MistakeRow: View {
    var mistake: GrammarTopic.Mistake

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Label {
                Text(verbatim: mistake.wrong).strikethrough(color: DS.Palette.danger.opacity(0.7))
            } icon: {
                Image(systemName: "xmark.circle.fill").foregroundStyle(DS.Palette.danger)
            }
            .foregroundStyle(.secondary)
            Label {
                HStack(spacing: DS.Spacing.s) {
                    Text(verbatim: mistake.right).fontWeight(.medium)
                    SpeakButton(text: mistake.right, small: true)
                }
            } icon: {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(DS.Palette.success)
            }
            Text(verbatim: mistake.note)
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.leading, 28)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension GrammarTopic {
    func localizedTitle(_ language: AppLanguage) -> String {
        language == .ru ? title.ru : title.en
    }
}
