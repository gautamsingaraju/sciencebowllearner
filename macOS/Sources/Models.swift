import Foundation

public struct NSBQuestion: Codable, Identifiable, Sendable {
    public let id: Int
    public let stem: String
    public let front: String
    public let back: String
    public let meta: String
    public let concepts: String
    public let source_url: String
    public let discipline: String
    public let subtopic: String
    public let learning_area: String
    public let format: String
    public let type: String
    public let tier: String
    public let roi: String
    public let choices: [String: String]

    public init(
        id: Int = 1,
        stem: String,
        front: String = "",
        back: String,
        meta: String = "",
        concepts: String = "",
        source_url: String = "",
        discipline: String = "Biology",
        subtopic: String = "General Topic",
        learning_area: String = "Biology",
        format: String = "Multiple Choice",
        type: String = "Toss-Up",
        tier: String = "Rd_1-5",
        roi: String = "High",
        choices: [String: String] = [:]
    ) {
        self.id = id
        self.stem = stem
        self.front = front.isEmpty ? stem : front
        self.back = back
        self.meta = meta
        self.concepts = concepts
        self.source_url = source_url
        self.discipline = discipline
        self.subtopic = subtopic
        self.learning_area = learning_area
        self.format = format
        self.type = type
        self.tier = tier
        self.roi = roi
        self.choices = choices
    }

    /// Whether the question has an explicit non-empty canonical answer
    public var hasCanonicalAnswer: Bool {
        let trimmed = back.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed != "?" && !trimmed.lowercased().contains("not provided")
    }

    /// Creates a copy of the question with a newly generated canonical answer
    public func withGeneratedAnswer(_ generatedAnswer: String) -> NSBQuestion {
        return NSBQuestion(
            id: self.id,
            stem: self.stem,
            front: self.front,
            back: generatedAnswer,
            meta: self.meta,
            concepts: self.concepts,
            source_url: self.source_url,
            discipline: self.discipline,
            subtopic: self.subtopic,
            learning_area: self.learning_area,
            format: self.format,
            type: self.type,
            tier: self.tier,
            roi: self.roi,
            choices: self.choices
        )
    }
}

public struct SkillLevel: Codable, Sendable {
    public var level: Int = 0 // 0 to 5
    public var attempts: Int = 0
    public var correct: Int = 0
}

public struct ChatMessage: Identifiable, Sendable {
    public let id = UUID()
    public let role: Role
    public let text: String
    public let timestamp = Date()
    
    public enum Role: Sendable {
        case user
        case assistant
        case system
    }
}
