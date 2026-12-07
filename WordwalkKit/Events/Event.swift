import Foundation
import GRDB

/// One immutable fact about the learner's history (SPEC §15).
///
/// Events are identified by `uuid`. Derived state is always computed from events sorted by
/// `(ts, uuid)`, so the result does not depend on the order in which events were inserted or merged.
public struct Event: Codable, Sendable, Hashable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "events"

    /// Canonical upper-case UUID string.
    public var uuid: String
    /// Milliseconds since 1970-01-01 UTC.
    public var ts: Int64
    /// The UTC offset in seconds at the moment of the event (for study days and streaks).
    public var tz: Int
    public var type: String
    /// The payload as compact JSON text with sorted keys.
    public var payload: String
    /// The installation that recorded the event.
    public var device: String

    public init(uuid: String, ts: Int64, tz: Int, type: String, payload: String, device: String) {
        self.uuid = uuid
        self.ts = ts
        self.tz = tz
        self.type = type
        self.payload = payload
        self.device = device
    }

    public enum Columns {
        public static let uuid = Column(CodingKeys.uuid)
        public static let ts = Column(CodingKeys.ts)
        public static let type = Column(CodingKeys.type)
    }

    /// Decodes the payload into a typed value.
    public func decodePayload<T: Decodable>(_: T.Type) throws -> T {
        try JSONCoding.decoder.decode(T.self, from: Data(payload.utf8))
    }

    /// The study day this event belongs to.
    public var studyDay: Int { StudyDay.number(timestampMs: ts, utcOffsetSeconds: tz) }
}

/// Event type names. More types are added as features land (SPEC §15): review graded,
/// item introduced, step completed, story read, checkpoint result.
public enum EventType {
    public static let settingChanged = "settings.changed"
}

/// Creates events with strictly increasing timestamps, so that two events recorded in the same
/// millisecond on this device still replay in the order they were made.
public struct EventFactory: Sendable {
    public let device: String
    private var lastTimestamp: Int64 = 0

    public init(device: String) {
        self.device = device
    }

    public mutating func make(
        type: String, payload: some Encodable, at date: Date = Date(), timeZone: TimeZone = .current
    ) throws -> Event {
        var timestamp = Int64((date.timeIntervalSince1970 * 1000).rounded(.down))
        if timestamp <= lastTimestamp {
            timestamp = lastTimestamp + 1
        }
        lastTimestamp = timestamp
        let data = try JSONCoding.encoder.encode(payload)
        return Event(
            uuid: UUID().uuidString,
            ts: timestamp,
            tz: timeZone.secondsFromGMT(for: date),
            type: type,
            payload: String(decoding: data, as: UTF8.self),
            device: device
        )
    }
}
