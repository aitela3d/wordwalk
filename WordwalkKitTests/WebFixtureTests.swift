import Foundation
import Testing

@testable import WordwalkKit

/// The phone version repeats the study rules in TypeScript (`web/src/core`, D-051). This test computes examples
/// with the Swift code; `web/tests/engine.test.ts` checks that TypeScript gives the same answers.
/// `scripts/make_fixtures.sh` writes the files; a normal run checks that they are current.
struct WebFixtureTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    static let folder = root.appendingPathComponent("web/tests/fixtures", isDirectory: true)
    static let writes = ProcessInfo.processInfo.environment["WORDWALK_FIXTURES"] == "1"

    @Test func fixturesForThePhoneVersionAreCurrent() throws {
        let library = try ContentLibrary.load(from: Self.root.appendingPathComponent("content"))
        let events = try History.make(library)
        try save("history", .array(events.map { .object(Self.json($0)) }))
        try save("state", try Snapshot.state(events, library))
        try save("study", Snapshot.study(events, library))
        try save("answers", Snapshot.answers(library))
        try save("sync", try Self.sync(events))
    }

    /// How the same history lies in the private repository, and the names of files (`web/src/sync/files.ts`).
    static func sync(_ events: [Event]) throws -> JSONValue {
        let ordered = events.sorted { ($0.ts, $0.uuid) < ($1.ts, $1.uuid) }
        let files = try Dictionary(grouping: ordered, by: SyncFiles.path).mapValues { events in
            try JSONValue.parse(String(decoding: SyncFiles.encode(events), as: UTF8.self))
        }
        let devices = [
            "MAC-1", "3F2504E0-4F89-41D3-9A0C-0305E82C3301", "", "мой Mac", "../up", String(repeating: "a", count: 65),
        ]
        let moments: [Int64] = [
            1, 345_600_000, 1_797_811_199_999, 1_797_811_200_000, 1_798_761_600_000, 4_102_444_800_000,
        ]
        return .object([
            "files": .object(files),
            "folders": .object(
                Dictionary(uniqueKeysWithValues: devices.map { ($0, .string(SyncFiles.folder(of: $0))) })),
            "weeks": .object(
                Dictionary(uniqueKeysWithValues: moments.map { (String($0), .string(SyncFiles.week(ts: $0))) })),
        ])
    }

    static func json(_ event: Event) -> [String: JSONValue] {
        [
            "uuid": .string(event.uuid), "ts": .int(event.ts), "tz": .int(Int64(event.tz)), "type": .string(event.type),
            "device": .string(event.device), "payload": (try? JSONValue.parse(event.payload)) ?? .null,
        ]
    }

    private func save(_ name: String, _ value: JSONValue) throws {
        let text = try value.jsonText() + "\n"
        let file = Self.folder.appendingPathComponent("\(name).json")
        if Self.writes {
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
        } else {
            let current = try String(contentsOf: file, encoding: .utf8)
            #expect(current == text, "\(name).json is out of date: run scripts/make_fixtures.sh")
        }
    }
}

