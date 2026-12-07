import Foundation

/// Where the app keeps its data: `~/Library/Application Support/Wordwalk/`.
public enum DataLocation {
    /// Tests and UI tests point the app at a temporary folder with this environment variable.
    public static let overrideVariable = "WORDWALK_DATA_DIR"

    public static func directory(environment: [String: String] = ProcessInfo.processInfo.environment) throws -> URL {
        if let override = environment[overrideVariable], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return support.appendingPathComponent("Wordwalk", isDirectory: true)
    }

    public static func databaseURL(in directory: URL) -> URL {
        directory.appendingPathComponent("wordwalk.sqlite")
    }

    public static func backupsDirectory(in directory: URL) -> URL {
        directory.appendingPathComponent("Backups", isDirectory: true)
    }
}
