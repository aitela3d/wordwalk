import Foundation

extension EventType {
    /// A story was read to the end and its questions answered. Payload: `StoryRead`.
    public static let storyRead = "story.read"
    /// "Add to reviews" on a word of a text: the item is introduced before the queue order. Payload:
    /// `ItemQueued`.
    public static let itemQueued = "item.queued"
}

public struct StoryRead: Codable, Sendable, Equatable {
    public var story: String
    /// Right answers to the comprehension questions.
    public var correct: Int
    public var total: Int

    public init(story: String, correct: Int, total: Int) {
        self.story = story
        self.correct = correct
        self.total = total
    }
}

public struct ItemQueued: Codable, Sendable, Equatable {
    public var item: String

    public init(item: String) {
        self.item = item
    }
}

/// What the learner did with one story.
public struct StoryRecord: Sendable, Equatable {
    public var reads = 0
    public var bestCorrect = 0
    public var total = 0
    /// Study day of the first read.
    public var firstDay: Int?
}