/// Seven weeks of invented study on two devices, always the same.
private enum History {
    static func make(_ library: ContentLibrary) throws -> [Event] {
        var random = SeededGenerator(seed: 20_261_222)
        var events: [Event] = []
        let start: Int64 = 1_793_520_000_000  // 2026-11-01 08:00 UTC
        let day: Int64 = 86_400_000
        var time = start
        var zone = 10_800

        func add(_ type: String, _ payload: some Encodable, seconds: Int64 = 20) throws {
            time += seconds * 1000 + Int64(random.next() % 900)
            let bytes = (0..<16).map { _ in UInt8(random.next() % 256) }
            let hex = bytes.map { String(format: "%02X", $0) }.joined()
            let parts = [(0, 8), (8, 4), (12, 4), (16, 4), (20, 12)].map { hex.dropFirst($0.0).prefix($0.1) }
            events.append(
                Event(
                    uuid: parts.joined(separator: "-"), ts: time, tz: zone, type: type,
                    payload: String(decoding: try JSONCoding.encoder.encode(payload), as: UTF8.self),
                    device: random.next() % 3 == 0 ? "PHONE-1" : "MAC-1"))
        }
        func chance(_ percent: UInt64) -> Bool { random.next() % 100 < percent }

        let plan = PathPlan.make(library: library)
        try add(
            EventType.placementCompleted,
            PlacementCompleted(skipped: false, scores: ["1": 0.88, "2": 0.25], knownCount: 90))
        for word in library.words(in: .top100) where word.rank % 9 != 0 {
            try add(EventType.itemKnown, ItemKnown(item: word.id, source: .placement), seconds: 0)
        }
        try add(
            EventType.myWordAdded,
            MyWordAdded(en: "render farm", ru: "рендер-ферма", example: "The render farm is busy."))
        try add(EventType.myWordAdded, MyWordAdded(en: "Cel shading", ru: "сел-шейдинг"))
        try add(EventType.myWordAdded, MyWordAdded(en: "temp", ru: "временное"))
        try add(EventType.myWordRemoved, MyWordRemoved(id: "my.temp"))
        try add(EventType.itemQueued, ItemQueued(item: "w.garden"))
        try add(EventType.itemQueued, ItemQueued(item: "w.window"))
        try add("future.event", ["from": "a newer version"])
        try add(EventType.reviewGraded, ["item": "w.the", "grade": "nine"])

        let queue = library.words.filter { $0.level == .a1 && $0.rank > 60 }
        var next = 0
        for number in 0..<49 {
            // Sessions start at different hours, some after midnight; the time zone changes once.
            time = max(time, start + Int64(number) * day + Int64(random.next() % 17) * 3_600_000)
            if number == 30 { zone = 3600 }
            if number % 11 == 6 { continue }
            if number == 12 { try add(EventType.settingChanged, SettingChange(key: .dailyGoalXP, value: .int(30))) }
            if number == 20 { try add(EventType.settingChanged, SettingChange(key: .newItemsPerDay, value: .int(15))) }
            if number == 33 {
                try add(EventType.settingChanged, SettingChange(key: .desiredRetention, value: .double(0.93)))
            }
            var state = LearnerState(replaying: events.sorted { ($0.ts, $0.uuid) < ($1.ts, $1.uuid) })
            let today = StudyDay.number(timestampMs: time, utcOffsetSeconds: zone)
            let due = state.memory.cards.filter { $0.value.dueDay(retention: 0.9) <= today }.keys.sorted().prefix(30)
            for item in due {
                repeat {
                    let grade: Grade = chance(22) ? .again : chance(15) ? .hard : chance(10) ? .easy : .good
                    try add(
                        EventType.reviewGraded,
                        ReviewGraded(item: item, grade: grade, exercise: "typeEnglish", ms: 4200))
                    if grade != .again { break }
                } while true
            }
            for word in queue.dropFirst(next).prefix(8) {
                if chance(8) {
                    try add(EventType.itemKnown, ItemKnown(item: word.id, source: .button))
                    continue
                }
                try add(
                    EventType.reviewGraded,
                    ReviewGraded(item: word.id, grade: chance(20) ? .again : .good, exercise: "chooseMeaning"))
                try add(EventType.reviewGraded, ReviewGraded(item: word.id, grade: .good, exercise: "cloze", ms: 9000))
            }
            next += 8
            let unit = plan.units[min(number / 5, 9)]
            for exercise in 0..<4 {
                try add(
                    EventType.grammarAnswered,
                    GrammarAnswered(topic: unit.topicID, exercise: (exercise + number) % 11, correct: chance(75)))
            }
            if number % 5 == 4 {
                let perfect = chance(40)
                try add(
                    EventType.unitTested,
                    UnitTested(
                        unit: unit.id, score: perfect ? 1 : 0.75, passed: perfect || chance(50), perfect: perfect))
                if let story = library.story(forUnit: unit.id) {
                    try add(EventType.storyRead, StoryRead(story: story.id, correct: 3, total: story.questions.count))
                }
            }
            if number == 25 {
                try add(EventType.checkpointTested, CheckpointTested(level: .a1, score: 0.7, passed: false))
                try add(EventType.chestOpened, ChestOpened(chest: "chest.\(plan.units[2].id)"))
                try add(EventType.chestOpened, ChestOpened(chest: "chest.\(plan.units[2].id)"))
            }
            state = LearnerState(replaying: events.sorted { ($0.ts, $0.uuid) < ($1.ts, $1.uuid) })
            for achievement in AchievementMeter(state: state, library: library).newlyMet() {
                try add(EventType.achievementUnlocked, AchievementUnlocked(achievement: achievement.id), seconds: 0)
            }
        }
        // The order in a file or a merge is never the order of time.
        return events.shuffled(using: &random)
    }
}

