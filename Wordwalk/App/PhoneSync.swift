import Foundation
import Observation
import WordwalkKit

/// When the exchange with the phone happens and what the app shows about it (D-051). The exchange itself is
/// `SyncEngine`. Without a key nothing here runs.
@Observable
final class PhoneSync {
    private(set) var status = SyncStatus()
    var isOn: Bool { status.phase != .off }

    @ObservationIgnored private var engine: SyncEngine?
    /// Every recorded answer must be on disk before the exchange.
    @ObservationIgnored private var beforeSync: () async -> Void = {}
    @ObservationIgnored private var onNewEvents: () async -> Void = {}
    @ObservationIgnored private var lastPull = Date.distantPast
    @ObservationIgnored private var statusTask: Task<Void, Never>?
    @ObservationIgnored private var laterTask: Task<Void, Never>?
    @ObservationIgnored private var retryTask: Task<Void, Never>?
    @ObservationIgnored private var openTask: Task<Void, Never>?

    /// Where the phone version lives.
    static let site = "https://aitela3d.github.io/wordwalk/"
    /// Name, rights and a year of validity are filled in; the owner picks the repository.
    static let newKeyPage =
        "https://github.com/settings/personal-access-tokens/new"
        + "?name=Wordwalk&description=Wordwalk+sync&expires_in=365&contents=write"

    // MARK: Start

    func start(
        database: AppDatabase, backups: BackupService, folder: URL, beforeSync: @escaping () async -> Void,
        onNewEvents: @escaping () async -> Void
    ) async {
        self.beforeSync = beforeSync
        self.onNewEvents = onNewEvents
        let engine = SyncEngine(
            database: database, folder: folder, client: DebugLaunchOptions.gitHub ?? .live(),
            keys: DebugLaunchOptions.gitHubKeys ?? .keychain(service: Self.keychainService),
            backup: { try backups.makeBackup(kind: .beforeSync) })
        self.engine = engine
        statusTask?.cancel()
        statusTask = Task { [weak self] in
            for await status in engine.statuses { self?.status = status }
        }
        guard await engine.start() else { return }
        // The stream brings the state a moment later, and the first exchange must not wait for it.
        status = await engine.status
        keepOpen()
        await sync()
    }

    /// Test data (WORDWALK_DATA_DIR) never touches the real key.
    private static var keychainService: String {
        let isTest = ProcessInfo.processInfo.environment[DataLocation.overrideVariable]?.isEmpty == false
        return "app.wordwalk.Wordwalk.github" + (isTest ? ".test" : "")
    }

    // MARK: Settings

    /// Returns what is wrong with the key, or nil when sync is on.
    func connect(_ key: String) async -> SyncError? {
        guard let engine else { return .storage }
        await beforeSync()
        if let error = await engine.connect(key) { return error }
        status = await engine.status
        keepOpen()
        return nil
    }

    func disconnect() async {
        for task in [laterTask, retryTask, openTask] { task?.cancel() }
        await engine?.disconnect()
        status = SyncStatus()
    }

    // MARK: When

    /// Something was recorded here: it is sent a minute after the last change.
    func noteLocalChange() { schedule(after: 60) }
    /// A session or a test is over: the phone should see it at once.
    func syncSoon() { schedule(after: 1.5) }

    private func schedule(after seconds: Double) {
        guard isOn else { return }
        laterTask?.cancel()
        laterTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            await self?.sync()
        }
    }

    func becameActive() {
        guard isOn, Date().timeIntervalSince(lastPull) > 20 else { return }
        Task { await sync() }
    }

    func resignedActive() {
        guard isOn else { return }
        Task {
            await beforeSync()
            guard let engine, await engine.hasSomethingToSend() else { return }
            await sync(pushOnly: true)
        }
    }

    /// Before quitting: the phone should see what was just done here. Waits a few seconds at most.
    func finish() async {
        guard isOn, !status.needsOwner, let engine, await engine.hasSomethingToSend() else { return }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await engine.sync(pushOnly: true) }
            group.addTask { try? await Task.sleep(for: .seconds(5)) }
            await group.next()
            group.cancelAll()
        }
    }

    /// An app that simply stays open must also see what was done on the phone.
    private func keepOpen() {
        openTask?.cancel()
        openTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(300))
                guard !Task.isCancelled, let self else { return }
                if !self.status.needsOwner { await self.sync() }
            }
        }
    }

    // MARK: One exchange

    func sync(pushOnly: Bool = false, force: Bool = false) async {
        guard let engine, isOn else { return }
        if !pushOnly { lastPull = Date() }
        await beforeSync()
        let outcome = await engine.sync(pushOnly: pushOnly, force: force)
        if outcome.added > 0 { await onNewEvents() }
        retryTask?.cancel()
        guard let delay = await engine.retryDelay() else { return }
        retryTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(delay))
            guard !Task.isCancelled else { return }
            await self?.sync()
        }
    }

    // MARK: Restoring a backup

    func prepareForRestore() async { await engine?.interrupt() }

    func dataWasReplaced() async {
        await engine?.dataWasReplaced()
        Task { await sync(force: true) }
    }
}
