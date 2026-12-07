import Foundation
import GRDB

/// The JSON export file (SPEC §15): all events, plus readable snapshots of settings and My words.
///
/// Import only uses `events`. The snapshots are derived from events and exist so that a person
/// can read the file.
public struct ExportFile: Codable, Sendable {
    public static let formatName = "wordwalk-export"
    public static let currentVersion = 1

    public var format: String
    public var version: Int
    public var exportedAt: String
    public var appVersion: String
    public var events: [ExportedEvent]
    public var settings: [String: JSONValue]
    public var myWords: [JSONValue]
}

public struct ExportedEvent: Codable, Sendable, Equatable {
    public var uuid: String
    public var ts: Int64
    public var tz: Int
    public var type: String
    public var device: String
    public var payload: JSONValue
}

public struct ImportResult: Sendable, Equatable {
    public var added: Int
    public var alreadyPresent: Int
}

public enum ImportError: Error, Equatable, Sendable {
    /// The file is not JSON or not a Wordwalk export.
    case notAnExportFile
    /// The file was made by a newer version of the app.
    case madeByNewerVersion
    /// An event in the file is broken. Nothing was imported.
    case invalidEvent(String)
}

extension AppDatabase {
    /// Builds the export file for the current data.
    public func exportData(appVersion: String, now: Date = Date()) async throws -> Data {
        let events = try await allEvents()
        let exported = try events.map { event in
            ExportedEvent(
                uuid: event.uuid, ts: event.ts, tz: event.tz, type: event.type, device: event.device,
                payload: try JSONValue.parse(event.payload))
        }
        let file = ExportFile(
            format: ExportFile.formatName,
            version: ExportFile.currentVersion,
            exportedAt: ISO8601DateFormatter().string(from: now),
            appVersion: appVersion,
            events: exported,
            settings: AppSettings.replay(events).snapshot,
            myWords: []
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(file)
    }

    /// Merges the events of an export file into the database (SPEC §15).
    ///
    /// Events are matched by uuid, so importing the same file twice changes nothing, and
    /// importing several files gives the same result in any order. The whole file is checked
    /// before anything is written; one broken event rejects the file.
    public func importData(_ data: Data) async throws -> ImportResult {
        let events = try Self.parseExport(data)
        return try await writer.write { db in
            let added = try Self.insertIgnoringDuplicates(events, db: db)
            return ImportResult(added: added, alreadyPresent: events.count - added)
        }
    }

    static func parseExport(_ data: Data) throws -> [Event] {
        struct Header: Decodable {
            var format: String
            var version: Int
        }
        guard let header = try? JSONDecoder().decode(Header.self, from: data),
            header.format == ExportFile.formatName
        else { throw ImportError.notAnExportFile }
        guard header.version <= ExportFile.currentVersion else { throw ImportError.madeByNewerVersion }
        guard let file = try? JSONDecoder().decode(ExportFile.self, from: data) else {
            throw ImportError.notAnExportFile
        }
        return try file.events.map(validate)
    }

    static func validate(_ exported: ExportedEvent) throws -> Event {
        guard let uuid = UUID(uuidString: exported.uuid) else {
            throw ImportError.invalidEvent("uuid \(exported.uuid)")
        }
        let type = exported.type.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !type.isEmpty, type.count <= 64 else { throw ImportError.invalidEvent("type of \(exported.uuid)") }
        guard exported.ts > 0 else { throw ImportError.invalidEvent("time of \(exported.uuid)") }
        guard abs(exported.tz) <= 18 * 3600 else { throw ImportError.invalidEvent("time zone of \(exported.uuid)") }
        let payload: String
        do {
            payload = try exported.payload.jsonText()
        } catch {
            throw ImportError.invalidEvent("payload of \(exported.uuid)")
        }
        return Event(
            uuid: uuid.uuidString, ts: exported.ts, tz: exported.tz, type: type, payload: payload,
            device: exported.device)
    }
}
