import SwiftUI
import WordwalkKit

/// A study session over the whole window: one exercise at a time, full keyboard control.
/// Return checks or continues, Esc leaves, 1–4 pick an option, ⌘K hint, ⌘D "I don't know",
/// ⌘R replay, ⌘E "Too easy" / "I know this".
struct SessionView: View {
    @Bindable var session: SessionController

    var body: some View {
        VStack(spacing: 0) {
            SessionTopBar(session: session)
            ScrollView {
                VStack(spacing: DS.Spacing.xl) {
                    content
                }
                .frame(maxWidth: 640)
                .padding(.horizontal, DS.Spacing.xxl)
                .padding(.vertical, DS.Spacing.xxxl)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            if DebugLaunchOptions.exposesAnswers {
                TestHooks(session: session)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor).ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.session")
    }

    @ViewBuilder private var content: some View {
        switch session.phase {
        case .summary:
            SessionSummaryView(session: session)
        case .question, .feedback:
            if let exercise = session.exercise, let word = session.word {
                switch exercise.kind {
                case .intro:
                    IntroCard(session: session, word: word)
                case .chooseMeaning:
                    ChooseMeaningView(session: session, word: word)
                case .typeEnglish, .listenType, .cloze:
                    TypingView(session: session, word: word, kind: exercise.kind)
                }
            }
        }
    }
}

/// Invisible controls for UI tests (Debug builds with `WORDWALK_DEBUG_EXPOSE_ANSWERS=1` only):
/// the current answer as text, ⌥⌘9 fills in the right answer and ⌃⌥⌘9 a near miss.
/// (⌥⌘8 is taken by the system Zoom.)
/// Space replays the audio on screens without a text field (SPEC §16).
private struct SpaceReplay: View {
    var session: SessionController

    var body: some View {
        Button(action: { session.replay() }, label: { EmptyView() })
            .buttonStyle(.plain)
            .keyboardShortcut(.space, modifiers: [])
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
    }
}

private struct TestHooks: View {
    var session: SessionController

    var body: some View {
        ZStack {
            Text(session.testAnswer)
                .font(.system(size: 2))
                .foregroundStyle(.clear)
                .accessibilityIdentifier("ui.debug.answer")
            Button(action: { session.fillTestAnswer(wrong: false) }, label: { EmptyView() })
                .keyboardShortcut("9", modifiers: [.command, .option])
            Button(action: { session.fillTestAnswer(wrong: true) }, label: { EmptyView() })
                .keyboardShortcut("9", modifiers: [.command, .option, .control])
        }
        .buttonStyle(.plain)
        .frame(height: 3)
    }
}

private struct SessionTopBar: View {
    var session: SessionController

    var body: some View {
        HStack(spacing: DS.Spacing.l) {
            Button {
                session.close()
            } label: {
                Image(systemName: "xmark")
                    .font(.title3.weight(.semibold))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .help(Text("session.leave"))
            .accessibilityLabel(Text("session.leave"))
            .accessibilityIdentifier("ui.session.close")

            ProgressView(value: session.engine.fractionDone)
                .progressViewStyle(.linear)
                .tint(.accentColor)
                .animation(DS.Motion.gentle, value: session.engine.fractionDone)

            Text(verbatim: "\(session.engine.doneCount)/\(session.engine.itemCount)")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)

            ExerciseBuddy(reactions: session.reactions)
        }
        .padding(.horizontal, DS.Spacing.xl)
        .padding(.vertical, DS.Spacing.m)
    }
}

// MARK: - Intro

private struct IntroCard: View {
    var session: SessionController
    var word: Word
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: DS.Spacing.xl) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.tint)
                .background(SpaceReplay(session: session))
            WordCardView(word: word, card: nil, compact: true)
                .card()
            HStack(spacing: DS.Spacing.m) {
                Button("session.iKnowThis") { session.introKnown() }
                    .keyboardShortcut("e", modifiers: .command)
                    .help(Text("session.iKnowThis.help"))
                Button {
                    session.introGotIt()
                } label: {
                    Text("session.gotIt").frame(minWidth: 140)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("ui.session.gotIt")
            }
            .controlSize(.large)
        }
    }

    private var title: LocalizedStringKey {
        switch word.kind {
        case .phrase: "session.newPhrase"
        case .contraction: "session.newContraction"
        case .word, .spoken, .mine: "session.newWord"
        }
    }
}

