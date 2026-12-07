import SwiftUI
import WordwalkKit

/// Path (SPEC §5, §9): a vertical, linear map of units from A1 to B2 with level checkpoints and chests.
/// The map is on the left; the selected unit, checkpoint or chest is on the right.
struct PathView: View {
    enum Node: Hashable {
        case unit(String)
        case checkpoint(Level)
        case chest(String)
    }

    @Environment(AppModel.self) private var model
    @State private var selection: Node?

    var body: some View {
        let progress = model.pathProgress
        HStack(spacing: 0) {
            PathMap(progress: progress, selection: $selection)
                .frame(width: 380)
            Divider()
            detail(progress)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            if selection == nil, let unit = progress.currentUnit ?? progress.plan.units.first {
                selection = .unit(unit.id)
            }
        }
    }

    @ViewBuilder private func detail(_ progress: PathProgress) -> some View {
        ScrollView {
            Group {
                switch selection {
                case .unit(let id):
                    if let unit = progress.plan.unit(id) {
                        UnitDetail(unit: unit, progress: progress)
                    }
                case .checkpoint(let level):
                    CheckpointDetail(level: level, progress: progress)
                case .chest(let chest):
                    ChestDetail(chest: chest, state: progress.chestState(chest))
                case nil:
                    Text("path.empty").foregroundStyle(.secondary)
                }
            }
            .padding(DS.Spacing.xxl)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .id(selection)
    }
}

// MARK: - Map

private struct PathMap: View {
    var progress: PathProgress
    @Binding var selection: PathView.Node?
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    continueCard
                        .padding(.bottom, DS.Spacing.l)
                    ForEach(progress.plan.levels, id: \.self) { level in
                        Text("path.level \(level.rawValue)")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                            .padding(.top, DS.Spacing.l)
                            .padding(.bottom, DS.Spacing.s)
                            .padding(.leading, DS.Spacing.xs)
                        ForEach(progress.plan.units(at: level)) { unit in
                            nodeButton(.unit(unit.id)) {
                                UnitNode(unit: unit, progress: progress)
                            }
                            .id(PathView.Node.unit(unit.id))
                            if let chest = progress.plan.chest(after: unit) {
                                nodeButton(.chest(chest)) {
                                    ChestNode(state: progress.chestState(chest))
                                }
                            }
                        }
                        nodeButton(.checkpoint(level)) {
                            CheckpointNode(level: level, progress: progress)
                        }
                        let chest = PathPlan.checkpointChest(level)
                        nodeButton(.chest(chest)) {
                            ChestNode(state: progress.chestState(chest))
                        }
                    }
                }
                .padding(DS.Spacing.l)
            }
            .task {
                try? await Task.sleep(for: .milliseconds(60))
                if let unit = progress.currentUnit {
                    proxy.scrollTo(PathView.Node.unit(unit.id), anchor: .center)
                }
            }
        }
        .accessibilityIdentifier("ui.path.map")
    }

    private var continueCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Button {
                model.continuePath()
            } label: {
                Label("today.continuePath", systemImage: "arrow.right.circle.fill")
                    .font(.title3.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DS.Spacing.xxs)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(progress.nextStep == nil)
            .accessibilityIdentifier("ui.path.continue")
            if let step = progress.nextStep {
                NextStepText(step: step)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func nodeButton(_ node: PathView.Node, @ViewBuilder label: () -> some View) -> some View {
        Button {
            selection = node
        } label: {
            label()
                .padding(.horizontal, DS.Spacing.s)
                .padding(.vertical, DS.Spacing.xs)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: DS.Radius.m)
                        .fill(selection == node ? DS.Surface.selected : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct NextStepText: View {
    var step: PathStep

    var body: some View {
        switch step {
        case .learnWords(let unit): Text("path.next.words \(unit.number)")
        case .practiceGrammar(let unit): Text("path.next.grammar \(unit.number)")
        case .readStory(let unit): Text("path.next.story \(unit.number)")
        case .review(let unit): Text("path.next.review \(unit.number)")
        case .checkpoint(let level): Text("path.next.checkpoint \(level.rawValue)")
        }
    }
}

/// The vertical line that joins the nodes, with the node's circle on it.
private struct NodeRail<Circle: View>: View {
    var size: CGFloat
    @ViewBuilder var circle: Circle

    var body: some View {
        ZStack {
            Rectangle()
                .fill(Color.primary.opacity(0.12))
                .frame(width: 2)
            circle
                .frame(width: size, height: size)
        }
        .frame(width: 48)
    }
}

private struct UnitNode: View {
    var unit: PathUnit
    var progress: PathProgress
    @Environment(AppModel.self) private var model

    var body: some View {
        let state = progress.progress(unit)
        let isCurrent = progress.currentUnit == unit
        HStack(spacing: DS.Spacing.m) {
            NodeRail(size: 40) {
                ZStack {
                    Circle()
                        .fill(fill(state.status, isCurrent))
                    if state.status != .completed, state.status != .locked {
                        Circle()
                            .trim(from: 0, to: state.fraction)
                            .stroke(isCurrent ? Color.white.opacity(0.9) : model.accentColor, lineWidth: 3)
                            .rotationEffect(.degrees(-90))
                            .padding(2)
                    }
                    switch state.status {
                    case .completed:
                        Image(systemName: state.perfect ? "star.fill" : "checkmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                    case .locked:
                        Image(systemName: "lock.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                    case .available:
                        Text(verbatim: "\(unit.number)")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(isCurrent ? Color.white : Color.primary)
                    }
                }
            }
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(verbatim: topicTitle)
                    .fontWeight(isCurrent ? .semibold : .medium)
                    .lineLimit(2)
                    .foregroundStyle(state.status == .locked ? .secondary : .primary)
                Text("path.unitSubtitle \(unit.number) \(unit.itemIDs.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var topicTitle: String {
        model.library.grammarTopic(unit.topicID)?.localizedTitle(model.settings.language) ?? unit.id
    }

    private func fill(_ status: UnitProgress.Status, _ isCurrent: Bool) -> Color {
        switch status {
        case .completed: DS.Palette.success
        case .locked: Color.primary.opacity(0.08)
        case .available: isCurrent ? model.accentColor : Color.primary.opacity(0.1)
        }
    }
}

private struct ChestNode: View {
    var state: ChestState

    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            NodeRail(size: 30) {
                ZStack {
                    Circle().fill(
                        state == .ready
                            ? AnyShapeStyle(.tint.opacity(0.25)) : AnyShapeStyle(Color.primary.opacity(0.06)))
                    Image(systemName: state == .opened ? "gift" : "gift.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(state == .ready ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                }
            }
            Text(state == .ready ? "path.chest.ready" : state == .opened ? "path.chest.opened" : "path.chest")
                .font(.callout)
                .foregroundStyle(state == .ready ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            Spacer(minLength: 0)
        }
    }
}

private struct CheckpointNode: View {
    @Environment(\.locale) private var locale
    var level: Level
    var progress: PathProgress

    var body: some View {
        let passed = progress.checkpointPassed(level)
        HStack(spacing: DS.Spacing.m) {
            NodeRail(size: 40) {
                ZStack {
                    RoundedRectangle(cornerRadius: DS.Radius.m)
                        .fill(passed ? DS.Palette.success : Color.primary.opacity(0.1))
                    Image(systemName: "flag.checkered")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(passed ? Color.white : Color.primary)
                }
            }
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text("path.checkpoint \(level.rawValue)")
                    .fontWeight(.semibold)
                if let best = progress.checkpointBest(level) {
                    Text("path.bestScore \(best.formatted(.percent.precision(.fractionLength(0)).locale(locale)))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Details

private struct UnitDetail: View {
    @Environment(\.locale) private var locale
    var unit: PathUnit
    var progress: PathProgress
    @Environment(AppModel.self) private var model

    var body: some View {
        let state = progress.progress(unit)
        let topic = model.library.grammarTopic(unit.topicID)
        VStack(alignment: .leading, spacing: DS.Spacing.xl) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("path.unitHeader \(unit.number) \(unit.level.rawValue)")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(verbatim: topic?.localizedTitle(model.settings.language) ?? unit.id)
                    .font(.largeTitle.bold())
                    .fixedSize(horizontal: false, vertical: true)
                ProgressView(value: state.fraction)
                    .tint(state.status == .completed ? DS.Palette.success : model.accentColor)
                    .padding(.top, DS.Spacing.s)
            }
            if state.status == .locked {
                Label("path.locked", systemImage: "lock.fill")
                    .foregroundStyle(.secondary)
            }

            StepCard(
                number: 1, title: "path.step.words", done: state.wordsDone,
                detail: Text("path.wordsProgress \(state.introduced) \(state.total)")
            ) {
                Button("path.learn") { model.start(.learnWords(unit)) }
                    .disabled(state.status == .locked || state.wordsDone)
                    .accessibilityIdentifier("ui.path.learn")
            } extra: {
                UnitWords(unit: unit)
            }

            StepCard(
                number: 2, title: "path.step.grammar", done: state.grammarDone,
                detail: Text(verbatim: topic?.summary ?? "")
            ) {
                HStack(spacing: DS.Spacing.s) {
                    Button("path.reference") { model.showGrammarTopic(unit.topicID) }
                    Button("grammar.practice") { model.start(.practiceGrammar(unit)) }
                        .disabled(state.status == .locked)
                        .accessibilityIdentifier("ui.path.grammar")
                }
            } extra: {
                if state.grammarCompletion > 0, !state.grammarDone {
                    ProgressView(value: state.grammarCompletion).frame(maxWidth: 240)
                }
            }

            StoryStep(unit: unit, state: state)

            StepCard(
                number: 4, title: "path.step.review", done: state.status == .completed,
                detail: reviewDetail(state)
            ) {
                Button("path.startReview") { model.start(.review(unit)) }
                    .buttonStyle(.borderedProminent)
                    .disabled(!state.canTakeReview)
                    .accessibilityIdentifier("ui.path.review")
            } extra: {
                EmptyView()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ui.path.unit")
    }

    private func reviewDetail(_ state: UnitProgress) -> Text {
        if let best = state.bestScore {
            return Text("path.reviewBest \(best.formatted(.percent.precision(.fractionLength(0)).locale(locale)))")
        }
        if !state.canTakeReview { return Text("path.reviewLocked") }
        return Text("path.reviewInfo \(QuizBuilder.unitMix.total) \(Int(PathRecord.passMark * 100))")
    }
}

/// Step 3: the unit's story, read in the Reading section.
private struct StoryStep: View {
    var unit: PathUnit
    var state: UnitProgress
    @Environment(AppModel.self) private var model

    var body: some View {
        let story = model.library.story(forUnit: unit.id)
        StepCard(
            number: 3, title: "path.step.story", done: state.storyRead,
            detail: story.map { Text(verbatim: "\($0.title.en) · \($0.title.ru)") } ?? Text("path.storyLater")
        ) {
            if story != nil {
                Button("path.read") { model.start(.readStory(unit)) }
                    .disabled(state.status == .locked)
                    .accessibilityIdentifier("ui.path.story")
            }
        } extra: {
            EmptyView()
        }
        .opacity(story == nil ? 0.6 : 1)
    }
}

private struct StepCard<Actions: View, Extra: View>: View {
    var number: Int
    var title: LocalizedStringKey
    var done: Bool
    var detail: Text
    @ViewBuilder var actions: Actions
    @ViewBuilder var extra: Extra

    var body: some View {
        HStack(alignment: .top, spacing: DS.Spacing.m) {
            ZStack {
                Circle().fill(done ? DS.Palette.success : Color.primary.opacity(0.08))
                if done {
                    Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white)
                } else {
                    Text(verbatim: "\(number)").font(.callout.weight(.semibold))
                }
            }
            .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(title).font(.title3.weight(.semibold))
                    detail
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                extra
                actions
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// The unit's words as small chips; learned or known ones are tinted.
private struct UnitWords: View {
    var unit: PathUnit
    @Environment(AppModel.self) private var model
    @State private var expanded = false

    var body: some View {
        let ids = expanded ? unit.itemIDs : Array(unit.itemIDs.prefix(24))
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            FlowLayout(spacing: DS.Spacing.xs, alignment: .leading) {
                ForEach(ids, id: \.self) { id in
                    if let word = model.library.word(id) {
                        Text(verbatim: word.lemma)
                            .font(.callout)
                            .padding(.horizontal, DS.Spacing.s)
                            .padding(.vertical, DS.Spacing.xxs)
                            .background(
                                Capsule().fill(
                                    model.learner.memory[id] != nil
                                        ? DS.Palette.success.opacity(0.18) : Color.primary.opacity(0.06)))
                    }
                }
            }
            if unit.itemIDs.count > 24 {
                Button(expanded ? "path.showLess" : "path.showAll") { expanded.toggle() }
                    .buttonStyle(.link)
                    .font(.callout)
            }
        }
    }
}

private struct CheckpointDetail: View {
    @Environment(\.locale) private var locale
    var level: Level
    var progress: PathProgress
    @Environment(AppModel.self) private var model

    var body: some View {
        let passed = progress.checkpointPassed(level)
        VStack(alignment: .leading, spacing: DS.Spacing.xl) {
            HStack(spacing: DS.Spacing.l) {
                Image(systemName: "flag.checkered")
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(passed ? AnyShapeStyle(DS.Palette.success) : AnyShapeStyle(.tint))
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text("path.checkpoint \(level.rawValue)")
                        .font(.largeTitle.bold())
                    if passed {
                        Label("path.checkpointPassed", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(DS.Palette.success)
                    }
                }
            }
            Text("path.checkpointInfo \(QuizBuilder.checkpointMix.total) \(Int(PathRecord.passMark * 100))")
                .fixedSize(horizontal: false, vertical: true)
            if let best = progress.checkpointBest(level) {
                Text("path.bestScore \(best.formatted(.percent.precision(.fractionLength(0)).locale(locale)))")
                    .foregroundStyle(.secondary)
            }
            Button {
                model.start(.checkpoint(level))
            } label: {
                Text(passed ? "path.retakeCheckpoint" : "path.startCheckpoint").frame(minWidth: 160)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!progress.checkpointAvailable(level))
            .accessibilityIdentifier("ui.path.checkpoint")
            if !progress.checkpointAvailable(level) {
                Text("path.checkpointLocked")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct ChestDetail: View {
    var chest: String
    var state: ChestState
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: DS.Spacing.xl) {
            Image(systemName: state == .opened ? "gift" : "gift.fill")
                .font(.system(size: 96))
                .foregroundStyle(state == .locked ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
                .symbolEffect(.bounce, value: state)
                .padding(.top, DS.Spacing.xxl)
            Text(state == .opened ? "path.chest.openedTitle" : "path.chest.title")
                .font(.largeTitle.bold())
            Text(info)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 420)
            if state == .ready {
                Button {
                    model.openChest(chest)
                } label: {
                    Text("path.chest.open").frame(minWidth: 160)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("ui.path.openChest")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var info: LocalizedStringKey {
        switch state {
        case .locked: "path.chest.lockedInfo"
        case .ready: "path.chest.readyInfo \(PathRecord.xpChest)"
        case .opened: "path.chest.openedInfo"
        }
    }
}
