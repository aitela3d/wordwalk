import Foundation

extension EventType {
    /// The placement test was finished or skipped. Payload: `PlacementCompleted`.
    public static let placementCompleted = "placement.completed"
}

public struct PlacementCompleted: Codable, Sendable, Equatable {
    public var skipped: Bool
    /// Band raw value ("1"…"7") → share of verified known words in the sample.
    public var scores: [String: Double]
    public var knownCount: Int

    public init(skipped: Bool, scores: [String: Double], knownCount: Int) {
        self.skipped = skipped
        self.scores = scores
        self.knownCount = knownCount
    }
}

/// The adaptive placement test (SPEC §7.2): an English word, "Know" / "Don't know"; about one "Know" in
/// three is verified with a 4-option choice of the Russian meaning. Bands are tested from the most
/// frequent; the test stops after a band that is mostly unknown.
public struct PlacementTest: Sendable {
    public static let wordsPerBand = 8
    /// A band at or above this share is known as a whole (SPEC §7.2).
    public static let wholeBandShare = 0.85
    /// Below this share the test stops: later bands are assumed unknown.
    public static let stopShare = 0.5

    public struct Question: Sendable, Equatable {
        public var wordID: String
        public var band: Band
    }

    public enum Step: Sendable, Equatable {
        case ask(Question)
        case verify(Question)
        case finished
    }

    struct Response: Sendable {
        var band: Band
        var saidKnow: Bool
        var verified: Bool?
        var known: Bool { saidKnow && verified != false }
    }

    private let library: ContentLibrary
    private let samples: [Band: [String]]
    private var bandIndex = 0
    private var questionIndex = 0
    private var knowCount = 0
    private var responses: [String: Response] = [:]
    private var order: [String] = []
    public private(set) var step: Step = .finished

    public init(library: ContentLibrary, seed: Int) {
        self.library = library
        var samples: [Band: [String]] = [:]
        for band in Band.allCases {
            let words = library.words(in: band)
            guard !words.isEmpty else { continue }
            let stride = max(words.count / Self.wordsPerBand, 1)
            let offset = abs(seed) % stride
            var picked: [String] = []
            var index = offset
            while picked.count < Self.wordsPerBand, index < words.count {
                picked.append(words[index].id)
                index += stride
            }
            samples[band] = Choices.shuffled(picked, seed: seed &+ band.rawValue)
        }
        self.samples = samples
        step = nextQuestion()
    }

    public var answeredCount: Int { responses.count }
    /// Rough progress for the progress bar: bands tested so far out of all bands.
    public var fractionDone: Double {
        guard step != .finished else { return 1 }
        let total = Double(Band.allCases.count * Self.wordsPerBand)
        return min(Double(bandIndex * Self.wordsPerBand + questionIndex) / total, 1)
    }

    public mutating func answer(know: Bool) {
        guard case .ask(let question) = step else { return }
        responses[question.wordID] = Response(band: question.band, saidKnow: know, verified: nil)
        order.append(question.wordID)
        if know {
            knowCount += 1
            if knowCount % 3 == 1 {
                step = .verify(question)
                return
            }
        }
        advance()
    }

    public mutating func verification(correct: Bool) {
        guard case .verify(let question) = step else { return }
        responses[question.wordID]?.verified = correct
        advance()
    }

    private mutating func advance() {
        questionIndex += 1
        step = nextQuestion()
    }

    private mutating func nextQuestion() -> Step {
        while bandIndex < Band.allCases.count {
            let band = Band.allCases[bandIndex]
            let sample = samples[band] ?? []
            if questionIndex < sample.count {
                return .ask(Question(wordID: sample[questionIndex], band: band))
            }
            let finishedBand = !sample.isEmpty
            bandIndex += 1
            questionIndex = 0
            if finishedBand, share(of: band) < Self.stopShare { return .finished }
        }
        return .finished
    }

    public func share(of band: Band) -> Double {
        let answers = responses.values.filter { $0.band == band }
        guard !answers.isEmpty else { return 0 }
        return Double(answers.filter(\.known).count) / Double(answers.count)
    }

    public var testedBands: [Band] {
        Band.allCases.filter { band in responses.values.contains { $0.band == band } }
    }

    /// Word ids that become known: whole bands at 85% or more (except refuted words), otherwise the
    /// words answered "Know" and not refuted by the check.
    public var knownWordIDs: [String] {
        var result: [String] = []
        for band in testedBands {
            if share(of: band) >= Self.wholeBandShare {
                let refuted = Set(responses.filter { $0.value.band == band && $0.value.verified == false }.map(\.key))
                result += library.words(in: band).map(\.id).filter { !refuted.contains($0) }
            } else {
                result += order.filter { responses[$0]?.band == band && responses[$0]?.known == true }
            }
        }
        return result
    }

    public var summary: PlacementCompleted {
        var scores: [String: Double] = [:]
        for band in testedBands {
            scores[String(band.rawValue)] = (share(of: band) * 100).rounded() / 100
        }
        return PlacementCompleted(skipped: false, scores: scores, knownCount: knownWordIDs.count)
    }
}
