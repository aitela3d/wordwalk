import Foundation

/// Study days start at 04:00 local time (SPEC §7.1), so a late-night session counts for the previous day.
///
/// Every event stores its UTC timestamp and the UTC offset of the moment it happened,
/// so the study day of an event never changes, even after travel or a time zone change.
public enum StudyDay {
    public static let boundaryHour = 4

    /// A study day as a running number of days since 1970-01-01.
    public static func number(timestampMs: Int64, utcOffsetSeconds: Int) -> Int {
        let localSeconds = floorDiv(timestampMs, 1000) + Int64(utcOffsetSeconds) - Int64(boundaryHour * 3600)
        return Int(floorDiv(localSeconds, 86_400))
    }

    public static func number(for date: Date, timeZone: TimeZone = .current) -> Int {
        number(
            timestampMs: Int64((date.timeIntervalSince1970 * 1000).rounded(.down)),
            utcOffsetSeconds: timeZone.secondsFromGMT(for: date)
        )
    }

    /// The study day as an ISO date such as "2026-12-06".
    public static func isoDate(dayNumber: Int) -> String {
        let (year, month, day) = civilDate(fromDays: dayNumber)
        let yearText = String(year)
        let paddedYear = String(repeating: "0", count: max(0, 4 - yearText.count)) + yearText
        return "\(paddedYear)-\(twoDigits(month))-\(twoDigits(day))"
    }

    private static func twoDigits(_ value: Int) -> String {
        value < 10 ? "0\(value)" : String(value)
    }

    private static func floorDiv(_ lhs: Int64, _ rhs: Int64) -> Int64 {
        let quotient = lhs / rhs
        return (lhs % rhs != 0 && (lhs < 0) != (rhs < 0)) ? quotient - 1 : quotient
    }

    /// Converts days since 1970-01-01 to a Gregorian date (algorithm by Howard Hinnant).
    static func civilDate(fromDays days: Int) -> (year: Int, month: Int, day: Int) {
        let shifted = days + 719_468
        let era = (shifted >= 0 ? shifted : shifted - 146_096) / 146_097
        let dayOfEra = shifted - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let monthIndex = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * monthIndex + 2) / 5 + 1
        let month = monthIndex < 10 ? monthIndex + 3 : monthIndex - 9
        let year = yearOfEra + era * 400 + (month <= 2 ? 1 : 0)
        return (year, month, day)
    }
}
