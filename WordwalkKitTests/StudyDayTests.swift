import Foundation
import Testing

@testable import WordwalkKit

struct StudyDayTests {
    /// 2026-12-06 00:00:00 UTC in milliseconds.
    let midnightUTC: Int64 = 1_796_515_200_000

    @Test func dayStartsAtFourInTheMorning() {
        let hour: Int64 = 3_600_000
        let day = StudyDay.number(timestampMs: midnightUTC + 4 * hour, utcOffsetSeconds: 0)
        #expect(StudyDay.isoDate(dayNumber: day) == "2026-12-06")
        #expect(StudyDay.number(timestampMs: midnightUTC + 4 * hour - 1, utcOffsetSeconds: 0) == day - 1)
        #expect(StudyDay.number(timestampMs: midnightUTC + 28 * hour - 1, utcOffsetSeconds: 0) == day)
        #expect(StudyDay.number(timestampMs: midnightUTC + 28 * hour, utcOffsetSeconds: 0) == day + 1)
    }

    @Test func lateNightCountsForThePreviousDay() {
        // 01:30 local time on Dec 7 in Moscow (UTC+3) still belongs to Dec 6.
        let ts = midnightUTC + Int64((24 + 1.5 - 3) * 3_600_000)
        let day = StudyDay.number(timestampMs: ts, utcOffsetSeconds: 3 * 3600)
        #expect(StudyDay.isoDate(dayNumber: day) == "2026-12-06")
    }

    @Test func usesTheOffsetStoredWithTheEvent() {
        // 05:00 UTC is 08:00 in Moscow (Dec 6) but 21:00 on Dec 5 in Los Angeles (UTC-8).
        let ts = midnightUTC + 5 * 3_600_000
        #expect(
            StudyDay.isoDate(dayNumber: StudyDay.number(timestampMs: ts, utcOffsetSeconds: 3 * 3600)) == "2026-12-06")
        #expect(
            StudyDay.isoDate(dayNumber: StudyDay.number(timestampMs: ts, utcOffsetSeconds: -8 * 3600)) == "2026-12-05")
    }

    @Test func dateBasedHelperMatchesTimestampHelper() {
        let day = StudyDay.number(for: referenceDate, timeZone: moscow)
        #expect(day == StudyDay.number(timestampMs: 1_796_558_400_000, utcOffsetSeconds: 3 * 3600))
        #expect(StudyDay.isoDate(dayNumber: day) == "2026-12-06")
    }

    @Test func civilDateConversion() {
        #expect(StudyDay.isoDate(dayNumber: 0) == "1970-01-01")
        #expect(StudyDay.isoDate(dayNumber: 20_793) == "2026-12-06")
        #expect(StudyDay.isoDate(dayNumber: 11_016) == "2000-02-29")
        #expect(StudyDay.isoDate(dayNumber: -1) == "1969-12-31")
    }
}