private enum Snapshot {
    static let retentions = [0.85, 0.9, 0.95]
    static func ints(_ values: some Sequence<Int>) -> JSONValue { .array(values.map { .int(Int64($0)) }) }
    static func texts(_ values: some Sequence<String>) -> JSONValue { .array(values.map { .string($0) }) }
    static func number(_ value: Int) -> JSONValue { .int(Int64(value)) }

    static func state(_ events: [Event], _ library: ContentLibrary) throws -> JSONValue {
        let sorted = events.sorted { ($0.ts, $0.uuid) < ($1.ts, $1.uuid) }
        let state = LearnerState(replaying: sorted)
        let today = (sorted.last?.studyDay ?? 0) + 1
        var cards: [String: JSONValue] = [:]
        for (id, card) in state.memory.cards {
            cards[id] = .array([
                .double(card.stability), .double(card.difficulty), number(card.lastDay),
                card.firstReviewDay.map(number) ?? .null,
                number(card.reps), number(card.lapses), number(card.lastGrade.rawValue), .double(card.fuzz),
                .bool(card.markedKnown),
                .bool(card.isLearned), .bool(card.isWeak), ints(retentions.map { card.dueDay(retention: $0) }),
            ])
        }
        var days: [String: JSONValue] = [:]
        for (day, stats) in state.days {
            days[String(day)] = ints([stats.xp, stats.correct, stats.answers, stats.goal])
        }
        var grammar: [String: JSONValue] = [:]
        for (topic, progress) in state.grammar {
            grammar[topic] = .array([ints(progress.correct.sorted()), number(progress.answers)])
        }
        var stories: [String: JSONValue] = [:]
        for (id, story) in state.stories {
            stories[id] = ints([story.reads, story.bestCorrect, story.total, story.firstDay ?? 0])
        }
        let meter = AchievementMeter(state: state, library: library)
        let settings = AppSettings.replay(sorted)
        return .object([
            "today": number(today), "cards": .object(cards), "days": .object(days), "grammar": .object(grammar),
            "stories": .object(stories),
            "completedUnits": texts(state.path.completedUnits.sorted()),
            "perfectUnits": texts(state.path.perfectUnits.sorted()),
            "bestUnitScore": .object(state.path.bestUnitScore.mapValues { .double($0) }),
            "openedChests": texts(state.path.openedChests),
            "bestA1": .double(state.path.bestCheckpointScore[.a1] ?? 0), "totalReviews": number(state.totalReviews),
            "totalXP": number(state.totalXP),
            "level": ints([state.playerLevel.level, state.playerLevel.xpIntoLevel, state.playerLevel.xpForLevel]),
            "streak": number(state.currentStreak(today: today - 1)), "bestStreak": number(state.bestStreak),
            "lost": .array((0..<9).map { .bool(state.streakWasLost(today: today - $0)) }),
            "accuracy7": .double(state.accuracy(lastDays: 7, today: today) ?? -1),
            "myWords": texts(state.myWords.map { "\($0.id)|\($0.en)|\($0.ru)|\($0.example ?? "")" }),
            "queued": texts(state.queued), "achievements": .object(state.achievements.mapValues(number)),
            "meter": .object(
                Dictionary(
                    uniqueKeysWithValues: Achievement.all.map {
                        ($0.id, ints([meter.progress($0).current, meter.progress($0).target]))
                    })),
            "settings": .array([
                number(settings.newItemsPerDay), number(settings.dailyGoalXP), .double(settings.desiredRetention),
            ]),
        ])
    }