// MARK: - Choose the meaning

private struct ChooseMeaningView: View {
    var session: SessionController
    var word: Word

    private var feedback: SessionController.Feedback? {
        if case .feedback(let feedback) = session.phase { return feedback }
        return nil
    }

    var body: some View {
        VStack(spacing: DS.Spacing.xl) {
            Text(word.isContraction ? "session.chooseFullForm" : "session.chooseMeaning")
                .font(.headline)
                .foregroundStyle(.secondary)
                .background(SpaceReplay(session: session))
            HStack(spacing: DS.Spacing.m) {
                Text(verbatim: word.lemma)
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                SpeakButton(text: word.lemma)
            }
            VStack(spacing: DS.Spacing.s) {
                ForEach(Array(session.choice.options.enumerated()), id: \.offset) { index, option in
                    OptionButton(
                        number: index + 1, text: option, state: state(for: index)
                    ) {
                        session.choose(index)
                    }
                    .disabled(feedback != nil)
                }
            }
            if feedback != nil {
                ContinueBar(session: session, correct: feedback?.correct ?? false)
            } else {
                Button("session.dontKnow") { session.giveUp() }
                    .keyboardShortcut("d", modifiers: .command)
            }
        }
    }

    private func state(for index: Int) -> OptionButton.State {
        guard let feedback else { return .idle }
        if index == session.choice.correct { return .right }
        if index == feedback.chosen { return .wrong }
        return .dimmed
    }
}

struct OptionButton: View {
    enum State {
        case idle, right, wrong, dimmed
    }

    var number: Int
    var text: String
    var state: State
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.m) {
                Text(verbatim: "\(number)")
                    .font(.callout.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .background(RoundedRectangle(cornerRadius: DS.Radius.s).fill(Color.primary.opacity(0.07)))
                Text(verbatim: text)
                    .font(.title3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if state == .right {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(DS.Palette.success)
                } else if state == .wrong {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(DS.Palette.danger)
                }
            }
            .padding(.horizontal, DS.Spacing.l)
            .padding(.vertical, DS.Spacing.m)
            .background(
                RoundedRectangle(cornerRadius: DS.Radius.m)
                    .fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DS.Radius.m)
                    .strokeBorder(Color.primary.opacity(0.08))
            )
            .contentShape(RoundedRectangle(cornerRadius: DS.Radius.m))
            .opacity(state == .dimmed ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .keyboardShortcut(KeyEquivalent(Character(String(number))), modifiers: [])
        .accessibilityIdentifier("ui.option\(number)")
    }

    private var fill: Color {
        switch state {
        case .right: DS.Palette.success.opacity(0.18)
        case .wrong: DS.Palette.danger.opacity(0.18)
        default: Color.primary.opacity(0.045)
        }
    }
}

// MARK: - Typing exercises

private struct TypingView: View {
    @Bindable var session: SessionController
    var word: Word
    var kind: ExerciseKind
    @FocusState private var focused: Bool

    private var feedback: SessionController.Feedback? {
        if case .feedback(let feedback) = session.phase { return feedback }
        return nil
    }

    var body: some View {
        VStack(spacing: DS.Spacing.xl) {
            Text(instruction)
                .font(.headline)
                .foregroundStyle(.secondary)
            prompt
            if let feedback {
                FeedbackView(session: session, word: word, feedback: feedback, typed: session.input)
            } else {
                answerField
            }
        }
    }

