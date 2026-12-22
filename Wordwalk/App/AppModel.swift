import AppKit
import Observation
import SwiftUI
import UniformTypeIdentifiers
import WordwalkKit
import os

/// App-wide state. Lives on the main actor; every database and file operation runs off it.
@Observable
final class AppModel {
    enum LoadState: Equatable {
        case loading
        case ready
        case failed(String)
    }

    var loadState: LoadState = .loading
    var selection: SidebarItem? = .today
    private(set) var settings = AppSettings()
    private(set) var backups: [BackupInfo] = []
    private(set) var secondaryBackupFolder: URL?
    private(set) var isBusy = false
    var notice: Notice?
    var showsShortcuts = false
    /// Bundled learning content; empty until loaded (off the main actor).
    private(set) var library: ContentLibrary = .empty
    /// The bundled content without My words.
    @ObservationIgnored private var bundledLibrary: ContentLibrary = .empty
    @ObservationIgnored private var libraryGeneration = 0
    /// Learning state derived from the event log.
    private(set) var learner = LearnerState()
    private(set) var today = StudyDay.number(for: Date())
    /// The running study session, shown over the whole window.
    var activeSession: SessionController?
    /// The placement test, shown over the whole window.
    var placement: PlacementController?
    /// A grammar practice, shown over the whole window.
    var grammarPractice: GrammarPracticeController?
    /// A unit review or a level checkpoint, shown over the whole window.
    var quiz: QuizController?
    /// Shadowing (repeat aloud), shown over the whole window.
    var shadowing: ShadowingController?
    /// The Path, built from the content.
    private(set) var pathPlan = PathPlan.empty
    /// The topic the Grammar section shows next (set by "Open reference" on the Path).
    var grammarTopicToShow: String?
    /// The story the Reading section shows next (set by the Path's story step).
    var storyToShow: String?
    /// The latest celebration (unit, chest, achievement…), shown by Biscuit on Today and Profile.
    private(set) var celebration: MascotCelebration?

    /// True while a session, the placement test, a practice or a test covers the window.
    var overlayShown: Bool {
        activeSession != nil || placement != nil || grammarPractice != nil || quiz != nil || shadowing != nil
    }

    /// Where the learner is on the Path (derived from the learner state).
    var pathProgress: PathProgress { PathProgress(plan: pathPlan, library: library, state: learner) }

    /// Sync with the phone (D-051); off until the owner pastes a key.
    let phone = PhoneSync()

    @ObservationIgnored let speaker = Speaker()
    @ObservationIgnored private let sounds = SoundPlayer()
    @ObservationIgnored private var celebrationCount = 0
    @ObservationIgnored private var database: AppDatabase?
    @ObservationIgnored private var backupService: BackupService?
    @ObservationIgnored private var eventFactory: EventFactory?
    @ObservationIgnored private var dataDirectory: URL?
    @ObservationIgnored private var hasStarted = false
    @ObservationIgnored private var lastWrite: Task<Void, Never>?
    /// Grows with every recorded event, so a slow replay can tell that it missed one.
    @ObservationIgnored private var recordedCount = 0
    @ObservationIgnored private let logger = Logger(subsystem: "app.wordwalk", category: "model")

    private static let secondaryFolderDefaultsKey = "secondaryBackupFolderPath"

    init() {
        if let path = UserDefaults.standard.string(forKey: Self.secondaryFolderDefaultsKey) {
            secondaryBackupFolder = URL(fileURLWithPath: path, isDirectory: true)
        }
    }

    var isReady: Bool { loadState == .ready }
    var locale: Locale { Locale(identifier: settings.language.rawValue) }
    var accentColor: Color { DS.accent(settings.accent) }

    /// The color scheme for the window; nil follows the system.
    var colorScheme: ColorScheme? {
        switch settings.appearance {
        case .dark: .dark
        case .light: .light
        case .system: nil
        }
    }

    /// Keeps AppKit parts (menus, panels, alerts) in step with the theme.
    func applyAppearance() {
        switch settings.appearance {
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .system: NSApp.appearance = nil
        }
    }

    /// A localized string for places that need `String` (menus, panels).
    func text(_ key: String) -> String { Loc.string(key, language: settings.language) }

    // MARK: - Startup

