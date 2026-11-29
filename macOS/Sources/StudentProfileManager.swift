import Foundation

/// Represents topic-level mastery statistics for a student
public struct TopicMastery: Codable, Identifiable, Sendable {
    public var id: String { "\(discipline)::\(subtopic)" }
    public let discipline: String
    public let subtopic: String
    public var attempts: Int = 0
    public var correct: Int = 0
    public var wrong: Int = 0
    public var hintsUsed: Int = 0
    public var lastAttemptDate: Date = Date()
    public var masteryLevel: Int = 0 // 0 to 5 based on Jane Street rubric

    public var accuracyPercentage: Double {
        guard attempts > 0 else { return 0.0 }
        return (Double(correct) / Double(attempts)) * 100.0
    }

    public var isWeakArea: Bool {
        return attempts >= 2 && accuracyPercentage < 60.0
    }

    public var isStrongArea: Bool {
        return attempts >= 3 && accuracyPercentage >= 80.0
    }
}

/// Comprehensive student profile tracking overall performance, weakness matrix, and strengths
public struct StudentProfile: Codable, Sendable {
    public var studentName: String = "Student Competitor"
    public var totalQuestionsAttempted: Int = 0
    public var totalCorrect: Int = 0
    public var totalWrong: Int = 0
    public var streakCurrent: Int = 0
    public var streakBest: Int = 0
    public var topicStats: [String: TopicMastery] = [:] // Key: "Discipline::Subtopic"
    public var wrongQuestionIds: [Int] = [] // Lightweight list of question IDs flagged for revision / spaced repetition

    public var overallAccuracy: Double {
        guard totalQuestionsAttempted > 0 else { return 0.0 }
        return (Double(totalCorrect) / Double(totalQuestionsAttempted)) * 100.0
    }

    public var weakTopics: [TopicMastery] {
        return topicStats.values.filter { $0.isWeakArea }.sorted { $0.accuracyPercentage < $1.accuracyPercentage }
    }

    public var strongTopics: [TopicMastery] {
        return topicStats.values.filter { $0.isStrongArea }.sorted { $0.accuracyPercentage > $1.accuracyPercentage }
    }
}

/// Persistent manager for student learning profiles
@MainActor
public final class StudentProfileManager: ObservableObject {
    public static let shared = StudentProfileManager()

    @Published public private(set) var profile: StudentProfile = StudentProfile()

    private let profileFileURL: URL

    private init() {
        let profileDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".sciencebowllearner")
        try? FileManager.default.createDirectory(at: profileDir, withIntermediateDirectories: true)
        self.profileFileURL = profileDir.appendingPathComponent("student_profile.json")
        loadProfile()
    }

    private func loadProfile() {
        if FileManager.default.fileExists(atPath: profileFileURL.path),
           let data = try? Data(contentsOf: profileFileURL),
           let loaded = try? JSONDecoder().decode(StudentProfile.self, from: data) {
            self.profile = loaded
            AppLogger.shared.log(.info, category: "Profile", "Loaded student profile: \(profile.totalQuestionsAttempted) attempts recorded.")
        } else {
            self.profile = StudentProfile()
            saveProfile()
        }
    }

    public func saveProfile() {
        do {
            let data = try JSONEncoder().encode(profile)
            try data.write(to: profileFileURL, options: .atomic)
        } catch {
            AppLogger.shared.log(.error, category: "Profile", "Failed to save profile: \(error.localizedDescription)")
        }
    }

    /// Records an outcome for a question
    public func recordAnswer(question: NSBQuestion, isCorrect: Bool, hintsUsed: Int = 0) {
        profile.totalQuestionsAttempted += 1
        let key = "\(question.discipline)::\(question.subtopic)"
        var stat = profile.topicStats[key] ?? TopicMastery(discipline: question.discipline, subtopic: question.subtopic)

        stat.attempts += 1
        stat.hintsUsed += hintsUsed
        stat.lastAttemptDate = Date()

        if isCorrect {
            profile.totalCorrect += 1
            profile.streakCurrent += 1
            if profile.streakCurrent > profile.streakBest {
                profile.streakBest = profile.streakCurrent
            }
            stat.correct += 1
            if stat.masteryLevel < 5 {
                stat.masteryLevel += 1
            }
            // If answered correctly on revision, optionally remove or deprioritize from wrongQuestionIds
            profile.wrongQuestionIds.removeAll(where: { $0 == question.id })
        } else {
            profile.totalWrong += 1
            profile.streakCurrent = 0
            stat.wrong += 1
            if stat.masteryLevel > 0 {
                stat.masteryLevel -= 1
            }
            // Record ID for future revision review (avoid duplicates)
            if !profile.wrongQuestionIds.contains(question.id) {
                profile.wrongQuestionIds.append(question.id)
            }
        }

        profile.topicStats[key] = stat
        saveProfile()

        AppLogger.shared.log(
            .socratic,
            category: "Profile",
            "Recorded \(isCorrect ? "CORRECT" : "WRONG") for [\(key)]. Accuracy: \(String(format: "%.1f", stat.accuracyPercentage))%, Level: \(stat.masteryLevel)/5"
        )
    }

    public func resetProfile() {
        profile = StudentProfile()
        saveProfile()
    }
}