    private var instruction: LocalizedStringKey {
        switch kind {
        case .listenType: "session.listenAndType"
        case .cloze:
            switch word.kind {
            case .phrase: "session.fillTheGapPhrase"
            case .contraction: "session.fillTheGapContraction"
            case .word, .spoken, .mine: "session.fillTheGap"
            }
        default: word.isContraction ? "session.typeContraction" : "session.typeInEnglish"
        }
    }

    @ViewBuilder private var prompt: some View {
        switch kind {
        case .listenType:
            Button {
                session.replay()
            } label: {
                Image(systemName: "speaker.wave.3.fill")
                    .font(.system(size: 40))
                    .frame(width: 96, height: 96)
                    .background(Circle().fill(Color.accentColor.opacity(0.15)))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
            .keyboardShortcut("r", modifiers: .command)
            .help(Text("session.replay"))
            .accessibilityLabel(Text("session.replay"))
        case .cloze:
            VStack(spacing: DS.Spacing.s) {
                Text(verbatim: session.cloze?.sentence ?? "")
                    .font(.title2.weight(.medium))
                    .multilineTextAlignment(.center)
                if word.level.showsRussianFirst, let translation = session.cloze?.translation {
                    Text(verbatim: translation)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
        default:
            VStack(spacing: DS.Spacing.s) {
                // A contraction is asked from its full form: "will not" → won't.
                Text(verbatim: word.mainFull ?? word.mainMeaning?.ru ?? "")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                if word.isContraction, let meaning = word.mainMeaning?.ru {
                    Text(verbatim: meaning)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                } else if let hint = word.mainMeaning?.hint {
                    Text(verbatim: hint)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
        }
    }

    private var answerField: some View {
        VStack(spacing: DS.Spacing.m) {
            TextField("session.answerPlaceholder", text: $session.input)
                .textFieldStyle(.plain)
                .font(.system(size: 26, weight: .medium, design: .rounded))
                .multilineTextAlignment(.center)
                .autocorrectionDisabled()
                .focused($focused)
                .task {
                    // The field must be in the window before it can take focus.
                    try? await Task.sleep(for: .milliseconds(40))
                    focused = true
                }
                .onSubmit { session.submit() }
                .padding(.vertical, DS.Spacing.m)
                .padding(.horizontal, DS.Spacing.l)
                .background(RoundedRectangle(cornerRadius: DS.Radius.l).fill(Color.primary.opacity(0.05)))
                .overlay(
                    RoundedRectangle(cornerRadius: DS.Radius.l)
                        .strokeBorder(focused ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.1)))
                )
                .accessibilityIdentifier("ui.session.answer")

            if let hint = session.hintText {
                Text("session.hintShown \(hint)")
                    .foregroundStyle(.secondary)
                    .monospaced()
            }
            if let note = session.note {
                Label(note, systemImage: "info.circle.fill")
                    .foregroundStyle(.orange)
            }

            HStack(spacing: DS.Spacing.m) {
                Button("session.hint") { session.revealHint() }
                    .keyboardShortcut("k", modifiers: .command)
                Button("session.dontKnow") { session.giveUp() }
                    .keyboardShortcut("d", modifiers: .command)
                if kind == .typeEnglish || kind == .listenType {
                    Button("session.listen") { session.replay() }
                        .keyboardShortcut("r", modifiers: .command)
                        .disabled(kind == .typeEnglish)
                        .opacity(kind == .typeEnglish ? 0 : 1)
                }
                Spacer()
                Button {
                    session.submit()
                } label: {
                    Text("session.check").frame(minWidth: 110)
                }
                .buttonStyle(.borderedProminent)
                .disabled(session.input.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityIdentifier("ui.session.check")
            }
            .controlSize(.large)
        }
    }
}

// MARK: - Feedback

private struct FeedbackView: View {
    var session: SessionController
    var word: Word
    var feedback: SessionController.Feedback
    var typed: String

    var body: some View {
        VStack(spacing: DS.Spacing.l) {
            HStack(spacing: DS.Spacing.m) {
                Image(systemName: feedback.correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.title)
                    .foregroundStyle(feedback.correct ? DS.Palette.success : DS.Palette.danger)
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(feedback.correct ? "session.correct" : "session.wrong")
                        .font(.title3.weight(.semibold))
                    if let written = feedback.informalNote {
                        Text("session.informalNote \(written)")
                            .foregroundStyle(.secondary)
                    }
                    if !feedback.correct, !feedback.diff.isEmpty {
                        DiffText(segments: feedback.diff)
                            .font(.title3.monospaced())
                    }
                    if !feedback.correct {
                        Text("session.rightAnswer \(feedback.expected)")
                            .font(.title3)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(DS.Spacing.l)
            .background(
                RoundedRectangle(cornerRadius: DS.Radius.l)
                    .fill((feedback.correct ? DS.Palette.success : DS.Palette.danger).opacity(0.12))
            )

            WordCardView(word: word, card: session.card(for: word.id), compact: true)
                .card()

            ContinueBar(session: session, correct: feedback.correct)
        }
    }
}

/// Learner's answer against the right one: extra letters struck out in red, missing letters in green.
struct DiffText: View {
    var segments: [DiffSegment]

    var body: some View {
        Text(attributed)
    }

    private var attributed: AttributedString {
        var result = AttributedString()
        for segment in segments {
            switch segment {
            case .same(let text):
                result += AttributedString(text)
            case .extra(let text):
                var piece = AttributedString(text)
                piece.foregroundColor = DS.Palette.danger
                piece.strikethroughStyle = .single
                result += piece
            case .missing(let text):
                var piece = AttributedString(text)
                piece.foregroundColor = DS.Palette.success
                piece.underlineStyle = .single
                result += piece
            }
        }
        return result
    }
}

private struct ContinueBar: View {
    var session: SessionController
    var correct: Bool

    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            if correct {
                Button("session.tooEasy") { session.next(tooEasy: true) }
                    .keyboardShortcut("e", modifiers: .command)
                    .help(Text("session.tooEasy.help"))
            }
            Spacer()
            Button {
                session.next()
            } label: {
                Text("session.continue").frame(minWidth: 140)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("ui.session.continue")
        }
        .controlSize(.large)
    }
}

// MARK: - Summary

private struct SessionSummaryView: View {
    @Environment(\.locale) private var locale
    var session: SessionController
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: DS.Spacing.xl) {
            MascotView(mood: .joy, height: 200)
            Text("session.done.title")
                .font(.largeTitle.bold())
            HStack(spacing: DS.Spacing.l) {
                SummaryTile(value: "\(session.engine.answerCount)", label: "session.done.answers")
                SummaryTile(value: accuracy, label: "session.done.accuracy")
                SummaryTile(value: "\(session.engine.newLearned.count)", label: "session.done.newWords")
                SummaryTile(value: "+\(session.earnedXP)", label: "session.done.xp")
            }
            HStack(spacing: DS.Spacing.m) {
                if !session.shadowingLines.isEmpty {
                    Button {
                        session.startShadowing()
                    } label: {
                        Label("shadowing.start", systemImage: "mic.fill").frame(minWidth: 160)
                    }
                    .controlSize(.large)
                    .help(Text("shadowing.startHelp"))
                }
                finishButton
            }
        }
    }

    private var finishButton: some View {
        Group {
            Button {
                session.close()
            } label: {
                Text("session.done.finish").frame(minWidth: 160)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("ui.session.finish")
        }
    }

    private var accuracy: String {
        guard session.engine.answerCount > 0 else { return "—" }
        let share = Double(session.engine.correctCount) / Double(session.engine.answerCount)
        return share.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    }
}

struct SummaryTile: View {
    var value: String
    var label: LocalizedStringKey

    var body: some View {
        VStack(spacing: DS.Spacing.xs) {
            Text(verbatim: value)
                .font(.title.weight(.bold).monospacedDigit())
            Text(label)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(minWidth: 110)
        .card()
    }
}
