import Foundation
import Combine

/// Defines standard Science Bowl competition points and drill scoring rules
public struct ScoreRuleConfig: Sendable {
    public let tossUpPoints: Int = 4
    public let bonusPoints: Int = 10
    public let penaltyPoints: Int = -4 // Buzzing before completion and answering incorrectly
    public let streakBonusThreshold: Int = 3
    public let streakMultiplier: Double = 1.5

    public init() {}
}

/// Snapshot of the live score and match session stats
public struct ScoreSnapshot: Sendable {
    public let sessionScore: Int
    public let questionsAttempted: Int
    public let questionsCorrect: Int
    public let questionsWrong: Int
    public let currentStreak: Int
    public let bestStreak: Int
    public let accuracy: Double

    public init(
        sessionScore: Int = 0,
        questionsAttempted: Int = 0,
        questionsCorrect: Int = 0,
        questionsWrong: Int = 0,
        currentStreak: Int = 0,
        bestStreak: Int = 0
    ) {
        self.sessionScore = sessionScore
        self.questionsAttempted = questionsAttempted
        self.questionsCorrect = questionsCorrect
        self.questionsWrong = questionsWrong
        self.currentStreak = currentStreak
        self.bestStreak = bestStreak
        self.accuracy = questionsAttempted > 0 ? (Double(questionsCorrect) / Double(questionsAttempted)) * 100.0 : 0.0
    }
}

/// Protocol defining the scoring engine
@MainActor
public protocol ScoreEngineProtocol: AnyObject {
    var snapshot: ScoreSnapshot { get }
    var scoreChangedPublisher: Published<ScoreSnapshot>.Publisher { get }

    func recordOutcome(isCorrect: Bool, isBuzzedEarly: Bool, hintsUsed: Int)
    func resetSessionScore()
    func clearAllHistory()
}

/// Standalone ScoreEngine that manages session score, streaks, buzzer penalties,
/// and synchronizes with the persistent student profile.
@MainActor
public final class ScoreEngine: ObservableObject, ScoreEngineProtocol {
    public static let shared = ScoreEngine()

    @Published public private(set) var snapshot: ScoreSnapshot = ScoreSnapshot()
    public var scoreChangedPublisher: Published<ScoreSnapshot>.Publisher { $snapshot }

    private let config: ScoreRuleConfig
    private let profileManager: StudentProfileManager

    public init(
        config: ScoreRuleConfig = ScoreRuleConfig(),
        profileManager: StudentProfileManager = StudentProfileManager.shared
    ) {
        self.config = config
        self.profileManager = profileManager
        syncFromProfile()
    }

    private func syncFromProfile() {
        let p = profileManager.profile
        snapshot = ScoreSnapshot(
            sessionScore: p.totalCorrect * config.tossUpPoints,
            questionsAttempted: p.totalQuestionsAttempted,
            questionsCorrect: p.totalCorrect,
            questionsWrong: p.totalWrong,
            currentStreak: p.streakCurrent,
            bestStreak: p.streakBest
        )
    }

    /// Evaluates scoring based on correct/wrong, early buzzer, and hints
    public func recordOutcome(isCorrect: Bool, isBuzzedEarly: Bool = false, hintsUsed: Int = 0) {
        var newScore = snapshot.sessionScore
        let newAttempted = snapshot.questionsAttempted + 1
        var newCorrect = snapshot.questionsCorrect
        var newWrong = snapshot.questionsWrong
        var newStreak = snapshot.currentStreak
        var newBest = snapshot.bestStreak

        if isCorrect {
            newCorrect += 1
            newStreak += 1
            if newStreak > newBest { newBest = newStreak }

            var points = config.tossUpPoints
            if newStreak >= config.streakBonusThreshold {
                points = Int(Double(points) * config.streakMultiplier)
            }
            newScore += points
        } else {
            newWrong += 1
            newStreak = 0
            if isBuzzedEarly {
                newScore = max(0, newScore + config.penaltyPoints) // Science Bowl -4 interrupt penalty
            }
        }

        snapshot = ScoreSnapshot(
            sessionScore: newScore,
            questionsAttempted: newAttempted,
            questionsCorrect: newCorrect,
            questionsWrong: newWrong,
            currentStreak: newStreak,
            bestStreak: newBest
        )
    }

    /// Resets the active session score to zero while keeping long-term profile intact
    public func resetSessionScore() {
        snapshot = ScoreSnapshot(
            sessionScore: 0,
            questionsAttempted: 0,
            questionsCorrect: 0,
            questionsWrong: 0,
            currentStreak: 0,
            bestStreak: snapshot.bestStreak
        )
    }

    /// Clears both session score and persistent historical profile
    public func clearAllHistory() {
        profileManager.resetProfile()
        resetSessionScore()
    }
}
