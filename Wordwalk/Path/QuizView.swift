import SwiftUI
import WordwalkKit

/// A unit review or a level checkpoint over the whole window. Esc leaves (nothing is saved until the
/// end), Return checks, 1–4 pick an option, ⌘D "I don't know".
struct QuizView: View {
    @Bindable var quiz: QuizController

    var body: some View {
        VStack(spacing: 0) {
            QuizTopBar(quiz: quiz)
            ScrollView {
                VStack(spacing: DS.Spacing.xl) {
                    content
                }
                .frame(maxWidth: 680)
                .padding(.horizontal, DS.Spacing.xxl)
                .padding(.vertical, DS.Spacing.xxxl)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            if DebugLaunchOptions.exposesAnswers {
                QuizTestHooks(quiz: quiz)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor).ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.quiz")
    }

    @ViewBuilder private var content: some View {
        switch quiz.phase {
        case .summary:
            QuizSummaryView(quiz: quiz)
        case .question:
            if let question = quiz.question {
                QuestionView(quiz: quiz, question: question)
                    .id(quiz.index)
            }
        }
    }
}

private struct QuizTestHooks: View {
    var quiz: QuizController

    var body: some View {
        ZStack {
            Text(quiz.testAnswer)
                .font(.system(size: 2))
                .foregroundStyle(.clear)
                .accessibilityIdentifier("ui.debug.answer")
            Button(action: { quiz.fillTestAnswer(wrong: false) }, label: { EmptyView() })
                .keyboardShortcut("9", modifiers: [.command, .option])
            Button(action: { quiz.fillTestAnswer(wrong: true) }, label: { EmptyView() })
                .keyboardShortcut("9", modifiers: [.command, .option, .control])
        }
        .buttonStyle(.plain)
        .frame(height: 3)
    }
}

private struct QuizTopBar: View {
    var quiz: QuizController
    @State private var confirmsLeaving = false

    var body: some View {
        HStack(spacing: DS.Spacing.l) {
            Button {
                // Nothing is saved until the end, so ask before throwing answers away.
                if quiz.phase == .question, !quiz.answers.isEmpty {
                    confirmsLeaving = true
                } else {
                    quiz.close()
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.title3.weight(.semibold))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .help(Text("quiz.leave"))
            .accessibilityLabel(Text("quiz.leave"))
            .accessibilityIdentifier("ui.session.close")
            .confirmationDialog("quiz.leaveTitle", isPresented: $confirmsLeaving) {
                Button("quiz.leaveConfirm", role: .destructive) { quiz.close() }
                Button("quiz.keepGoing", role: .cancel) {}
            } message: {
                Text("quiz.leaveMessage")
            }

            QuizTitle(kind: quiz.kind)
                .font(.headline)
                .lineLimit(1)
                .layoutPriority(1)

            ProgressView(value: quiz.fractionDone)
                .progressViewStyle(.linear)
                .tint(.accentColor)
                .animation(DS.Motion.gentle, value: quiz.fractionDone)

            Text(verbatim: "\(min(quiz.index + 1, quiz.questions.count))/\(quiz.questions.count)")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, DS.Spacing.xl)
        .padding(.vertical, DS.Spacing.l)
    }
}

struct QuizTitle: View {
    var kind: QuizController.Kind

    var body: some View {
        switch kind {
        case .unit(let unit): Text("quiz.unitTitle \(unit.number)")
        case .checkpoint(let level): Text("quiz.checkpointTitle \(level.rawValue)")
        }
    }
}

// MARK: - Questions

private struct QuestionView: View {
    @Bindable var quiz: QuizController
    var question: QuizQuestion

    var body: some View {
        switch question {
        case .typeEnglish(let id):
            if let word = quiz.word(id) {
                TypedQuestion(quiz: quiz, instruction: "session.typeInEnglish") {
                    VStack(spacing: DS.Spacing.s) {
                        Text(verbatim: word.mainMeaning?.ru ?? "")
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .multilineTextAlignment(.center)
                        if let hint = word.mainMeaning?.hint {
                            Text(verbatim: hint)
                                .font(.title3)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                    }
                }
            }
        case .cloze(_, let cloze):
            TypedQuestion(quiz: quiz, instruction: "session.fillTheGap") {
                VStack(spacing: DS.Spacing.s) {
                    Text(verbatim: cloze.sentence)
                        .font(.title2.weight(.medium))
                        .multilineTextAlignment(.center)
                    if quiz.level.showsRussianFirst {
                        Text(verbatim: cloze.translation)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
            }
        case .tiles(let tiles):
            TilesQuestion(quiz: quiz, tiles: tiles)
        case .grammar(let topicID, let number):
            if let topic = quiz.topic(topicID), topic.exercises.indices.contains(number) {
                switch topic.exercises[number] {
                case .choose(let choose):
                    ChooseQuestion(quiz: quiz, choose: choose)
                case .fix(let fix):
                    TypedQuestion(quiz: quiz, instruction: "grammar.fixMistake", placeholder: "grammar.fixPlaceholder")
                    {
                        VStack(spacing: DS.Spacing.s) {
                            Text(verbatim: fix.wrong)
                                .font(.title2.weight(.medium))
                                .multilineTextAlignment(.center)
                            if quiz.level.showsRussianFirst {
                                Text(verbatim: fix.ru)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        case .matchPairs(let ids):
            MatchPairsQuestion(quiz: quiz, words: ids.compactMap(quiz.word))
        }
    }
}

/// A prompt, an answer field, "I don't know" and Check.
private struct TypedQuestion<Prompt: View>: View {
    @Bindable var quiz: QuizController
    var instruction: LocalizedStringKey
    var placeholder: LocalizedStringKey = "session.answerPlaceholder"
    @ViewBuilder var prompt: Prompt

    var body: some View {
        VStack(spacing: DS.Spacing.xl) {
            Text(instruction)
                .font(.headline)
                .foregroundStyle(.secondary)
            prompt
            AnswerField(quiz: quiz, placeholder: placeholder)
        }
    }
}

private struct AnswerField: View {
    @Bindable var quiz: QuizController
    var placeholder: LocalizedStringKey
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: DS.Spacing.m) {
            TextField(placeholder, text: $quiz.input, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 24, weight: .medium, design: .rounded))
                .multilineTextAlignment(.center)
                .lineLimit(1...3)
                .autocorrectionDisabled()
                .focused($focused)
                .task {
                    try? await Task.sleep(for: .milliseconds(40))
                    focused = true
                }
                .onSubmit { quiz.submit() }
                .padding(.vertical, DS.Spacing.m)
                .padding(.horizontal, DS.Spacing.l)
                .background(RoundedRectangle(cornerRadius: DS.Radius.l).fill(Color.primary.opacity(0.05)))
                .overlay(
                    RoundedRectangle(cornerRadius: DS.Radius.l)
                        .strokeBorder(focused ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.1)))
                )
                .accessibilityIdentifier("ui.session.answer")
            if let note = quiz.note {
                Label(note, systemImage: "info.circle.fill")
                    .foregroundStyle(.orange)
            }
            HStack(spacing: DS.Spacing.m) {
                Button("session.dontKnow") { quiz.giveUp() }
                    .keyboardShortcut("d", modifiers: .command)
                Spacer()
                Button {
                    quiz.submit()
                } label: {
                    Text("session.check").frame(minWidth: 110)
                }
                .buttonStyle(.borderedProminent)
                .disabled(quiz.input.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityIdentifier("ui.session.check")
            }
            .controlSize(.large)
        }
    }
}

private struct TilesQuestion: View {
    @Bindable var quiz: QuizController
    var tiles: Tiles

    var body: some View {
        VStack(spacing: DS.Spacing.xl) {
            Text("quiz.buildSentence")
                .font(.headline)
                .foregroundStyle(.secondary)
            Text(verbatim: tiles.russian)
                .font(.title2.weight(.medium))
                .multilineTextAlignment(.center)
            FlowLayout(spacing: DS.Spacing.s) {
                ForEach(Array(tiles.tiles.enumerated()), id: \.offset) { _, tile in
                    Button {
                        quiz.appendTile(tile)
                    } label: {
                        Text(verbatim: tile)
                            .font(.title3)
                            .padding(.horizontal, DS.Spacing.m)
                            .padding(.vertical, DS.Spacing.s)
                            .background(RoundedRectangle(cornerRadius: DS.Radius.m).fill(Color.primary.opacity(0.07)))
                            .overlay(RoundedRectangle(cornerRadius: DS.Radius.m).strokeBorder(DS.Surface.cardStroke))
                            .opacity(used(tile) ? 0.35 : 1)
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity)
            AnswerField(quiz: quiz, placeholder: "quiz.tilesPlaceholder")
            Button("quiz.removeWord") { quiz.removeLastTile() }
                .buttonStyle(.link)
                .font(.callout)
        }
    }

    /// A tile looks used while the typed answer already has as many copies of it as there are tiles.
    private func used(_ tile: String) -> Bool {
        let typed = quiz.input.lowercased().split(separator: " ").map(String.init)
        let inAnswer = typed.filter { $0 == tile.lowercased() }.count
        let available = tiles.tiles.filter { $0.lowercased() == tile.lowercased() }.count
        return inAnswer >= available
    }
}

private struct ChooseQuestion: View {
    var quiz: QuizController
    var choose: GrammarExercise.Choose

    var body: some View {
        VStack(spacing: DS.Spacing.xl) {
            Text("grammar.chooseForm")
                .font(.headline)
                .foregroundStyle(.secondary)
            VStack(spacing: DS.Spacing.s) {
                Text(verbatim: choose.prompt.replacingOccurrences(of: GrammarExercise.Choose.gap, with: "_____"))
                    .font(.title2.weight(.medium))
                    .multilineTextAlignment(.center)
                if quiz.level.showsRussianFirst {
                    Text(verbatim: choose.ru)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            VStack(spacing: DS.Spacing.s) {
                ForEach(Array(choose.options.enumerated()), id: \.offset) { index, option in
                    OptionButton(number: index + 1, text: option, state: .idle) {
                        quiz.choose(index)
                    }
                }
            }
            Text("grammar.keysHint")
                .font(.callout)
                .foregroundStyle(.tertiary)
        }
    }
}

/// Match 5 English items with their Russian meanings: 1–5 pick on the left, 6–0 on the right.
private struct MatchPairsQuestion: View {
    var quiz: QuizController
    var words: [Word]

    var body: some View {
        let right = Choices.shuffled(words, seed: words.count &+ quiz.index &* 31)
        VStack(spacing: DS.Spacing.xl) {
            Text("quiz.matchPairs")
                .font(.headline)
                .foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: DS.Spacing.l) {
                VStack(spacing: DS.Spacing.s) {
                    ForEach(Array(words.enumerated()), id: \.element.id) { index, word in
                        PairButton(
                            key: "\(index + 1)", text: word.lemma, matched: quiz.matched.contains(word.id),
                            selected: quiz.selectedLeft == word.id, wrong: false
                        ) {
                            quiz.selectLeft(word.id)
                        }
                    }
                }
                VStack(spacing: DS.Spacing.s) {
                    ForEach(Array(right.enumerated()), id: \.element.id) { index, word in
                        PairButton(
                            key: index == 4 ? "0" : "\(index + 6)", text: word.mainMeaning?.ru ?? "",
                            matched: quiz.matched.contains(word.id), selected: false, wrong: quiz.wrongFlash == word.id
                        ) {
                            quiz.selectRight(word.id)
                        }
                    }
                }
            }
            Text("quiz.pairsHint")
                .font(.callout)
                .foregroundStyle(.tertiary)
        }
    }
}

private struct PairButton: View {
    var key: String
    var text: String
    var matched: Bool
    var selected: Bool
    var wrong: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.m) {
                Text(verbatim: key)
                    .font(.callout.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .background(RoundedRectangle(cornerRadius: DS.Radius.s).fill(Color.primary.opacity(0.07)))
                Text(verbatim: text)
                    .font(.title3)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if matched {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(DS.Palette.success)
                }
            }
            .padding(.horizontal, DS.Spacing.l)
            .padding(.vertical, DS.Spacing.m)
            .background(RoundedRectangle(cornerRadius: DS.Radius.m).fill(fill))
            .overlay(
                RoundedRectangle(cornerRadius: DS.Radius.m)
                    .strokeBorder(
                        selected ? AnyShapeStyle(.tint) : AnyShapeStyle(DS.Surface.cardStroke),
                        lineWidth: selected ? 2 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: DS.Radius.m))
            .opacity(matched ? 0.5 : 1)
            .animation(DS.Motion.quick, value: wrong)
        }
        .buttonStyle(.plain)
        .disabled(matched)
        .keyboardShortcut(KeyEquivalent(Character(key)), modifiers: [])
    }

    private var fill: Color {
        if matched { return DS.Palette.success.opacity(0.15) }
        if wrong { return DS.Palette.danger.opacity(0.2) }
        return Color.primary.opacity(0.045)
    }
}

// MARK: - Summary

private struct QuizSummaryView: View {
    @Environment(\.locale) private var locale
    var quiz: QuizController

    var body: some View {
        VStack(spacing: DS.Spacing.xl) {
            MascotView(mood: quiz.passed ? .pride : .thinking, height: 180)
            VStack(spacing: DS.Spacing.s) {
                Text(quiz.passed ? "quiz.passed" : "quiz.notYet")
                    .font(.largeTitle.bold())
                Text("quiz.passMark \(Int(PathRecord.passMark * 100))")
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: DS.Spacing.l) {
                SummaryTile(
                    value: quiz.score.formatted(.percent.precision(.fractionLength(0)).locale(locale)),
                    label: "quiz.score")
                SummaryTile(value: "\(quiz.correctCount)/\(quiz.scoredTotal)", label: "quiz.right")
                SummaryTile(value: "+\(quiz.earnedXP)", label: "session.done.xp")
            }
            if !quiz.mistakes.isEmpty {
                VStack(alignment: .leading, spacing: DS.Spacing.m) {
                    Text("quiz.mistakes")
                        .font(.title3.weight(.semibold))
                    ForEach(quiz.mistakes) { mistake in
                        MistakeLine(mistake: mistake, speak: quiz.speak)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            }
            HStack(spacing: DS.Spacing.m) {
                Button {
                    quiz.again()
                } label: {
                    Text("quiz.again").frame(minWidth: 140)
                }
                .keyboardShortcut("r", modifiers: .command)
                .accessibilityIdentifier("ui.quiz.again")
                Button {
                    quiz.close()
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

private struct MistakeLine: View {
    var mistake: QuizController.Answer
    var speak: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text(verbatim: mistake.prompt)
                .foregroundStyle(.secondary)
            if !mistake.given.isEmpty {
                Label {
                    Text(verbatim: mistake.given).strikethrough(color: DS.Palette.danger.opacity(0.7))
                } icon: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(DS.Palette.danger)
                }
            }
            Label {
                HStack(spacing: DS.Spacing.s) {
                    Text(verbatim: mistake.expected).fontWeight(.medium)
                    Button {
                        speak(mistake.expected)
                    } label: {
                        Image(systemName: "speaker.wave.2.fill").foregroundStyle(.tint)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("word.listen"))
                }
            } icon: {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(DS.Palette.success)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Lays out views in rows, wrapping like text.
struct FlowLayout: Layout {
    var spacing: CGFloat
    var alignment: HorizontalAlignment = .center

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(subviews, width: bounds.width)
        var y = bounds.minY
        for row in rows {
            var x =
                switch alignment {
                case .leading: bounds.minX
                case .trailing: bounds.maxX - row.width
                default: bounds.minX + (bounds.width - row.width) / 2
                }
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].indices.isEmpty ? size.width : size.width + spacing
            if rows[rows.count - 1].width + extra > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width += row.indices.isEmpty ? size.width : size.width + spacing
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows
    }
}
