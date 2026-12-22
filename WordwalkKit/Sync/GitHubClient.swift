import Foundation

/// What can go wrong with the exchange. The same names as in the phone version.
public enum SyncError: String, Error, Sendable, Equatable, CaseIterable {
    case token, access, noRepo, isPublic, limit, offline, server, conflict, storage, newer

    /// Passes by itself: the next attempt comes without the owner.
    public var passes: Bool { [.offline, .limit, .server, .conflict].contains(self) }
}

/// The few GitHub calls the exchange needs. The key goes only into the Authorization header: never into
/// addresses, messages or logs.
public struct GitHubClient: Sendable {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

    struct Failure: Error, Sendable, Equatable {
        var code: SyncError
        /// When GitHub allows the next request, milliseconds since 1970.
        var retryAt: Int64 = 0
    }

    struct Reply: Sendable {
        let status: Int
        let data: Data
        let etag: String?

        var ok: Bool { (200..<300).contains(status) }

        func decode<T: Decodable>(_ type: T.Type) throws -> T {
            guard let value = try? JSONDecoder().decode(type, from: data) else { throw Failure(code: .server) }
            return value
        }
    }

    public static let repoName = "wordwalk-data"
    private static let api = "https://api.github.com"

    let send: Transport

    public init(send: @escaping Transport) { self.send = send }

    /// Nothing about the exchange stays on disk: no cache, no cookies.
    public static func live() -> GitHubClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.timeoutIntervalForRequest = 30
        let session = URLSession(configuration: configuration)
        return GitHubClient { request in
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            return (data, http)
        }
    }

    func call(
        _ method: String, _ path: String, key: String, headers: [String: String] = [:], body: Data? = nil,
        allow: Set<Int> = []
    ) async throws -> Reply {
        guard let url = URL(string: Self.api + path) else { throw Failure(code: .server) }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData)
        request.httpMethod = method
        request.httpBody = body
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("Wordwalk", forHTTPHeaderField: "User-Agent")
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }

        let data: Data
        let response: HTTPURLResponse
        do { (data, response) = try await send(request) } catch { throw Failure(code: .offline) }

        let status = response.statusCode
        let reply = Reply(status: status, data: data, etag: response.value(forHTTPHeaderField: "ETag"))
        if reply.ok { return reply }
        if status == 401 { throw Failure(code: .token) }
        let wait = response.value(forHTTPHeaderField: "Retry-After").flatMap(Int64.init) ?? 0
        let spent = response.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0"
        if status == 429 || (status == 403 && (spent || wait > 0)) {
            let now = Int64(Date().timeIntervalSince1970 * 1000)
            let reset = (response.value(forHTTPHeaderField: "X-RateLimit-Reset").flatMap(Int64.init) ?? 0) * 1000
            throw Failure(code: .limit, retryAt: wait > 0 ? now + wait * 1000 : reset > now ? reset : now + 60_000)
        }
        if allow.contains(status) { return reply }
        throw Failure(code: status == 403 || status == 404 ? .access : .server)
    }

    // MARK: Answers of GitHub

    struct User: Decodable { let login: String }

    struct Repo: Decodable {
        let fullName: String
        let isPrivate: Bool
        let defaultBranch: String

        enum CodingKeys: String, CodingKey {
            case fullName = "full_name"
            case isPrivate = "private"
            case defaultBranch = "default_branch"
        }
    }

    struct Tree: Decodable {
        struct Item: Decodable {
            let path: String
            let type: String
            let sha: String
        }
        let truncated: Bool?
        let tree: [Item]
    }

    struct Written: Decodable {
        struct Content: Decodable { let sha: String }
        let content: Content
    }

    /// The private repository of the key's owner. Any other one is refused.
    func findRepo(key: String) async throws -> Repo {
        let user = try await call("GET", "/user", key: key).decode(User.self)
        guard let name = user.login.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else {
            throw Failure(code: .server)
        }
        let reply = try await call("GET", "/repos/\(name)/\(Self.repoName)", key: key, allow: [403, 404])
        guard reply.ok else { throw Failure(code: .noRepo) }
        let repo = try reply.decode(Repo.self)
        guard repo.isPrivate else { throw Failure(code: .isPublic) }
        return repo
    }
}
