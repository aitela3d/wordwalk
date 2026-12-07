import SwiftUI
import WordwalkKit

/// A grammar practice over the whole window. Esc leaves, 1–4 pick an option, Return checks or
/// continues, ⌘D "I don't know", ⌘R plays the right sentence again.
struct GrammarPracticeView: View {
    @Bindable var practice: GrammarPracticeController

    var body: some View {
        VStack(spacing: 0) {
            PracticeTopBar(practice: practice)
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
                PracticeTestHooks(practice: practice)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor).ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.grammarPractice")
    }

    @ViewBuilder private var content: some View {
        switch practice.phase {
        case .summary:
            PracticeSummaryView(practice: practice)
        case .question, .feedback:
            switch practice.exercise {
            case .choose(let choose):
                ChooseFormView(practice: practice, choose: choose)
            case .fix(let fix):
                FixMistakeView(practice: practice, fix: fix)
            case nil:
                EmptyView()
            }
        }
    }
}

/// Invisible controls for UI tests (Debug builds with `WORDWALK_DEBUG_EXPOSE_ANSWERS=1` only).
private struct PracticeTestHooks: View {
    var practice: GrammarPracticeController

    var body: some View {
        ZStack {
            Text(practice.testAnswer)
                .font(.system(size: 2))
                .foregroundStyle(.clear)
                .accessibilityIdentifier("ui.debug.answer")
            Button(action: { practice.fillTestAnswer(wrong: false) }, label: { EmptyView() })
                .keyboardShortcut("9", modifiers: [.command, .option])
            Button(action: { practice.fillTestAnswer(wrong: true) }, label: { EmptyView() })
                .keyboardShortcut("9", modifiers: [.command, .option, .control])
        }
        .buttonStyle(.plain)
        .frame(height: 3)
    }
}

private struct PracticeTopBar: View {
    var practice: GrammarPracticeController
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: DS.Spacing.l) {
            Button {
                practice.close()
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

            Text(verbatim: practice.topic.localizedTitle(model.settings.language))
                .font(.headline)
                .lineLimit(1)
                .layoutPriority(1)

            ProgressView(value: practice.fractionDone)
                .progressViewStyle(.linear)
                .tint(.accentColor)
                .animation(DS.Motion.gentle, value: practice.fractionDone)

            Text(
                verbatim:
                    "\(min(practice.practice.position + 1, practice.practice.queue.count))/\(practice.practice.queue.count)"
            )
            .font(.callout.monospacedDigit())
            .foregroundStyle(.secondary)

            ExerciseBuddy(reactions: practice.reactions)
        }
        .padding(.horizontal, DS.Spacing.xl)
        .padding(.vertical, DS.Spacing.m)
    }
}

// MARK: - Choose the form

private struct ChooseFormView: View {
    var practice: GrammarPracticeController
    var choose: GrammarExercise.Choose

    private var feedback: GrammarPracticeController.Feedback? {
        if case .feedback(let feedback) = practice.phase { return feedback }
        return nil
    }