    static func study(_ events: [Event], _ bundled: ContentLibrary) -> JSONValue {
        let sorted = events.sorted { ($0.ts, $0.uuid) < ($1.ts, $1.uuid) }
        let plan = PathPlan.make(library: bundled)
        var moments: [JSONValue] = []
        // The learner after a part of the history: lists, exercises and the place on the Path.
        for count in [0, 100, 700, sorted.count / 2, sorted.count] {
            let part = Array(sorted.prefix(count))
            let state = LearnerState(replaying: part)
            let library = bundled.adding(state.myWords)
            let settings = AppSettings.replay(part)
            let today = part.last?.studyDay ?? 20_000
            let modes: [(String, SessionMode)] = [
                ("walk", .walk), ("reviews", .reviewsOnly), ("weak", .weakWords), ("learn", .learnNew(nil)),
                ("band3", .learnNew(.band(.to500))), ("idioms", .learnNew(.category(.idiom))),
                ("mine", .learnNew(.mine)),
                ("unit", .learnNew(.items(Set(plan.units[4].itemIDs)))),
            ]
            var plans: [String: JSONValue] = [:]
            for offset in [0, 1, 5] {
                for (name, mode) in modes {
                    let items = SessionPlanner.plan(
                        mode: mode, library: library, state: state, today: today + offset, settings: settings)
                    plans["\(name)+\(offset)"] = texts(items.map(describe))
                }
            }
            let walk = SessionPlanner.plan(
                mode: .walk, library: library, state: state, today: today + 1, settings: settings)
            let progress = PathProgress(plan: plan, library: library, state: state)
            moments.append(
                .object([
                    "events": number(count), "today": number(today), "plans": .object(plans),
                    "run": texts(run(walk, library, state)),
                    "current": number(progress.currentIndex ?? -1), "next": .string(describe(progress.nextStep)),
                    "ready": texts(progress.readyChests),
                    "units": .array(
                        plan.units.map { unit in
                            let state = progress.progress(unit)
                            let status =
                                state.status == .locked ? "locked" : state.status == .available ? "open" : "done"
                            return .array([
                                .string(status), number(state.introduced), .double(state.fraction),
                                .bool(state.grammarDone), .bool(state.canTakeReview),
                            ])
                        }),
                ]))
        }
        return .object([
            "moments": .array(moments),
            "units": .array(
                plan.units.map {
                    texts([
                        $0.id, $0.level.rawValue, String($0.itemIDs.count), $0.itemIDs.first ?? "",
                        $0.itemIDs.last ?? "", plan.chest(after: $0) ?? "",
                    ])
                }),
            "placement": .array((0..<12).map { placement(bundled, seed: 1 + $0 * 7_919, skill: $0) }),
        ])
    }

    private static func describe(_ item: PlannedItem) -> String {
        switch item.stage {
        case .review: "\(item.wordID) review"
        case .fresh: "\(item.wordID) fresh"
        case .continuing(let correct, let last): "\(item.wordID) continuing \(correct) \(last)"
        }
    }

    private static func describe(_ step: PathStep?) -> String {
        switch step {
        case .learnWords(let unit): "words \(unit.id)"
        case .practiceGrammar(let unit): "grammar \(unit.id)"
        case .readStory(let unit): "story \(unit.id)"
        case .review(let unit): "review \(unit.id)"
        case .checkpoint(let level): "checkpoint \(level.rawValue)"
        case nil: "none"
        }
    }

    /// Every exercise of a session, answered by a fixed rule.
    private static func run(_ items: [PlannedItem], _ library: ContentLibrary, _ state: LearnerState) -> [String] {
        var engine = SessionEngine(items: items, library: library, memory: state.memory)
        var log: [String] = []
        var count = 0
        while let exercise = engine.current, count < 2000 {
            count += 1
            log.append("\(exercise.wordID) \(exercise.kind.rawValue)")
            if exercise.kind == .intro {
                if count % 10 == 9 { engine.markKnown() } else { engine.introSeen() }
            } else {
                engine.answer(correct: count % 4 != 1)
            }
        }
        log.append("\(engine.doneCount) \(engine.answerCount) \(engine.correctCount) \(engine.newLearned.count)")
        return log
    }

    private static func placement(_ library: ContentLibrary, seed: Int, skill: Int) -> JSONValue {
        var test = PlacementTest(library: library, seed: seed)
        var asked: [String] = []
        while test.step != .finished, asked.count < 500 {
            switch test.step {
            case .ask(let question):
                asked.append(question.wordID)
                let rank = library.word(question.wordID)?.rank ?? 0
                test.answer(know: rank < 60 + skill * 260 && (rank + skill) % 7 != 0)
            case .verify(let question):
                asked.append("?\(question.wordID)")
                test.verification(correct: (library.word(question.wordID)?.rank ?? 0) % 5 != 0)
            case .finished: break
            }
        }
        return .object([
            "seed": number(seed), "skill": number(skill), "asked": texts(asked), "known": texts(test.knownWordIDs),
            "scores": .object(test.summary.scores.mapValues { .double($0) }), "count": number(test.summary.knownCount),
        ])
    }

