import SwiftUI
import WordwalkKit

/// Reading (SPEC §5, §10): graded stories by level on the left, the reader on the right.
struct ReadingView: View {
    @Environment(AppModel.self) private var model
    @State private var selectedID: String?

    var body: some View {
        HStack(spacing: 0) {
            storyList
                .frame(width: 330)
            Divider()
            Group {
                if let id = selectedID, let story = model.library.story(id) {
                    StoryReaderView(story: story)
                        .id(story.id)
                } else {
                    Text("reading.pick")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var storyList: some View {
        ScrollViewReader { proxy in
            List(selection: $selectedID) {
                ForEach(Level.allCases, id: \.self) { level in
                    let stories = model.library.stories(at: level)
                    if !stories.isEmpty {
                        Section {
                            ForEach(stories) { story in
                                StoryRow(story: story, isRead: model.learner.stories[story.id] != nil)
                                    .tag(story.id)
                                    .id(story.id)
                            }
                        } header: {
                            Text("grammar.level \(level.rawValue)")
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .accessibilityIdentifier("ui.reading.list")
            .task {
                if let shown = model.storyToShow {
                    // Opened from a Path unit.
                    selectedID = shown
                    model.storyToShow = nil
                } else if selectedID == nil {
                    selectedID = DebugLaunchOptions.story ?? firstUnreadStory?.id
                }
                try? await Task.sleep(for: .milliseconds(60))
                if let id = selectedID {
                    proxy.scrollTo(id, anchor: .center)
                }
            }
        }
    }

    /// The first unread story at the learner's Path level or below, else the first story.
    private var firstUnreadStory: Story? {
        let level = model.pathProgress.currentLevel ?? .a1
        let stories = model.library.stories
        return stories.first { $0.level <= level && model.learner.stories[$0.id] == nil } ?? stories.first
    }
}

private struct StoryRow: View {
    var story: Story
    var isRead: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.s) {
            Image(systemName: story.kind.symbol)
                .foregroundStyle(.secondary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(verbatim: story.title.en)
                    .fontWeight(.medium)
                Text(verbatim: story.title.ru)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("reading.meta \(story.words) \(story.minutes)")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            Spacer(minLength: 0)
            if isRead {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(DS.Palette.success)
                    .accessibilityLabel(Text("reading.read"))
            }
        }
        .padding(.vertical, DS.Spacing.xxs)
    }
}

extension Story.Kind {
    var symbol: String {
        switch self {
        case .story: "book"
        case .dialogue: "bubble.left.and.bubble.right"
        case .news: "newspaper"
        case .message: "envelope"
        }
    }

    var titleKey: LocalizedStringKey {
        switch self {
        case .story: "reading.kind.story"
        case .dialogue: "reading.kind.dialogue"
        case .news: "reading.kind.news"
        case .message: "reading.kind.message"
        }
    }
}

// MARK: - Reader

/// A word the learner clicked: its sentence (flat index) and its segment in that sentence.
struct WordSelection: Equatable {
    var sentence: Int
    var segment: Int
}

struct StoryReaderView: View {
    var story: Story
    @Environment(AppModel.self) private var model
    @State private var speech = StorySpeech()
    @State private var selection: WordSelection?
    @State private var showsTranslation = false

    /// SPEC §6.6: the Russian translation is always visible at A1–A2; from B1 it is on click.
    private var bilingual: Bool { story.level.showsRussianFirst || showsTranslation }
    private var sentences: [Story.Sentence] { story.sentences }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                header
                controls
                text
                StoryQuestionsView(story: story)
            }
            .padding(DS.Spacing.xxl)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.bottom, selection == nil ? 0 : 160)
        }
        .defaultScrollAnchor(DebugLaunchOptions.answersStory ? .bottom : .top)
        .overlay(alignment: .bottom) {
            if let selection, sentences.indices.contains(selection.sentence) {
                WordCard(
                    story: story, sentence: sentences[selection.sentence], selection: selection,
                    showsSentenceTranslation: !bilingual
                ) {
                    self.selection = nil
                }
                .padding(DS.Spacing.l)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(DS.Motion.standard, value: selection)
        .environment(
            \.openURL,
            OpenURLAction { url in
                if let picked = Self.selection(from: url) {
                    selection = picked
                    return .handled
                }
                return .discarded
            }
        )
        .onAppear {
            guard story.id == DebugLaunchOptions.story else { return }
            if let word = DebugLaunchOptions.storyWord { selection = word }
            if DebugLaunchOptions.playsStory {
                speech.play(
                    sentences.map(\.en), voiceID: model.settings.voiceIdentifier, rate: model.settings.speechRate,
                    silent: true)
            }
        }
        .onDisappear { speech.stop() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ui.reading.story")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack(spacing: DS.Spacing.s) {
                Text(verbatim: story.level.rawValue)
                Text(verbatim: "·")
                Text(story.kind.titleKey)
                Text(verbatim: "·")
                Text("reading.meta \(story.words) \(story.minutes)")
            }
            .font(.callout.weight(.medium))
            .foregroundStyle(.secondary)
            Text(verbatim: story.title.en)
                .font(.largeTitle.bold())
            Text(verbatim: story.title.ru)
                .font(.title3)
                .foregroundStyle(.secondary)
        }
    }

    private var controls: some View {
        HStack(spacing: DS.Spacing.m) {
            Button {
                if speech.isActive {
                    speech.togglePause()
                } else {
                    speech.play(
                        sentences.map(\.en), from: selection?.sentence ?? 0, voiceID: model.settings.voiceIdentifier,
                        rate: model.settings.speechRate)
                }
            } label: {
                Label(
                    speech.isActive && !speech.isPaused ? "reading.pause" : "reading.listen",
                    systemImage: speech.isActive && !speech.isPaused ? "pause.fill" : "play.fill")
            }
            .keyboardShortcut("r", modifiers: .command)
            .help(Text("reading.listen.help"))
            .accessibilityIdentifier("ui.reading.listen")
            if speech.isActive {
                Button {
                    speech.stop()
                } label: {
                    Label("reading.stop", systemImage: "stop.fill")
                }
                .keyboardShortcut(".", modifiers: .command)
            }
            Button {
                speech.stop()
                let start = selection?.sentence ?? 0
                model.startShadowing(
                    sentences.enumerated().dropFirst(start).map {
                        ShadowLine(id: $0.offset, en: $0.element.en, ru: $0.element.ru)
                    })
            } label: {
                Label("shadowing.start", systemImage: "mic")
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .help(Text("reading.shadowing.help"))
            .accessibilityIdentifier("ui.reading.shadowing")
            Spacer()
            if !story.level.showsRussianFirst {
                Toggle(isOn: $showsTranslation) {
                    Label("reading.translation", systemImage: "character.bubble")
                }
                .toggleStyle(.button)
                .keyboardShortcut("t", modifiers: .command)
                .help(Text("reading.translation.help"))
            }
        }
        .controlSize(.large)
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: bilingual ? DS.Spacing.l : DS.Spacing.m) {
            let starts = paragraphStarts
            ForEach(Array(story.paragraphs.enumerated()), id: \.offset) { index, paragraph in
                ParagraphView(
                    story: story, paragraph: paragraph, firstSentence: starts[index], bilingual: bilingual,
                    selection: selection, speech: speech)
            }
            Text("reading.clickHint")
                .font(.callout)
                .foregroundStyle(.tertiary)
        }
        .tint(.primary)
    }

    /// Flat index of the first sentence of each paragraph.
    private var paragraphStarts: [Int] {
        var result: [Int] = []
        var count = 0
        for paragraph in story.paragraphs {
            result.append(count)
            count += paragraph.count
        }
        return result
    }

    static func selection(from url: URL) -> WordSelection? {
        guard url.scheme == "wordwalk-word", let host = url.host(), let segment = Int(url.lastPathComponent),
            let sentence = Int(host)
        else { return nil }
        return WordSelection(sentence: sentence, segment: segment)
    }
}

/// One paragraph: flowing text, or sentence by sentence with the Russian under each.
private struct ParagraphView: View {
    var story: Story
    var paragraph: [Story.Sentence]
    var firstSentence: Int
    var bilingual: Bool
    var selection: WordSelection?
    var speech: StorySpeech
    @Environment(AppModel.self) private var model

    var body: some View {
        let speaker = paragraph.first?.speaker
        if bilingual {
            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                ForEach(Array(paragraph.enumerated()), id: \.offset) { offset, sentence in
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text(
                            (offset == 0 ? speakerPrefix(speaker) : AttributedString())
                                + attributed(sentence, index: firstSentence + offset))
                        Text(verbatim: sentence.ru)
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .font(.title3)
            .lineSpacing(3)
            .textSelection(.disabled)
        } else {
            flowingText(speaker: speaker)
                .font(.title3)
                .lineSpacing(5)
        }
    }

    /// The whole paragraph as one text, so it wraps like a paragraph of a book.
    private func flowingText(speaker: String?) -> Text {
        var line = AttributedString()
        for (offset, sentence) in paragraph.enumerated() {
            line += attributed(sentence, index: firstSentence + offset, trailingSpace: true)
        }
        return Text(speakerPrefix(speaker) + line)
    }

    private func speakerPrefix(_ speaker: String?) -> AttributedString {
        guard let speaker else { return AttributedString() }
        var prefix = AttributedString("\(speaker): ")
        prefix.inlinePresentationIntent = .stronglyEmphasized
        return prefix
    }

    /// The sentence with every word as a link (wordwalk-word://<sentence>/<segment>), the spoken sentence
    /// and word highlighted, the clicked word marked and glossed words underlined with dots.
    private func attributed(_ sentence: Story.Sentence, index: Int, trailingSpace: Bool = false) -> AttributedString {
        var result = AttributedString()
        let isSpoken = speech.sentence == index
        for (segmentIndex, segment) in TextSegment.split(sentence.en).enumerated() {
            var piece = AttributedString(segment.text)
            if segment.isWord {
                piece.link = URL(string: "wordwalk-word://\(index)/\(segmentIndex)")
                if story.gloss(for: segment.text) != nil {
                    piece.underlineStyle = Text.LineStyle(pattern: .dot)
                }
                if selection == WordSelection(sentence: index, segment: segmentIndex) {
                    piece.backgroundColor = model.accentColor.opacity(0.35)
                } else if isSpoken, let word = speech.word, word.overlaps(segment.range) {
                    piece.backgroundColor = model.accentColor.opacity(0.28)
                }
            }
            if isSpoken, piece.backgroundColor == nil {
                piece.backgroundColor = Color.primary.opacity(0.07)
            }
            result += piece
        }
        if trailingSpace {
            result += AttributedString(" ")
        }
        return result
    }
}

/// The card for a clicked word: meaning, sound, "Add to reviews" and, from B1, the sentence's translation.
private struct WordCard: View {
    var story: Story
    var sentence: Story.Sentence
    var selection: WordSelection
    var showsSentenceTranslation: Bool
    var close: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        let segments = TextSegment.split(sentence.en)
        let token = segments.indices.contains(selection.segment) ? segments[selection.segment].text : ""
        let item = story.isName(token) ? nil : model.library.itemID(forToken: token).flatMap(model.library.word)
        HStack(alignment: .top, spacing: DS.Spacing.l) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.s) {
                    Text(verbatim: token)
                        .font(.title2.bold())
                    if let item, item.lemma.lowercased() != token.lowercased() {
                        Text(verbatim: "→ \(item.lemma)")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        model.speak(item?.lemma ?? token)
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                    }
                    .buttonStyle(.borderless)
                    .help(Text("session.listen"))
                    .accessibilityLabel(Text("session.listen"))
                }
                if let gloss = story.gloss(for: token) {
                    Text(verbatim: gloss).font(.title3)
                } else if let meaning = item?.mainMeaning?.ru {
                    Text(verbatim: meaning).font(.title3)
                } else if story.isName(token) {
                    Text("reading.name").foregroundStyle(.secondary)
                }
                if let item, !story.level.showsRussianFirst, !item.definition.isEmpty {
                    Text(verbatim: item.definition)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                if showsSentenceTranslation {
                    Text(verbatim: sentence.ru)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.top, DS.Spacing.xxs)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: DS.Spacing.s) {
                Button {
                    close()
                } label: {
                    Image(systemName: "xmark").font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel(Text("common.close"))
                if let item {
                    reviewButton(item)
                }
            }
        }
        .padding(DS.Spacing.l)
        .frame(maxWidth: 640)
        .glassEffect(in: .rect(cornerRadius: DS.Radius.l))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ui.reading.wordCard")
    }

    @ViewBuilder private func reviewButton(_ item: Word) -> some View {
        if model.learner.memory[item.id] != nil {
            Label("reading.inReviews", systemImage: "checkmark")
                .font(.callout)
                .foregroundStyle(.secondary)
        } else if model.learner.queued.contains(item.id) {
            Label("reading.queued", systemImage: "clock")
                .font(.callout)
                .foregroundStyle(.secondary)
        } else {
            Button("reading.addToReviews") { model.queueForReview(item.id) }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("ui.reading.addToReviews")
        }
    }
}

// MARK: - Questions

private struct StoryQuestionsView: View {
    var story: Story
    @Environment(AppModel.self) private var model
    @State private var answers: [Int: Int] = [:]
    @State private var recorded = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.l) {
            Text("reading.questions")
                .font(.title2.bold())
            ForEach(Array(story.questions.enumerated()), id: \.offset) { index, question in
                QuestionView(
                    question: question, number: index + 1, showsRussian: story.level.showsRussianFirst,
                    chosen: answers[index]
                ) { option in
                    guard answers[index] == nil else { return }
                    answers[index] = option
                    finishIfDone()
                }
            }
            if answers.count == story.questions.count {
                let correct = correctCount
                HStack(spacing: DS.Spacing.m) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title)
                        .foregroundStyle(DS.Palette.success)
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text("reading.done").font(.headline)
                        Text("reading.score \(correct) \(story.questions.count)")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("reading.again") {
                        answers = [:]
                        recorded = false
                    }
                }
                .card()
                .accessibilityIdentifier("ui.reading.done")
            }
        }
        .padding(.top, DS.Spacing.l)
        .onAppear {
            guard DebugLaunchOptions.answersStory, story.id == DebugLaunchOptions.story else { return }
            for (index, question) in story.questions.enumerated() {
                answers[index] = index == 0 ? (question.answer + 1) % question.options.count : question.answer
            }
            finishIfDone()
        }
    }

    private var correctCount: Int {
        story.questions.indices.filter { answers[$0] == story.questions[$0].answer }.count
    }

    private func finishIfDone() {
        guard answers.count == story.questions.count, !recorded else { return }
        recorded = true
        model.recordStoryRead(story, correct: correctCount)
    }
}