    var body: some View {
        VStack(spacing: DS.Spacing.xl) {
            Text("grammar.chooseForm")
                .font(.headline)
                .foregroundStyle(.secondary)
            VStack(spacing: DS.Spacing.s) {
                Text(verbatim: choose.prompt.replacingOccurrences(of: GrammarExercise.Choose.gap, with: "_____"))
                    .font(.title2.weight(.medium))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if practice.topic.level.showsRussianFirst, feedback == nil {
                    Text(verbatim: choose.ru)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            VStack(spacing: DS.Spacing.s) {
                ForEach(Array(choose.options.enumerated()), id: \.offset) { index, option in
                    OptionButton(number: index + 1, text: option, state: state(for: index)) {
                        practice.choose(index)
                    }
                }
            }
            if let feedback {
                PracticeFeedback(practice: practice, exercise: .choose(choose), feedback: feedback, showsVerdict: false)
            } else {
                HStack {
                    Spacer()
                    Text("grammar.keysHint")
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                    Spacer()
                }
            }
        }
    }

    private func state(for index: Int) -> OptionButton.State {
        guard let feedback else { return .idle }
        if index == choose.answer { return .right }
        if index == feedback.chosen { return .wrong }
        return .dimmed
    }
}

// MARK: - Fix the mistake

private struct FixMistakeView: View {
    @Bindable var practice: GrammarPracticeController
    var fix: GrammarExercise.Fix
    @FocusState private var focused: Bool

    private var feedback: GrammarPracticeController.Feedback? {
        if case .feedback(let feedback) = practice.phase { return feedback }
        return nil
    }

    var body: some View {
        VStack(spacing: DS.Spacing.xl) {
            Text("grammar.fixMistake")
                .font(.headline)
                .foregroundStyle(.secondary)
            VStack(spacing: DS.Spacing.s) {
                Text(verbatim: fix.wrong)
                    .font(.title2.weight(.medium))
                    .strikethrough(feedback != nil, color: DS.Palette.danger.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if practice.topic.level.showsRussianFirst, feedback == nil {
                    Text(verbatim: fix.ru)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            if let feedback {
                PracticeFeedback(practice: practice, exercise: .fix(fix), feedback: feedback, showsVerdict: true)
            } else {
                answerField
            }
        }
    }

    private var answerField: some View {
        VStack(spacing: DS.Spacing.m) {
            TextField("grammar.fixPlaceholder", text: $practice.input, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 22, weight: .medium, design: .rounded))
                .multilineTextAlignment(.center)
                .lineLimit(1...3)
                .autocorrectionDisabled()
                .focused($focused)
                .task {
                    // The field must be in the window before it can take focus.
                    try? await Task.sleep(for: .milliseconds(40))
                    focused = true
                }
                .onSubmit { practice.submit() }
                .padding(.vertical, DS.Spacing.m)
                .padding(.horizontal, DS.Spacing.l)
                .background(RoundedRectangle(cornerRadius: DS.Radius.l).fill(Color.primary.opacity(0.05)))
                .overlay(
                    RoundedRectangle(cornerRadius: DS.Radius.l)
                        .strokeBorder(focused ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.1)))
                )
                .accessibilityIdentifier("ui.session.answer")

            if let note = practice.note {
                Label(note, systemImage: "info.circle.fill")
                    .foregroundStyle(.orange)
            }

            HStack(spacing: DS.Spacing.m) {
                Button("session.dontKnow") { practice.giveUp() }
                    .keyboardShortcut("d", modifiers: .command)
                Spacer()
                Button {
                    practice.submit()
                } label: {
                    Text("session.check").frame(minWidth: 110)
                }
                .buttonStyle(.borderedProminent)
                .disabled(practice.input.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityIdentifier("ui.session.check")
            }
            .controlSize(.large)
        }
    }
}

// MARK: - Feedback

/// The verdict, the right sentence with audio and its translation, why it is right, and Continue.
private struct PracticeFeedback: View {
    var practice: GrammarPracticeController
    var exercise: GrammarExercise
    var feedback: GrammarPracticeController.Feedback
    /// Choose exercises already show the verdict on the options.
    var showsVerdict: Bool

    private var rightSentence: String { feedback.expected ?? exercise.rightSentence }

    var body: some View {
        VStack(spacing: DS.Spacing.l) {
            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.m) {
                    Image(systemName: feedback.correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(feedback.correct ? DS.Palette.success : DS.Palette.danger)
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text(feedback.correct ? "session.correct" : "session.wrong")
                            .font(.title3.weight(.semibold))
                            .accessibilityIdentifier(feedback.correct ? "ui.feedback.correct" : "ui.feedback.wrong")
                        if let written = feedback.informalNote {
                            Text("session.informalNote \(written)")
                                .foregroundStyle(.secondary)
                        }
                        if showsVerdict, !feedback.correct, !feedback.diff.isEmpty {
                            DiffText(segments: feedback.diff)
                                .font(.body.monospaced())
                        }
                        HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.s) {
                            Text(verbatim: rightSentence)
                                .font(.title3.weight(.medium))
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                            Button {
                                practice.speak(rightSentence)
                            } label: {
                                Image(systemName: "speaker.wave.2.fill").foregroundStyle(.tint)
                            }
                            .buttonStyle(.plain)
                            .keyboardShortcut("r", modifiers: .command)
                            .help(Text("session.replay"))
                            .accessibilityLabel(Text("session.replay"))
                        }
                        Text(verbatim: exercise.ru)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                Divider()
                Label {
                    Text(verbatim: exercise.explain)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "lightbulb.fill").foregroundStyle(DS.Palette.honey)
                }
            }
            .padding(DS.Spacing.l)
            .background(
                RoundedRectangle(cornerRadius: DS.Radius.l)
                    .fill((feedback.correct ? DS.Palette.success : DS.Palette.danger).opacity(0.10))
            )

            HStack {
                Spacer()
                Button {
                    practice.next()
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
}

// MARK: - Summary

private struct PracticeSummaryView: View {
    @Environment(\.locale) private var locale
    var practice: GrammarPracticeController

    var body: some View {
        let state = practice.practice
        let share = state.answered == 0 ? 0 : Double(state.firstTryCorrect) / Double(state.answered)
        VStack(spacing: DS.Spacing.xl) {
            MascotView(mood: share >= 0.8 ? .pride : .joy, height: 200)
            Text("grammar.done.title")
                .font(.largeTitle.bold())
            HStack(spacing: DS.Spacing.l) {
                SummaryTile(value: "\(state.firstTryCorrect)/\(state.answered)", label: "grammar.done.firstTry")
                SummaryTile(
                    value: practice.topicCompletion.formatted(.percent.precision(.fractionLength(0)).locale(locale)),
                    label: "grammar.done.topic")
                SummaryTile(value: "+\(practice.earnedXP)", label: "session.done.xp")
            }
            HStack(spacing: DS.Spacing.m) {
                Button {
                    practice.again()
                } label: {
                    Text("grammar.again").frame(minWidth: 140)
                }
                .keyboardShortcut("r", modifiers: .command)
                .accessibilityIdentifier("ui.grammar.again")
                Button {
                    practice.close()
                } label: {
                    Text("session.done.finish").frame(minWidth: 140)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("ui.session.finish")
            }
            .controlSize(.large)
        }
    }
}
