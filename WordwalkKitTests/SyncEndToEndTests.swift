import Foundation
import Testing

@testable import WordwalkKit

/// The real Mac code against the phone version in a real browser engine: scripts/e2e_sync.sh starts both and a
/// local server that behaves like GitHub.
struct SyncEndToEndTests {
    static let hub = ProcessInfo.processInfo.environment["WORDWALK_HUB"].flatMap(URL.init)

    @Test(.enabled(if: hub != nil), .timeLimit(.minutes(2)))
    func theMacAndThePhoneAgree() async throws {
        let hub = try #require(Self.hub)
        let client = GitHubClient { request in
            var local = request
            local.url = request.url.flatMap {
                URL(
                    string: $0.absoluteString.replacingOccurrences(
                        of: "https://api.github.com", with: hub.absoluteString))
            }
            let (data, response) = try await URLSession.shared.data(for: local)
            return (data, try #require(response as? HTTPURLResponse))
        }
        let library = try ContentLibrary.load(from: WebFixtureTests.root.appendingPathComponent("content"))
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let mac = try SyncDevice(UUID().uuidString, client: client, now: now)
        var factory = EventFactory(device: mac.name)
        let past = Date().addingTimeInterval(-10 * 86_400)
        // Ten days ago: the test was skipped, 30 words were learned.
        var events = [
            try factory.make(
                type: EventType.placementCompleted,
                payload: PlacementCompleted(skipped: true, scores: [:], knownCount: 0), at: past)
        ]
        let words = library.words(in: .top100).prefix(30)
        for word in words {
            events.append(
                try factory.make(
                    type: EventType.reviewGraded,
                    payload: ReviewGraded(item: word.id, grade: .good, exercise: "typeEnglish", ms: 3000), at: past))
        }
        events.append(
            try factory.make(
                type: EventType.myWordAdded, payload: MyWordAdded(en: "render farm", ru: "рендер-ферма"), at: past))
        try await mac.database.append(events)
        await mac.connect()
        #expect(await mac.sync())

        // The phone reads this, studies and writes its own file.
        var fromPhone: [Event] = []
        for _ in 0..<100 where fromPhone.isEmpty {
            try await Task.sleep(for: .milliseconds(600))
            let (data, _) = try await URLSession.shared.data(from: hub.appendingPathComponent("files"))
            for (path, text) in try JSONDecoder().decode([String: String].self, from: data)
            where !path.contains(mac.name) {
                if case .events(let read) = SyncFiles.decode(Data(text.utf8)) { fromPhone += read }
            }
        }
        let graded = fromPhone.filter { $0.type == EventType.reviewGraded }
        #expect(graded.count >= 5)
        #expect(await mac.sync())
        let all = try await mac.database.allEvents()
        #expect(Set(all.map(\.uuid)).isSuperset(of: Set((events + graded).map(\.uuid))))

        // The Mac understands every answer of the phone.
        let state = LearnerState(replaying: all)
        #expect(state.totalReviews == words.count + graded.count)
        #expect(state.memory.cards.count == words.count)
        let today = StudyDay.number(for: Date())
        #expect(state.xp(on: today) > 0)
        #expect(state.myWords.map(\.en) == ["render farm"])
    }
}
