import Charts
import SwiftUI
import WordwalkKit

/// Basic stats (SPEC §11): NGSL progress and text coverage, Spoken extras, phrases and contractions,
/// accuracy, streak, the Path level with checkpoint results, XP per day, weak words and the review forecast.
struct StatsView: View {
    @Environment(\.locale) private var locale
    @Environment(AppModel.self) private var model

    private struct ForecastDay: Identifiable {
        var id: Int { offset }
        var offset: Int
        var count: Int
    }

    private struct XPDay: Identifiable {
        var id: Int { day }
        var day: Int
        var xp: Int
    }

    var body: some View {
        let library = model.library
        let memory = model.learner.memory
        let today = model.today
        let ngsl = library.ngslWords
        let learned = ngsl.filter { memory[$0.id]?.isLearned == true }
        let inProgress = library.words.filter { memory[$0.id].map { !$0.isLearned } ?? false }.count
        let coverage =
            library.totalFrequency == 0
            ? 0 : Double(learned.reduce(0) { $0 + $1.freq }) / Double(library.totalFrequency)

        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                VStack(alignment: .leading, spacing: DS.Spacing.m) {
                    Text("stats.ngsl")
                        .font(.title2.bold())
                    HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.s) {
                        Text(verbatim: "\(learned.count)")
                            .font(.system(size: 40, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("stats.ofWords \(ngsl.count)")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    ProgressView(value: Double(learned.count), total: Double(max(ngsl.count, 1)))
                    Text("stats.learnedHint")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .card()

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: DS.Spacing.l)], spacing: DS.Spacing.l) {
                    StatTile(value: "\(inProgress)", label: "stats.inProgress")
                    StatTile(value: learnedText(.spoken), label: "stats.spokenLearned")
                    StatTile(value: learnedText(.phrase), label: "stats.phrasesLearned")
                    StatTile(value: learnedText(.contraction), label: "stats.contractionsLearned")
                    StatTile(
                        value: coverage.formatted(.percent.precision(.fractionLength(1)).locale(locale)),
                        label: "stats.coverage")
                    StatTile(
                        value: percent(model.learner.accuracy(lastDays: 7, today: today)), label: "stats.accuracy7")
                    StatTile(
                        value: percent(model.learner.accuracy(lastDays: 30, today: today)), label: "stats.accuracy30")
                    StatTile(value: "\(model.learner.currentStreak(today: today))", label: "stats.streak")
                    StatTile(value: "\(model.learner.bestStreak)", label: "stats.bestStreak")
                    StatTile(value: "\(memory.cards.values.filter(\.isWeak).count)", label: "stats.weak")
                    StatTile(value: "\(model.learner.totalReviews)", label: "stats.reviews")
                    StatTile(value: "\(model.learner.stories.count)", label: "stats.stories")
                    StatTile(value: "\(model.learner.playerLevel.level)", label: "stats.playerLevel")
                }

                LevelCard()

                VStack(alignment: .leading, spacing: DS.Spacing.m) {
                    Text("stats.xpTitle")
                        .font(.title3.bold())
                    Chart(xpDays(today: today)) { day in
                        BarMark(
                            x: .value("day", shortDate(day.day)),
                            y: .value("xp", day.xp)
                        )
                        .foregroundStyle(
                            model.learner.goalMet(on: day.day)
                                ? AnyShapeStyle(Color.accentColor.gradient)
                                : AnyShapeStyle(Color.secondary.opacity(0.5)))
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading) { _ in
                            AxisGridLine()
                            AxisValueLabel()
                        }
                    }
                    .frame(height: 160)
                    Text("stats.xpHint")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .card()

                WeakWordsCard()

                VStack(alignment: .leading, spacing: DS.Spacing.m) {
                    Text("stats.forecast")
                        .font(.title3.bold())
                    Chart(forecast(memory: memory, today: today)) { day in
                        BarMark(
                            x: .value("day", dayLabel(day.offset)),
                            y: .value("count", day.count)
                        )
                        .foregroundStyle(Color.accentColor.gradient)
                        .annotation(position: .top) {
                            Text(verbatim: "\(day.count)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .chartYAxis(.hidden)
                    .frame(height: 180)
                }
                .card()
            }
            .padding(DS.Spacing.xxl)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(DebugLaunchOptions.scrollsToBottom ? .bottom : .top)
    }

    /// "12/487": learned items of one kind.
    private func learnedText(_ kind: ItemKind) -> String {
        let items = model.library.words.filter { $0.kind == kind }
        let learned = items.filter { model.learner.memory[$0.id]?.isLearned == true }.count
        return "\(learned)/\(items.count)"
    }

    private func percent(_ value: Double?) -> String {
        value.map { $0.formatted(.percent.precision(.fractionLength(0)).locale(locale)) } ?? "—"
    }

    /// Reviews due on each of the next 7 study days (overdue ones count for today).
    private func forecast(memory: Memory, today: Int) -> [ForecastDay] {
        var counts = Array(repeating: 0, count: 7)
        let retention = model.settings.desiredRetention
        for card in memory.cards.values {
            let offset = max(card.dueDay(retention: retention, fsrs: memory.fsrs) - today, 0)
            if offset < 7 { counts[offset] += 1 }
        }
        return counts.enumerated().map { ForecastDay(offset: $0.offset, count: $0.element) }
    }

    /// XP on each of the last 14 study days, oldest first.
    private func xpDays(today: Int) -> [XPDay] {
        (today - 13...today).map { XPDay(day: $0, xp: model.learner.xp(on: $0)) }
    }

    /// A study day as "7.12" style short date, in the app language.
    private func shortDate(_ day: Int) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(day) * 86_400 + 43_200)
        var style = Date.FormatStyle().day().month(.defaultDigits)
        style.locale = model.locale
        style.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return date.formatted(style)
    }

