import Foundation
import Security

/// Where the GitHub key lives. The tests use a box in memory instead of the Keychain.
public struct SyncKeyStore: Sendable {
    var read: @Sendable () -> String?
    var save: @Sendable (String) -> Bool
    var delete: @Sendable () -> Void

    public init(
        read: @escaping @Sendable () -> String?, save: @escaping @Sendable (String) -> Bool,
        delete: @escaping @Sendable () -> Void
    ) {
        self.read = read
        self.save = save
        self.delete = delete
    }

    /// One generic password in the login keychain. It is never logged, exported or backed up.
    public static func keychain(service: String) -> SyncKeyStore {
        let query: @Sendable () -> [String: Any] = {
            [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: GitHubClient.repoName,
            ]
        }
        return SyncKeyStore(
            read: {
                var request = query()
                request[kSecReturnData as String] = true
                request[kSecMatchLimit as String] = kSecMatchLimitOne
                var result: CFTypeRef?
                guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess, let data = result as? Data
                else { return nil }
                return String(data: data, encoding: .utf8)
            },
            save: { key in
                let data = Data(key.utf8)
                let status = SecItemUpdate(
                    query() as CFDictionary, [kSecValueData as String: data] as CFDictionary)
                if status == errSecSuccess { return true }
                guard status == errSecItemNotFound else { return false }
                var item = query()
                item[kSecValueData as String] = data
                item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
                return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
            },
            delete: { SecItemDelete(query() as CFDictionary) })
    }
}

/// What this Mac has read or written: the version of every file and how many events it holds.
struct SyncMeta: Codable, Sendable, Equatable {
    var repo: String
    var branch: String
    var etag: String?
    var shas: [String: String] = [:]
    var counts: [String: Int] = [:]
    var lastSync: Int64?
}

/// `SyncMeta` on disk, next to the database. Losing it is harmless: everything is compared anew.
struct SyncMetaStore: Sendable {
    let url: URL

    init(folder: URL) { url = folder.appendingPathComponent("state.json") }

    func load() -> SyncMeta? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(SyncMeta.self, from: $0) }
    }

    func save(_ meta: SyncMeta) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONCoding.encoder.encode(meta).write(to: url, options: .atomic)
    }

    func erase() throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }
}