    func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        await openDatabase()
    }

    private func openDatabase() async {
        loadState = .loading
        do {
            let directory = try DataLocation.directory()
            dataDirectory = directory
            let databaseURL = DataLocation.databaseURL(in: directory)
            let opened = try await Task.detached(priority: .userInitiated) {
                try AppDatabase.open(at: databaseURL)
            }.value
            let device = try await opened.deviceID()
            settings = try await opened.loadSettings()
            database = opened
            eventFactory = EventFactory(device: device)
            let backups = BackupService(database: opened, directory: DataLocation.backupsDirectory(in: directory))
            backupService = backups
            await loadContent()
            try await replayLearner()
            applyDebugLaunchOptions()
            loadState = .ready
            unlockAchievements()
            offerPlacementIfNeeded()
            await runDailyBackup()
            // Last, so the daily backup is made before anything arrives from the phone.
            await phone.start(
                database: opened, backups: backups, folder: DataLocation.syncDirectory(in: directory),
                beforeSync: { [weak self] in await self?.waitForPendingWrites() },
                onNewEvents: { [weak self] in await self?.takeInNewEvents() })
        } catch {
            logger.error("Opening the database failed: \(String(describing: error), privacy: .public)")
            loadState = .failed(String(describing: error))
        }
    }

    /// Debug builds only: open a given screen at launch, for screenshots. Nothing is recorded.
    private func applyDebugLaunchOptions() {
        if let section = DebugLaunchOptions.section { selection = section }
        if let language = DebugLaunchOptions.language { settings.language = language }
        if let appearance = DebugLaunchOptions.appearance { settings.appearance = appearance }
        if DebugLaunchOptions.showsShortcuts { showsShortcuts = true }
        if DebugLaunchOptions.startsWalk { startSession(.walk) }
        if let storyID = DebugLaunchOptions.shadowStory, let story = library.story(storyID) {
            startShadowing(
                story.sentences.enumerated().map { ShadowLine(id: $0.offset, en: $0.element.en, ru: $0.element.ru) })
        }
        if let quiz = DebugLaunchOptions.quiz {
            if let unit = pathPlan.unit(quiz) {
                startUnitReview(unit)
            } else if let level = Level(rawValue: quiz) {
                startCheckpoint(level)
            }
        }
    }

    func applicationDidBecomeActive() {
        guard isReady else { return }
        today = StudyDay.number(for: Date())
        Task { await runDailyBackup() }
        phone.becameActive()
    }

    // MARK: - Learning

    /// Loads the bundled content folder off the main actor. Missing content is shown, never fatal.
    private func loadContent() async {
        guard let url = Bundle.main.url(forResource: "content", withExtension: nil) else {
            logger.error("The content folder is missing from the app bundle")
            return
        }
        do {
            let (loaded, plan) = try await Task.detached(priority: .userInitiated) {
                let library = try ContentLibrary.load(from: url)
                return (library, PathPlan.make(library: library))
            }.value
            library = loaded
            bundledLibrary = loaded
            pathPlan = plan
        } catch {
            logger.error("Loading content failed: \(String(describing: error), privacy: .public)")
            notice = Notice(style: .error, text: "error.content", detail: String(describing: error))
        }
    }

    /// Rebuilds the learning state from every event (off the main actor).
    private func replayLearner() async throws {
        guard let database else { return }
        let events = try await database.allEvents()
        learner = await Task.detached(priority: .userInitiated) { LearnerState(replaying: events) }.value
        today = StudyDay.number(for: Date())
        await refreshLibrary()
    }

    /// SPEC §7.2: the placement test runs on first launch (it can be skipped or retaken).
    private func offerPlacementIfNeeded() {
        guard !DebugLaunchOptions.skipsPlacement, learner.placement == nil, learner.memory.cards.isEmpty,
            !library.words.isEmpty
        else { return }
        startPlacement()
    }

    func plan(_ mode: SessionMode) -> [PlannedItem] {
        SessionPlanner.plan(mode: mode, library: library, state: learner, today: today, settings: settings)
    }

    func startSession(_ mode: SessionMode) {
        today = StudyDay.number(for: Date())
        let items = plan(mode)
        guard !items.isEmpty else {
            notice = Notice(style: .success, text: "notice.nothingToStudy", detail: nil)
            return
        }
        activeSession = SessionController(mode: mode, items: items, model: self)
    }

    func startGrammarPractice(_ topic: GrammarTopic) {
        guard !topic.exercises.isEmpty else { return }
        today = StudyDay.number(for: Date())
        grammarPractice = GrammarPracticeController(topic: topic, model: self)
    }

    // MARK: - Path

    /// "Continue path" (SPEC §5): the next step of the current unit.
    func continuePath() {
        guard let step = pathProgress.nextStep else {
            notice = Notice(style: .success, text: "notice.pathDone", detail: nil)
            return
        }
        start(step)
    }

    func start(_ step: PathStep) {
        switch step {
        case .learnWords(let unit):
            startSession(.learnNew(.items(Set(unit.itemIDs))))
        case .practiceGrammar(let unit):
            if let topic = library.grammarTopic(unit.topicID) { startGrammarPractice(topic) }
        case .readStory(let unit):
            if let story = library.story(forUnit: unit.id) { showStory(story.id) }
        case .review(let unit):
            startUnitReview(unit)
        case .checkpoint(let level):
            startCheckpoint(level)
        }
    }

    func startUnitReview(_ unit: PathUnit) {
        let questions = QuizBuilder.unitReview(unit, library: library, seed: UInt64.random(in: 0...UInt64.max))
        guard questions.contains(where: \.isScored) else { return }
        quiz = QuizController(kind: .unit(unit), questions: questions, model: self)
    }

    func startCheckpoint(_ level: Level) {
        let questions = QuizBuilder.checkpoint(
            level, plan: pathPlan, library: library, seed: UInt64.random(in: 0...UInt64.max))
        guard !questions.isEmpty else { return }
        quiz = QuizController(kind: .checkpoint(level), questions: questions, model: self)
    }

    func recordUnitTest(_ result: UnitTested) {
        record(type: EventType.unitTested, payload: result)
        if result.passed {
            play(.unit)
            celebrate(.unitDone)
        }
    }

    func recordCheckpoint(_ result: CheckpointTested) {
        record(type: EventType.checkpointTested, payload: result)
        if result.passed {
            play(.unit)
            celebrate(.checkpointDone)
        }
    }

    /// Opens a ready chest: bonus XP and, for the first five, a new accent color (SPEC §12).
    func openChest(_ chest: String) {
        guard pathProgress.chestState(chest) == .ready else { return }
        let before = learner.path.unlockedAccents
        record(type: EventType.chestOpened, payload: ChestOpened(chest: chest))
        play(.chest)
        celebrate(.chest)
        let unlocked = learner.path.unlockedAccents.filter { !before.contains($0) }
        if let color = unlocked.first {
            notice = Notice(
                style: .success, text: "notice.chestColor \(PathRecord.xpChest) \(text(color.titleKey))", detail: nil)
        } else {
            notice = Notice(style: .success, text: "notice.chest \(PathRecord.xpChest)", detail: nil)
        }
    }

    // MARK: - Reading

    /// Shows a story in the Reading section.
    func showStory(_ storyID: String) {
        storyToShow = storyID
        selection = .reading
    }

    /// Records a finished story (its questions answered). The first read gives XP (SPEC §12).
    func recordStoryRead(_ story: Story, correct: Int) {
        let first = learner.stories[story.id] == nil
        record(
            type: EventType.storyRead,
            payload: StoryRead(story: story.id, correct: correct, total: story.questions.count))
        if first {
            notice = Notice(style: .success, text: "notice.storyRead \(LearnerState.xpPerStoryRead)", detail: nil)
        }
    }

    /// "Add to reviews" from a text: the item is introduced in the next session, before the queue order.
    func queueForReview(_ itemID: String) {
        guard learner.memory[itemID] == nil, !learner.queued.contains(itemID) else { return }
        record(type: EventType.itemQueued, payload: ItemQueued(item: itemID))
    }

    /// Opens shadowing (repeat aloud) for these sentences.
    func startShadowing(_ lines: [ShadowLine]) {
        guard !lines.isEmpty else { return }
        shadowing = ShadowingController(lines: lines, model: self)
    }

    // MARK: - My words

    /// Adds a word to My words (or updates it). Returns false when the English or Russian is missing.
    @discardableResult
    func addMyWord(en: String, ru: String, example: String?) -> Bool {
        guard MyWords.isValid(en: en, ru: ru) else { return false }
        record(type: EventType.myWordAdded, payload: MyWordAdded(en: en, ru: ru, example: example))
        Task { await refreshLibrary() }
        return true
    }

    func removeMyWord(_ id: String) {
        guard learner.myWords.contains(where: { $0.id == id }) else { return }
        record(type: EventType.myWordRemoved, payload: MyWordRemoved(id: id))
        Task { await refreshLibrary() }
    }

    /// Imports My words from a CSV file with the columns `en,ru,example?` (SPEC §6.2).
    func importMyWords() async {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText, .tabSeparatedText, .plainText]
        panel.allowsMultipleSelection = false
        panel.message = text("panel.myWords.message")
        guard let url = await Self.chooseFile(with: panel) else { return }
        do {
            let parsed = try await Task.detached(priority: .userInitiated) {
                let data = try Data(contentsOf: url)
                let text = String(decoding: data, as: UTF8.self)
                return MyWords.parseCSV(text)
            }.value
            recordAll(type: EventType.myWordAdded, payloads: parsed.words)
            await refreshLibrary()
            notice = Notice(
                style: parsed.words.isEmpty ? .error : .success,
                text: "notice.myWordsImported \(parsed.words.count) \(parsed.skippedLines.count)",
                detail: parsed.skippedLines.isEmpty
                    ? nil : parsed.skippedLines.prefix(20).map(String.init).joined(separator: ", "))
        } catch {
            show(error: error)
        }
    }

    /// Rebuilds the library with My words, off the main actor. The newest rebuild wins.
    private func refreshLibrary() async {
        libraryGeneration += 1
        let generation = libraryGeneration
        let bundled = bundledLibrary
        let mine = learner.myWords
        if mine.isEmpty {
            library = bundled
            return
        }
        let rebuilt = await Task.detached(priority: .userInitiated) { bundled.adding(mine) }.value
        guard generation == libraryGeneration else { return }
        library = rebuilt
    }

    /// Shows a grammar topic in the Grammar section.
    func showGrammarTopic(_ topicID: String) {
        grammarTopicToShow = topicID
        selection = .grammar
    }

    func startPlacement() {
        guard !library.words.isEmpty else { return }
        placement = PlacementController(model: self)
    }

    /// Records the placement result: known words become `item.known` events (one transaction).
    func finishPlacement(knownWordIDs: [String], summary: PlacementCompleted) {
        let known = knownWordIDs.map { ItemKnown(item: $0, source: .placement) }
        recordAll(type: EventType.itemKnown, payloads: known)
        record(type: EventType.placementCompleted, payload: summary)
        placement = nil
    }

    func skipPlacement() {
        record(
            type: EventType.placementCompleted,
            payload: PlacementCompleted(skipped: true, scores: [:], knownCount: 0))
        placement = nil
    }

    func recordReview(_ review: ReviewGraded) {
        record(type: EventType.reviewGraded, payload: review)
    }

    func recordGrammar(_ answer: GrammarAnswered) {
        record(type: EventType.grammarAnswered, payload: answer)
    }

    func recordKnown(_ wordID: String) {
        record(type: EventType.itemKnown, payload: ItemKnown(item: wordID, source: .button))
    }

    /// A UI sound (SPEC §14), when sounds are on.
    func play(_ sound: UISound) {
        guard settings.soundsEnabled, !DebugLaunchOptions.isMuted else { return }
        sounds.play(sound, volume: settings.soundVolume)
    }

    /// Biscuit reacts on Today and Profile for a while (SPEC §13).
    func celebrate(_ moment: MascotMoment) {
        celebrationCount += 1
        celebration = MascotCelebration(moment: moment, date: Date(), seed: celebrationCount)
    }

    // MARK: - Achievements

    /// Records achievements whose goal is now met (SPEC §12). They stay unlocked from then on.
    private func unlockAchievements() {
        guard isReady, !library.words.isEmpty else { return }
        let met = AchievementMeter(state: learner, library: library).newlyMet()
        guard let first = met.first else { return }
        recordAll(
            type: EventType.achievementUnlocked, payloads: met.map { AchievementUnlocked(achievement: $0.id) })
        if met.count == 1 {
            notice = Notice(
                style: .success, text: "notice.achievement \(text(first.titleKey))", symbol: "trophy.fill")
        } else {
            notice = Notice(style: .success, text: "notice.achievements \(met.count)", symbol: "trophy.fill")
        }
        celebrate(.achievement)
    }

    func speak(_ text: String) {
        guard !DebugLaunchOptions.isMuted else { return }
        speaker.speak(text, voiceID: settings.voiceIdentifier, rate: settings.speechRate)
    }

    // MARK: - Settings

    func update(_ key: AppSettings.Key, to value: JSONValue) {
        var next = settings
        guard next.apply(key: key.rawValue, value: value) else { return }
        settings = next
        record(type: EventType.settingChanged, payload: SettingChange(key: key, value: value))
    }

    // MARK: - Event log

    private func record(type: String, payload: some Encodable) {
        recordAll(type: type, payloads: [payload])
    }

    /// Makes events, applies them to the derived state at once, and appends them in one transaction.
    /// Writes are chained, so they reach the disk in the order they were made.
    private func recordAll<Payload: Encodable>(type: String, payloads: [Payload]) {
        guard let database, var factory = eventFactory, !payloads.isEmpty else { return }
        do {
            let events = try payloads.map { try factory.make(type: type, payload: $0) }
            eventFactory = factory
            recordedCount += events.count
            for event in events {
                learner.apply(event)
            }
            if type != EventType.achievementUnlocked {
                unlockAchievements()
            }
            let previous = lastWrite
            lastWrite = Task {
                await previous?.value
                do {
                    try await database.append(events)
                    self.phone.noteLocalChange()
                } catch {
                    self.logger.error("Saving events failed: \(String(describing: error), privacy: .public)")
                    self.show(error: error)
                }
            }
        } catch {
            show(error: error)
        }
    }

    /// Waits until every recorded event is on disk. Called before the app quits.
    func waitForPendingWrites() async {
        await lastWrite?.value
    }

    // MARK: - Backups

    func runDailyBackup() async {
        guard let backupService else { return }
        let secondary = secondaryBackupFolder
        do {
            let result = try await Task.detached(priority: .utility) {
                try backupService.dailyBackupIfNeeded(secondaryFolder: secondary)
            }.value
            if let problem = result?.secondaryFolderError {
                notice = Notice(style: .error, text: "notice.secondaryFolderFailed", detail: problem)
            }
        } catch {
            logger.error("Daily backup failed: \(String(describing: error), privacy: .public)")
            notice = Notice(style: .error, text: "notice.dailyBackupFailed", detail: String(describing: error))
        }
        await refreshBackups()
    }

    func refreshBackups() async {
        guard let backupService else { return }
        backups = (try? await Task.detached(priority: .utility) { try backupService.list() }.value) ?? []
    }

    func backUpNow() async {
        guard let backupService, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        await waitForPendingWrites()
        let secondary = secondaryBackupFolder
        do {
            let result = try await Task.detached(priority: .userInitiated) {
                try backupService.makeBackup(kind: .manual, secondaryFolder: secondary)
            }.value
            if let problem = result.secondaryFolderError {
                notice = Notice(style: .error, text: "notice.secondaryFolderFailed", detail: problem)
            } else {
                notice = Notice(style: .success, text: "notice.backupDone")
            }
        } catch {
            show(error: error)
        }
        await refreshBackups()
    }

    func restore(from url: URL) async {
        guard let backupService, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        await waitForPendingWrites()
        await phone.prepareForRestore()
        do {
            _ = try await Task.detached(priority: .userInitiated) {
                try backupService.restore(from: url)
            }.value
            try await reloadDerivedState()
            notice = Notice(style: .success, text: "notice.restoreDone")
        } catch {
            show(error: error)
        }
        await phone.dataWasReplaced()
        await refreshBackups()
    }

    func chooseFileAndRestore() async -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "sqlite") ?? .data]
        panel.allowsMultipleSelection = false
        panel.directoryURL = backupService?.directory
        panel.message = text("panel.restore.message")
        guard await panel.begin() == .OK else { return nil }
        return panel.url
    }

    func chooseSecondaryFolder() async {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = text("panel.choose")
        panel.message = text("panel.secondaryFolder.message")
        guard await panel.begin() == .OK, let url = panel.url else { return }
        setSecondaryBackupFolder(url)
        await backUpNow()
    }

    func setSecondaryBackupFolder(_ url: URL?) {
        secondaryBackupFolder = url
        if let url {
            UserDefaults.standard.set(url.path, forKey: Self.secondaryFolderDefaultsKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.secondaryFolderDefaultsKey)
        }
    }

    func revealBackupsInFinder() {
        guard let directory = backupService?.directory else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        NSWorkspace.shared.activateFileViewerSelecting([directory])
    }

    func revealDataFolderInFinder() {
        guard let directory = dataDirectory ?? (try? DataLocation.directory()) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        NSWorkspace.shared.activateFileViewerSelecting([directory])
    }

    // MARK: - Export and import

    func exportData() async {
        guard let database, !isBusy else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "Wordwalk-\(StudyDay.isoDate(dayNumber: StudyDay.number(for: Date()))).json"
        panel.message = text("panel.export.message")
        guard let url = await Self.chooseFile(with: panel) else { return }
        isBusy = true
        defer { isBusy = false }
        await waitForPendingWrites()
        let version = Self.appVersion
        do {
            try await Task.detached(priority: .userInitiated) {
                let data = try await database.exportData(appVersion: version)
                try data.write(to: url, options: .atomic)
            }.value
            notice = Notice(style: .success, text: "notice.exportDone")
        } catch {
            show(error: error)
        }
    }

    func importData() async {
        guard let database, let backupService, !isBusy else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.message = text("panel.import.message")
        guard let url = await Self.chooseFile(with: panel) else { return }
        isBusy = true
        defer { isBusy = false }
        await waitForPendingWrites()
        do {
            let result = try await Task.detached(priority: .userInitiated) {
                let data = try Data(contentsOf: url)
                // Safety copy first, so an import can always be undone by a restore.
                _ = try backupService.makeBackup(kind: .beforeImport)
                return try await database.importData(data)
            }.value
            try await reloadDerivedState()
            phone.noteLocalChange()
            notice = Notice(
                style: .success,
                text: "notice.importDone \(result.added) \(result.alreadyPresent)")
        } catch {
            show(error: error)
        }
        await refreshBackups()
    }

    /// Shows a file panel; UI tests in Debug builds pass a fixed file instead.
    private static func chooseFile(with panel: NSSavePanel) async -> URL? {
        if let file = DebugLaunchOptions.panelFile { return file }
        guard await panel.begin() == .OK else { return nil }
        return panel.url
    }

    /// Rebuilds everything derived from the event log after a restore or an import.
    private func reloadDerivedState() async throws {
        guard let database else { return }
        settings = try await database.loadSettings()
        try await replayLearner()
        unlockAchievements()
    }

    /// Answers given on the phone arrived: everything derived is computed again from the log. An answer given here
    /// in the meantime is not lost: the replay is repeated with it.
    private func takeInNewEvents() async {
        guard let database else { return }
        while true {
            let before = recordedCount
            await waitForPendingWrites()
            guard let events = try? await database.allEvents() else { return }
            let (state, newSettings) = await Task.detached(priority: .userInitiated) {
                (LearnerState(replaying: events), AppSettings.replay(events))
            }.value
            guard before == recordedCount else { continue }
            learner = state
            settings = newSettings
            break
        }
        today = StudyDay.number(for: Date())
        await refreshLibrary()
        unlockAchievements()
    }

    // MARK: - Recovery when the database cannot be opened

    func recoverFromBackup() async {
        guard case .failed = loadState, let directory = dataDirectory ?? (try? DataLocation.directory()) else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "sqlite") ?? .data]
        panel.allowsMultipleSelection = false
        panel.directoryURL = DataLocation.backupsDirectory(in: directory)
        panel.message = text("panel.restore.message")
        guard await panel.begin() == .OK, let source = panel.url else { return }
        let databaseURL = DataLocation.databaseURL(in: directory)
        do {
            _ = try await Task.detached(priority: .userInitiated) {
                try BackupService.replaceBrokenDatabase(at: databaseURL, with: source)
            }.value
            await openDatabase()
        } catch {
            show(error: error)
        }
    }

    func retryOpening() async {
        await openDatabase()
    }

    // MARK: - Notices

    func show(error: Error) {
        notice = Notice(style: .error, text: Self.messageKey(for: error), detail: String(describing: error))
    }

    static func messageKey(for error: Error) -> LocalizedStringKey {
        switch error {
        case BackupError.notAWordwalkDatabase: "error.notABackup"
        case BackupError.madeByNewerVersion: "error.backupFromNewerVersion"
        case BackupError.damaged: "error.backupDamaged"
        case ImportError.notAnExportFile: "error.notAnExport"
        case ImportError.madeByNewerVersion: "error.exportFromNewerVersion"
        case ImportError.invalidEvent: "error.exportBroken"
        default: "error.generic"
        }
    }

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }
}

struct Notice: Identifiable, Equatable {
    enum Style {
        case success
        case error
    }

    let id = UUID()
    var style: Style
    var text: LocalizedStringKey
    var detail: String?
    /// A symbol instead of the usual check mark (achievements).
    var symbol: String?

    init(style: Style, text: LocalizedStringKey, detail: String? = nil, symbol: String? = nil) {
        self.style = style
        self.text = text
        self.detail = detail
        self.symbol = symbol
    }
}