    private func dayLabel(_ offset: Int) -> String {
        if offset == 0 { return model.text("stats.today") }
        let date = Calendar.current.date(byAdding: .day, value: offset, to: Date()) ?? Date()
        return date.formatted(.dateTime.weekday(.abbreviated).locale(model.locale))
    }
}

private struct StatTile: View {
    var value: String
    var label: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(verbatim: value)
                .font(.title.weight(.bold).monospacedDigit())
            Text(label)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// The current Path level and the result of each level checkpoint (SPEC §11).
private struct LevelCard: View {
    @Environment(\.locale) private var locale
    @Environment(AppModel.self) private var model

    var body: some View {
        let progress = model.pathProgress
        let record = model.learner.path
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("stats.levelTitle")
                    .font(.title3.bold())
                Spacer()
                if let level = progress.currentLevel {
                    Text("stats.currentLevel \(level.rawValue)")
                        .font(.headline)
                        .foregroundStyle(.tint)
                }
            }
            HStack(spacing: DS.Spacing.m) {
                ForEach(Level.allCases, id: \.self) { level in
                    VStack(spacing: DS.Spacing.xs) {
                        Text(verbatim: level.rawValue)
                            .font(.headline)
                        if let score = record.bestCheckpointScore[level] {
                            Text(verbatim: score.formatted(.percent.precision(.fractionLength(0)).locale(locale)))
                                .font(.title3.weight(.semibold).monospacedDigit())
                                .foregroundStyle(
                                    record.passedCheckpoints.contains(level) ? DS.Palette.success : DS.Palette.danger)
                            Text(
                                record.passedCheckpoints.contains(level)
                                    ? "stats.checkpointPassed" : "stats.checkpointFailed"
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        } else {
                            Text(verbatim: "—")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.tertiary)
                            Text("stats.checkpointNotTaken")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DS.Spacing.m)
                    .background(DS.Surface.cardFill, in: RoundedRectangle(cornerRadius: DS.Radius.m))
                }
            }
            Text("stats.unitsDone \(record.completedUnits.count) \(model.pathPlan.units.count)")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .card()
    }
}

/// The weakest items (most lapses), with a button to practise them (SPEC §11).
private struct WeakWordsCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let weak = model.learner.memory.cards
            .filter { $0.value.isWeak }
            .sorted { $0.value.lapses == $1.value.lapses ? $0.key < $1.key : $0.value.lapses > $1.value.lapses }
            .prefix(12)
            .compactMap { model.library.word($0.key) }
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            HStack {
                Text("stats.weakTitle")
                    .font(.title3.bold())
                Spacer()
                Button("stats.weakPractice") { model.startSession(.weakWords) }
                    .disabled(weak.isEmpty)
            }
            if weak.isEmpty {
                Text("stats.weakEmpty")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: DS.Spacing.m)], alignment: .leading) {
                    ForEach(weak) { word in
                        HStack(spacing: DS.Spacing.s) {
                            Text(verbatim: word.lemma)
                                .font(.headline)
                            Text(verbatim: word.mainMeaning?.ru ?? "")
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
            }
        }
        .card()
    }
}
