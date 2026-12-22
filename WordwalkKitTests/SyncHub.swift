import Foundation
import Testing

@testable import WordwalkKit

/// Imitation of the few GitHub calls the exchange makes, the same rules as `web/tests/hub.ts`. No network.
final class SyncHub: @unchecked Sendable {
    static let key = "test-key-0000000000000000"

    private let lock = NSLock()
    private var _files: [String: Data] = [:]
    private var _log: [String] = []
    private var _isPrivate = true
    private var _isOffline = false
    private var _planned: [(status: Int, method: String, headers: [String: String])] = []
    private var _beforePut: (@Sendable () -> Void)?

    private func locked<T>(_ body: () -> T) -> T { lock.withLock(body) }

    var files: [String: Data] {
        get { locked { _files } }
        set { locked { _files = newValue } }
    }
    var log: [String] {
        get { locked { _log } }
        set { locked { _log = newValue } }
    }
    var isPrivate: Bool {
        get { locked { _isPrivate } }
        set { locked { _isPrivate = newValue } }
    }
    var isOffline: Bool {
        get { locked { _isOffline } }
        set { locked { _isOffline = newValue } }
    }
    var beforePut: (@Sendable () -> Void)? {
        get { locked { _beforePut } }
        set { locked { _beforePut = newValue } }
    }
    /// The next request of this method gets this status.
    func fail(_ status: Int, on method: String, headers: [String: String] = [:]) {
        locked { _planned.append((status, method, headers)) }
    }

    var client: GitHubClient { GitHubClient { [self] request in try answer(request) } }

    static func sha(_ data: Data) -> String {
        "s" + String(data.reduce(UInt64(7)) { ($0 &* 31) &+ UInt64($1) }, radix: 16) + "-\(data.count)"
    }

    /// All events in the repository.
    var events: [Event] {
        files.values.flatMap { data -> [Event] in
            if case .events(let events) = SyncFiles.decode(data) { events } else { [] }
        }
    }

    private func answer(_ request: URLRequest) throws -> (Data, HTTPURLResponse) {
        let url = try #require(request.url)
        let method = request.httpMethod ?? "GET"
        let path = url.path()
        #expect(!url.absoluteString.contains(Self.key), "the key is in an address")
        locked { _log.append("\(method) \(path)") }
        func reply(_ status: Int, _ body: Any? = nil, headers: [String: String] = [:]) throws -> (Data, HTTPURLResponse)
        {
            let data = try (body as? Data) ?? body.map { try JSONSerialization.data(withJSONObject: $0) } ?? Data()
            let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: headers)
            return (data, try #require(response))
        }
        if isOffline { throw URLError(.notConnectedToInternet) }
        let planned = locked { () -> (status: Int, method: String, headers: [String: String])? in
            guard let index = _planned.firstIndex(where: { $0.method == method }) else { return nil }
            return _planned.remove(at: index)
        }
        if let planned { return try reply(planned.status, headers: planned.headers) }
        guard request.value(forHTTPHeaderField: "Authorization") == "Bearer \(Self.key)" else { return try reply(401) }
        let repo = "/repos/me/\(GitHubClient.repoName)"
        if path == "/user" { return try reply(200, ["login": "me"]) }
        if path == repo {
            return try reply(
                200, ["full_name": "me/\(GitHubClient.repoName)", "private": isPrivate, "default_branch": "main"])
        }
        if path == "\(repo)/git/trees/main" {
            if files.isEmpty { return try reply(409) }
            let tree = files.sorted { $0.key < $1.key }
                .map { ["path": $0.key, "type": "blob", "sha": Self.sha($0.value)] }
            let etag = "\"" + tree.compactMap { $0["sha"] }.joined() + "\""
            if request.value(forHTTPHeaderField: "If-None-Match") == etag { return try reply(304) }
            return try reply(200, ["tree": tree], headers: ["ETag": etag])
        }
        if path.contains("/git/blobs/"), let sha = path.split(separator: "/").last {
            return try reply(200, files.values.first { Self.sha($0) == sha })
        }
        if method == "PUT", let range = path.range(of: "/contents/") {
            beforePut?()
            let body = try #require(
                JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any])
            let file = String(path[range.upperBound...])
            let current = files[file]
            if current != nil, body["sha"] == nil { return try reply(422) }
            if let current, body["sha"] as? String != Self.sha(current) { return try reply(409) }
            let data = try #require(Data(base64Encoded: body["content"] as? String ?? ""))
            files[file] = data
            return try reply(current == nil ? 201 : 200, ["content": ["sha": Self.sha(data)]])
        }
        Issue.record("unexpected request \(method) \(path)")
        return try reply(500)
    }
}

/// One device with its own database, key box and clock.
final class SyncDevice: @unchecked Sendable {
    let database: AppDatabase
    let folder: TemporaryFolder
    let name: String
    let clock: Clock
    let engine: SyncEngine
    let keys = Box<String?>(nil)
    let backups = Box(0)

    final class Box<Value: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var _value: Value
        init(_ value: Value) { _value = value }
        var value: Value {
            get { lock.withLock { _value } }
            set { lock.withLock { _value = newValue } }
        }
    }
    typealias Clock = Box<Int64>

    init(
        _ name: String, client: GitHubClient, database: AppDatabase? = nil, folder: TemporaryFolder? = nil,
        key: String? = nil, now: Int64 = 1_796_558_400_000
    ) throws {
        let folder = try folder ?? TemporaryFolder()
        let clock = Clock(now)
        let backups = backups
        let keys = keys
        keys.value = key
        self.name = name
        self.folder = folder
        self.clock = clock
        self.database = try database ?? .inMemory()
        engine = SyncEngine(
            database: self.database, folder: folder.url, client: client,
            keys: SyncKeyStore(
                read: { keys.value },
                save: {
                    keys.value = $0
                    return true
                }, delete: { keys.value = nil }),
            backup: { backups.value += 1 }, now: { clock.value }, pause: { _ in })
    }

    func connect() async { #expect(await engine.connect(SyncHub.key) == nil) }

    @discardableResult
    func sync() async -> Bool { await engine.sync(force: true).isDone }

    /// Records some answers, 20 seconds apart.
    @discardableResult
    func study(_ count: Int = 1, daysAgo: Int64 = 0) async throws -> [Event] {
        let events = (0..<count).map { index in
            clock.value += 20_000
            return Event(
                uuid: UUID().uuidString, ts: clock.value - daysAgo * 86_400_000, tz: 10_800, type: "review.graded",
                payload: #"{"grade":3,"item":"w.go","ms":\#(index)}"#, device: name)
        }
        try await database.append(events)
        return events
    }

    func uuids() async throws -> Set<String> { Set(try await database.allEvents().map(\.uuid)) }
}
