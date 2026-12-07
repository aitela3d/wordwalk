import Foundation

@testable import WordwalkKit

/// A temporary folder removed when the value is deinitialized.
final class TemporaryFolder {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("wordwalk-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    func file(_ name: String) -> URL { url.appendingPathComponent(name) }
}

let utc = TimeZone(identifier: "UTC")!
let moscow = TimeZone(identifier: "Europe/Moscow")!

/// 2026-12-06 12:00:00 UTC.
let referenceDate = Date(timeIntervalSince1970: 1_796_558_400)

func settingEvent(
    _ key: AppSettings.Key, _ value: JSONValue, ts: Int64, uuid: String = UUID().uuidString, device: String = "test"
) throws -> Event {
    let payload = try JSONCoding.encoder.encode(SettingChange(key: key, value: value))
    return Event(
        uuid: uuid, ts: ts, tz: 0, type: EventType.settingChanged, payload: String(decoding: payload, as: UTF8.self),
        device: device)
}
