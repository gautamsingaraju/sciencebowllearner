import Foundation

/// Practice mode configuration
public enum DrillMode: String, CaseIterable, Identifiable, Sendable {
    case standard = "Standard Practice"
    case weakTopicDrill = "Weak Topic Mastery"
    case revisionDrill = "Missed Questions Revision"
    case rapidFireBuzzer = "Rapid Fire (Buzzer)"
    case eliminationSim = "Elimination Simulation (Rounds 6-10)"

    public var id: String { rawValue }
    
    public var icon: String {
        switch self {
        case .standard: return "graduationcap.fill"
        case .weakTopicDrill: return "target"
        case .revisionDrill: return "arrow.counterclockwise.circle.fill"
        case .rapidFireBuzzer: return "bolt.badge.clock.fill"
        case .eliminationSim: return "trophy.fill"
        }
    }
}

/// Strategy protocol for the DrillEngine
@MainActor
public protocol DrillEngineProtocol: AnyObject {
    var currentMode: DrillMode { get set }
    func selectNextQuestion(quizEngine: QuizEngine, profile: StudentProfile) -> NSBQuestion?
}

/// Autonomous DrillEngine that selects optimal questions based on pedagogical algorithms
/// (e.g. prioritize student weak spots, match elimination difficulty, or random competition draws).
@MainActor
public final class DrillEngine: ObservableObject, DrillEngineProtocol {
    public static let shared = DrillEngine()

    @Published public var currentMode: DrillMode = .standard

    public init() {}

    public func selectNextQuestion(quizEngine: QuizEngine, profile: StudentProfile) -> NSBQuestion? {
        switch currentMode {
        case .weakTopicDrill:
            // Find topics flagged as weak in the profile
            let weakAreas = profile.weakTopics
            if let targetWeak = weakAreas.randomElement() {
                if let q = quizEngine.drawQuestion(discipline: targetWeak.discipline, subtopic: targetWeak.subtopic, tier: nil) {
                    return q
                }
            }
            // Fall back to general question if no weak areas or no match found
            return quizEngine.drawQuestion()

        case .revisionDrill:
            // Pull directly from the recorded wrongQuestionIds
            if let targetId = profile.wrongQuestionIds.randomElement() {
                if let matched = quizEngine.repository.findQuestion(byId: targetId) {
                    return matched
                }
            }
            return quizEngine.drawQuestion()

        case .eliminationSim:
            // Filter to high-stakes elimination tier rounds (Rounds 6-10 or 11-15)
            return quizEngine.drawQuestion(discipline: nil, subtopic: nil, tier: "Rd_6-10") ?? quizEngine.drawQuestion()

        case .rapidFireBuzzer, .standard:
            return quizEngine.drawQuestion()
        }
    }
}