    // MARK: Answers

    static func answers(_ library: ContentLibrary) -> JSONValue {
        let checker = AnswerChecker(contractions: library.contractions)
        let strict = AnswerChecker()
        var checks: [JSONValue] = []
        func check(_ typed: String, _ accepted: [String], _ synonyms: [String] = [], strict isStrict: Bool = false) {
            let verdict = (isStrict ? strict : checker).check(typed, accepted: accepted, synonyms: synonyms)
            checks.append(
                .array([.string(typed), texts(accepted), texts(synonyms), .bool(isStrict), .string(describe(verdict))]))
        }
        for (index, word) in library.words.enumerated() where index % 11 == 0 || word.kind == .contraction {
            let answers = word.typedAnswers
            let lemma = word.lemma
            check("  \(lemma.uppercased())! ", answers)
            check(String(lemma.dropLast()) + "q", answers)
            check(String(lemma.dropFirst()), answers)
            if let synonym = library.acceptableSynonyms(for: word).first {
                check(synonym, answers, library.acceptableSynonyms(for: word))
            }
            for full in word.full ?? [] {
                check(full, [lemma])
                check(full, [lemma], strict: true)
                check(lemma, [full])
            }
        }
        for topic in library.grammar {
            for case .fix(let fix) in topic.exercises {
                check(fix.wrong, fix.accepted)
                check(
                    fix.accepted[fix.accepted.count - 1].replacingOccurrences(of: "'", with: "\u{2019}"), fix.accepted)
            }
        }
        check("щку", ["ore"])
        check("", ["a"])
        check("I dunno what he’s gonna do", ["I do not know what he is going to do."])

        var clozes: [String: JSONValue] = [:]
        var choices: [String: JSONValue] = [:]
        for (index, word) in library.words.enumerated() {
            clozes[word.id] = Cloze.make(for: word).map { texts([$0.sentence, $0.answer]) } ?? .null
            if index % 13 == 0 || word.kind == .contraction {
                let seed = word.rank &* 31 &+ index
                let choice = Choices.meanings(for: word, in: library, seed: seed)
                choices[word.id] = .array([number(seed), texts(choice.options), number(choice.correct)])
            }
        }
        var tiles: [JSONValue] = []
        for (index, word) in library.words.enumerated() where index % 17 == 0 {
            guard let example = word.examples.first else { continue }
            let made = Tiles.make(
                wordID: word.id, example: example, distractors: ["garden", "the", "window"], seed: word.rank)
            tiles.append(.array([.string(word.id), made.map { texts($0.tiles) } ?? .null]))
        }
        var parts: [String: JSONValue] = [:]
        for story in library.stories where story.order % 4 == 1 {
            let segments = story.sentences.map { TextSegment.split($0.en) }
            parts[story.id] = .array([
                texts(
                    segments.map {
                        $0.map { "\($0.text)\($0.isWord ? "+" : "-")\($0.range.lowerBound)" }.joined(separator: "|")
                    }),
                texts(
                    segments.joined().filter(\.isWord).map {
                        "\($0.text)=\(library.itemID(forToken: $0.text) ?? "")\(story.isName($0.text) ? "!" : "")\(story.gloss(for: $0.text) ?? "")"
                    }),
            ])
        }
        let shuffles: [JSONValue] = [0, 1, -5, 7_919, 123_456_789].map { seed in
            ints(Choices.shuffled(Array(0..<20), seed: seed))
        }
        return .object([
            "checks": .array(checks), "clozes": .object(clozes), "choices": .object(choices), "tiles": .array(tiles),
            "texts": .object(parts),
            "shuffles": .array(shuffles), "homophones": .array(Homophones.groups.map { texts($0) }),
        ])
    }

    private static func describe(_ verdict: AnswerChecker.Verdict) -> String {
        switch verdict {
        case .correct: return "correct"
        case .correctInformal(let written): return "informal|\(written)"
        case .synonym(let target): return "synonym|\(target)"
        case .wrongLayout: return "layout"
        case .wrong(let expected, let diff):
            let marks = diff.map { segment in
                switch segment {
                case .same(let text): "=\(text)"
                case .extra(let text): "+\(text)"
                case .missing(let text): "-\(text)"
                }
            }
            return "wrong|\(expected)|\(marks.joined(separator: "~"))"
        }
    }
}
