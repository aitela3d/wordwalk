import Foundation

public enum AppLanguage: String, Codable, CaseIterable, Sendable {
    case ru
    case en
}

public enum SpeechRate: String, Codable, CaseIterable, Sendable {
    case normal
    case slow

    /// Multiplier applied to the system's default speaking rate.
    public var multiplier: Float {
        switch self {
        case .normal: 1.0
        case .slow: 0.75
        }
    }
}

/// The window theme. Dark first (SPEC §16).
public enum AppAppearance: String, Codable, CaseIterable, Sendable {
    case dark
    case light
    case system
}

/// Interface accent colors (SPEC §12, D-044). Cornflower (`sky`, the default) and Biscuit orange are
/// always available; Path chests unlock the others. Raw values are stored in events: never change them.
public enum AccentChoice: String, Codable, CaseIterable, Sendable {
    case biscuit
    case honey
    case berry
    case mint
    case sky
    case lavender

    /// Always available, in this order.
    public static let free: [AccentChoice] = [.sky, .biscuit]
    /// The order of the Settings picker: the free colors, then the ones chests unlock, in unlock order.
    public static let pickerOrder: [AccentChoice] = free + allCases.filter { !free.contains($0) }
}

/// The learner's settings. Derived from `settings.changed` events (last change wins).
public struct AppSettings: Equatable, Sendable {
    public static let newItemsOptions = [5, 10, 15, 20, 30]
    public static let dailyGoalOptions = [30, 50, 100]
    public static let retentionRange = 0.85...0.95

    public var language: AppLanguage = .ru
    public var newItemsPerDay = 10
    public var dailyGoalXP = 50
    public var desiredRetention = 0.90
    public var soundsEnabled = true
    public var soundVolume = 0.7
    /// Identifier of an installed en-US voice; `nil` picks the best installed one.
    public var voiceIdentifier: String?
    public var speechRate: SpeechRate = .normal
    public var accent: AccentChoice = .sky
    public var appearance: AppAppearance = .dark

    public init() {}

    public enum Key: String, CaseIterable, Sendable {
        case language
        case newItemsPerDay
        case dailyGoalXP
        case desiredRetention
        case soundsEnabled
        case soundVolume
        case voiceIdentifier
        case speechRate
        case accent
        case appearance
    }

    /// Applies one change. Unknown keys and invalid values are ignored, so a bad or
    /// future event can never break the app. Returns whether anything changed.
    @discardableResult
    public mutating func apply(key: String, value: JSONValue) -> Bool {
        guard let key = Key(rawValue: key) else { return false }
        let before = self
        switch key {
        case .language:
            if let parsed = value.stringValue.flatMap(AppLanguage.init(rawValue:)) { language = parsed }
        case .newItemsPerDay:
            if let parsed = value.intValue, Self.newItemsOptions.contains(parsed) { newItemsPerDay = parsed }
        case .dailyGoalXP:
            if let parsed = value.intValue, Self.dailyGoalOptions.contains(parsed) { dailyGoalXP = parsed }
        case .desiredRetention:
            if let parsed = value.doubleValue, Self.retentionRange.contains(parsed) { desiredRetention = parsed }
        case .soundsEnabled:
            if let parsed = value.boolValue { soundsEnabled = parsed }
        case .soundVolume:
            if let parsed = value.doubleValue, (0.0...1.0).contains(parsed) { soundVolume = parsed }
        case .voiceIdentifier:
            if case .null = value {
                voiceIdentifier = nil
            } else if let parsed = value.stringValue, !parsed.isEmpty {
                voiceIdentifier = parsed
            }
        case .speechRate:
            if let parsed = value.stringValue.flatMap(SpeechRate.init(rawValue:)) { speechRate = parsed }
        case .accent:
            if let parsed = value.stringValue.flatMap(AccentChoice.init(rawValue:)) { accent = parsed }
        case .appearance:
            if let parsed = value.stringValue.flatMap(AppAppearance.init(rawValue:)) { appearance = parsed }
        }
        return self != before
    }

    public func value(for key: Key) -> JSONValue {
        switch key {
        case .language: .string(language.rawValue)
        case .newItemsPerDay: .int(Int64(newItemsPerDay))
        case .dailyGoalXP: .int(Int64(dailyGoalXP))
        case .desiredRetention: .double(desiredRetention)
        case .soundsEnabled: .bool(soundsEnabled)
        case .soundVolume: .double(soundVolume)
        case .voiceIdentifier: voiceIdentifier.map(JSONValue.string) ?? .null
        case .speechRate: .string(speechRate.rawValue)
        case .accent: .string(accent.rawValue)
        case .appearance: .string(appearance.rawValue)
        }
    }

    /// All settings as a JSON object, for export files.
    public var snapshot: [String: JSONValue] {
        Dictionary(uniqueKeysWithValues: Key.allCases.map { ($0.rawValue, value(for: $0)) })
    }

    /// Rebuilds settings from events. Events must be in replay order.
    public static func replay(_ events: [Event]) -> AppSettings {
        var settings = AppSettings()
        for event in events where event.type == EventType.settingChanged {
            guard let change = try? event.decodePayload(SettingChange.self) else { continue }
            settings.apply(key: change.key, value: change.value)
        }
        return settings
    }
}

/// Payload of a `settings.changed` event.
public struct SettingChange: Codable, Sendable, Equatable {
    public var key: String
    public var value: JSONValue

    public init(key: AppSettings.Key, value: JSONValue) {
        self.key = key.rawValue
        self.value = value
    }
}

extension AppDatabase {
    public func loadSettings() async throws -> AppSettings {
        AppSettings.replay(try await events(ofType: EventType.settingChanged))
    }
}
