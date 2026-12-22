import Foundation

public struct SyncStatus: Sendable, Equatable {
    public enum Phase: Sendable, Equatable { case off, idle, busy }

    public var phase: Phase = .off
    public var error: SyncError?
    public var lastSync: Date?

    public init() {}

    /// A trouble that stays until the owner does something.
    public var needsOwner: Bool { phase != .off && error.map { !$0.passes } == true }
}

/// Sync with the phone through the owner's private GitHub repository (D-051). Off until a key is pasted: then
/// nothing here runs, and nothing goes to the network.
///
/// The event log only grows, so sync is a union. After reading a file this Mac knows everything in it; a file is
/// written only when this Mac knows more events of it, and only over the version that was read. So nothing can be
/// lost: not after a restored backup, not after an import, not when two devices write at one moment.
public actor SyncEngine {
    /// The newest state; the app shows it.
    public nonisolated let statuses: AsyncStream<SyncStatus>
    private nonisolated let statusInput: AsyncStream<SyncStatus>.Continuation

    private let database: AppDatabase
    private let client: GitHubClient
    private let keys: SyncKeyStore
    private let store: SyncMetaStore
    /// A copy of everything on this Mac before anything from outside is mixed in.
    private let backup: @Sendable () async throws -> Void
    private let now: @Sendable () -> Int64
    private let pause: @Sendable (Int) async -> Void

    public private(set) var status = SyncStatus() { didSet { statusInput.yield(status) } }
    private(set) var retryAt: Int64 = 0
    private var meta: SyncMeta?
    private var key: String?
    private var running: Task<SyncOutcome, Never>?
    /// Another key, a restored backup or "off" makes everything still running belong to the past.
    private var epoch = 0
    private var failures = 0
    private var privacyCheckedAt = Int64.min
    private var added = 0

    private static let hour: Int64 = 3_600_000

    public init(
        database: AppDatabase, folder: URL, client: GitHubClient, keys: SyncKeyStore,
        backup: @escaping @Sendable () async throws -> Void,
        now: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) },
        pause: @escaping @Sendable (Int) async -> Void = { try? await Task.sleep(for: .milliseconds($0)) }
    ) {
        self.database = database
        self.client = client
        self.keys = keys
        self.backup = backup
        self.now = now
        self.pause = pause
        store = SyncMetaStore(folder: folder)
        (statuses, statusInput) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    private var ready: Bool { key != nil && meta != nil }

    // MARK: On and off

    /// Reads the Keychain only when sync was on. Returns whether it is.
    @discardableResult
    public func start() async -> Bool {
        meta = store.load()
        guard let meta else { return false }
        // Before new answers could hide that the data went back in time.
        try? await recheck()
        key = keys.read()
        var next = SyncStatus()
        next.phase = .idle
        next.error = key == nil ? .token : nil
        next.lastSync = meta.lastSync.map(Self.date)
        status = next
        return true
    }

    /// Checks the key, finds the private repository and makes a backup before anything is mixed in.
    public func connect(_ raw: String) async -> SyncError? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (20...300).contains(text.utf8.count), text.utf8.allSatisfy({ (0x21...0x7E).contains($0) })
        else { return .token }
        do {
            let repo = try await client.findRepo(key: text)
            do { try await backup() } catch { return .storage }
            guard keys.save(text) else { return .storage }
            restart()
            key = text
            var next = meta ?? SyncMeta(repo: repo.fullName, branch: repo.defaultBranch)
            if next.repo != repo.fullName { next = SyncMeta(repo: repo.fullName, branch: repo.defaultBranch) }
            next.branch = repo.defaultBranch
            next.etag = nil
            try save(next)
            var connected = SyncStatus()
            connected.phase = .idle
            connected.lastSync = next.lastSync.map(Self.date)
            status = connected
            return nil
        } catch let failure as GitHubClient.Failure {
            return failure.code
        } catch {
            return .storage
        }
    }

    /// The key leaves this Mac; the progress stays.
    public func disconnect() {
        restart()
        key = nil
        meta = nil
        keys.delete()
        try? store.erase()
        status = SyncStatus()
    }

    /// The data is about to be replaced by a backup: whatever is running must not write anything more.
    public func interrupt() async {
        let unfinished = running
        restart()
        if status.phase == .busy { status.phase = .idle }
        _ = await unfinished?.value
    }

    /// The data was replaced by a backup. Files of which less is known now are read again before they can be written.
    public func dataWasReplaced() async {
        try? await recheck()
    }

    private func restart() {
        epoch += 1
        running = nil
        failures = 0
        retryAt = 0
        privacyCheckedAt = .min
    }

    // MARK: One exchange

    /// Something here is not in the repository yet.
    public func hasSomethingToSend() async -> Bool {
        guard ready else { return false }
        return (try? await unsent().isEmpty) == false
    }

    /// Reads, merges, sends. `pushOnly` skips the reading: used while the app is closing.
    @discardableResult
    public func sync(pushOnly: Bool = false, force: Bool = false) async -> SyncOutcome {
        if let running { return await running.value }
        guard ready, force || now() >= retryAt, !(pushOnly && status.needsOwner) else { return SyncOutcome() }
        let mine = epoch
        let task = Task { await self.exchange(pushOnly: pushOnly, epoch: mine) }
        running = task
        let outcome = await task.value
        if mine == epoch { running = nil }
        return outcome
    }

    /// Sync was turned off or started over meanwhile: this run must not write anything more.
    private struct Stale: Error {}
    private func check(_ mine: Int) throws { if mine != epoch { throw Stale() } }

    private func exchange(pushOnly: Bool, epoch mine: Int) async -> SyncOutcome {
        status.phase = .busy
        added = 0
        do {
            try await recheck()
            try check(mine)
            if !pushOnly { try await pull(mine) }
            var attempt = 0
            while true {
                do {
                    try await push(mine)
                    break
                } catch let failure as GitHubClient.Failure where failure.code == .conflict && attempt < 3 {
                    // Another device wrote at the same moment: read again and repeat.
                    await pause(300 << attempt)
                    attempt += 1
                    try check(mine)
                    try await pull(mine, fresh: true)
                }
            }
            try change { $0.lastSync = now() }
            failures = 0
            retryAt = 0
            var next = SyncStatus()
            next.phase = .idle
            next.lastSync = Self.date(now())
            status = next
            return SyncOutcome(isDone: true, added: added)
        } catch {
            if mine == epoch { failed(error as? GitHubClient.Failure ?? GitHubClient.Failure(code: .storage)) }
            return SyncOutcome(isDone: false, added: added)
        }
    }

    private func failed(_ failure: GitHubClient.Failure) {
        if failure.retryAt > 0 {
            retryAt = failure.retryAt
        } else if failure.code == .offline {
            retryAt = now() + 15_000
        } else {
            // 2, 4, 8… minutes, at most half an hour.
            retryAt = now() + min(1_800_000, 120_000 << Int64(min(failures, 4)))
            failures += 1
        }
        status.phase = .idle
        status.error = failure.code
    }

    /// Milliseconds until the next attempt after a trouble that passes by itself.
    public func retryDelay() -> Int64? {
        guard ready, let error = status.error, error.passes else { return nil }
        return max(retryAt - now(), 1000) + 500
    }

    // MARK: Reading

    private func pull(_ mine: Int, fresh: Bool = false) async throws {
        guard let key, let current = meta else { throw Stale() }
        let repo = current.repo
        // The repository could have been opened to everybody since the key was pasted.
        if privacyCheckedAt == .min || now() - privacyCheckedAt > Self.hour {
            let reply = try await client.call("GET", "/repos/\(repo)", key: key)
            try check(mine)
            guard try reply.decode(GitHubClient.Repo.self).isPrivate else {
                throw GitHubClient.Failure(code: .isPublic)
            }
            privacyCheckedAt = now()
        }
        let branch = current.branch.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "main"
        var headers: [String: String] = [:]
        if let etag = current.etag, !fresh { headers["If-None-Match"] = etag }
        let reply = try await client.call(
            "GET", "/repos/\(repo)/git/trees/\(branch)?recursive=1", key: key, headers: headers, allow: [304, 404, 409])
        try check(mine)
        if reply.status == 304 { return }
        guard reply.ok else {
            // A repository without a single file answers 404 or 409. Make sure it is really still there.
            _ = try await client.call("GET", "/repos/\(repo)", key: key)
            try check(mine)
            try forget { _ in true }
            return
        }
        let tree = try reply.decode(GitHubClient.Tree.self)
        // Files that are gone (the repository was cleared or made anew) are sent again by whoever knows their events.
        if tree.truncated != true {
            let present = Set(tree.tree.map(\.path))
            try forget { !present.contains($0) }
        }
        var newerSeen = false
        for item in tree.tree where item.type == "blob" && SyncFiles.isEventFile(item.path) {
            guard meta?.shas[item.path] != item.sha else { continue }
            let blob = try await client.call(
                "GET", "/repos/\(repo)/git/blobs/\(item.sha)", key: key,
                headers: ["Accept": "application/vnd.github.raw+json"])
            try check(mine)
            var events: [Event] = []
            switch SyncFiles.decode(blob.data) {
            case .newer:
                newerSeen = true
                continue
            // A broken file must not stop the others; it is written anew if its events are known here.
            case .broken: break
            case .events(let read): events = read
            }
            added += try await database.append(events)
            try check(mine)
            // The file counts as read only after its events are on disk.
            let known = Set(events.filter { SyncFiles.path(of: $0) == item.path }.map(\.uuid)).count
            try change {
                $0.shas[item.path] = item.sha
                $0.counts[item.path] = known
            }
        }
        if newerSeen { throw GitHubClient.Failure(code: .newer) }
        try change { $0.etag = reply.etag }
    }

    /// Fewer events than were read once: the data here went back in time (an old backup was restored). Those files
    /// are read again before they can be written.
    private func recheck() async throws {
        guard meta != nil else { return }
        let local = try await database.syncFiles()
        guard let counts = meta?.counts else { return }
        try forget { (local[$0]?.count ?? 0) < (counts[$0] ?? 0) }
    }

    private func forget(_ isGone: (String) -> Bool) throws {
        guard let gone = meta?.shas.keys.filter(isGone), !gone.isEmpty else { return }
        try change {
            for path in gone {
                $0.shas[path] = nil
                $0.counts[path] = nil
            }
            $0.etag = nil
        }
    }

    private func change(_ edit: (inout SyncMeta) -> Void) throws {
        guard var next = meta else { throw Stale() }
        edit(&next)
        try save(next)
    }

    private func save(_ next: SyncMeta) throws {
        meta = next
        try store.save(next)
    }

    // MARK: Sending

    private struct Body: Encodable {
        let message = "sync"
        let content: String
        let sha: String?
    }

    /// Files of which more is known here than there, the newest week first.
    private func unsent() async throws -> [(path: String, file: LocalSyncFile)] {
        let local = try await database.syncFiles()
        let counts = meta?.counts ?? [:]
        return
            local
            .filter { $0.value.count > (counts[$0.key] ?? 0) }
            .sorted { ($1.value.monday, $0.key) < ($0.value.monday, $1.key) }
            .map { ($0.key, $0.value) }
    }

    private func push(_ mine: Int) async throws {
        for (path, file) in try await unsent() {
            try check(mine)
            guard let key, let current = meta else { throw Stale() }
            let events = try await database.events(in: file)
            let content = try SyncFiles.encode(events).base64EncodedString()
            let body = try JSONEncoder().encode(Body(content: content, sha: current.shas[path]))
            try check(mine)
            let reply = try await client.call(
                "PUT", "/repos/\(current.repo)/contents/\(path)", key: key, body: body, allow: [409, 422])
            try check(mine)
            guard reply.ok else { throw GitHubClient.Failure(code: .conflict) }
            let sha = try reply.decode(GitHubClient.Written.self).content.sha
            try change {
                $0.shas[path] = sha
                $0.counts[path] = events.count
            }
        }
    }

    private static func date(_ ms: Int64) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }
}

/// The result of one exchange.
public struct SyncOutcome: Sendable, Equatable {
    public var isDone = false
    /// How many events of other devices arrived.
    public var added = 0
}