private struct QuestionView: View {
    var question: Story.Question
    var number: Int
    var showsRussian: Bool
    var chosen: Int?
    var choose: (Int) -> Void
    @State private var showsTranslation = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.s) {
                Text(verbatim: "\(number). \(question.prompt.en)")
                    .font(.headline)
                if !showsRussian {
                    Button {
                        showsTranslation.toggle()
                    } label: {
                        Image(systemName: "character.bubble")
                    }
                    .buttonStyle(.borderless)
                    .help(Text("reading.translation"))
                    .accessibilityLabel(Text("reading.translation"))
                }
            }
            if showsRussian || showsTranslation {
                Text(verbatim: question.prompt.ru)
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                Button {
                    choose(index)
                } label: {
                    HStack {
                        Text(verbatim: option)
                        Spacer()
                        if chosen != nil, index == question.answer {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(DS.Palette.success)
                        } else if chosen == index {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(DS.Palette.danger)
                        }
                    }
                    .padding(.horizontal, DS.Spacing.m)
                    .padding(.vertical, DS.Spacing.s)
                    .background(RoundedRectangle(cornerRadius: DS.Radius.m).fill(fill(index)))
                    .overlay(RoundedRectangle(cornerRadius: DS.Radius.m).strokeBorder(DS.Surface.cardStroke))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("ui.reading.q\(number).o\(index)")
            }
        }
    }

    private func fill(_ index: Int) -> Color {
        guard let chosen else { return DS.Surface.cardFill }
        if index == question.answer { return DS.Palette.success.opacity(0.18) }
        if index == chosen { return DS.Palette.danger.opacity(0.18) }
        return DS.Surface.cardFill
    }
}
