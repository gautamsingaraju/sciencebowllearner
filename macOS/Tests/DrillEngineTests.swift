import XCTest
@testable import ScienceBowlLearner

@MainActor
final class DrillEngineTests: XCTestCase {

    var drillEngine: DrillEngine!
    var quizEngine: QuizEngine!

    override func setUp() {
        super.setUp()
        drillEngine = DrillEngine()
        quizEngine = QuizEngine()
    }

    func testDefaultModeIsStandard() {
        XCTAssertEqual(drillEngine.currentMode, .standard)
    }

    func testDrillModeIconsExist() {
        for mode in DrillMode.allCases {
            XCTAssertFalse(mode.icon.isEmpty, "Icon missing for mode: \(mode)")
            XCTAssertFalse(mode.id.isEmpty)
        }
    }

    func testWeakTopicDrillSelectionFallsBackGracefully() {
        drillEngine.currentMode = .weakTopicDrill
        let emptyProfile = StudentProfile()
        let q = drillEngine.selectNextQuestion(quizEngine: quizEngine, profile: emptyProfile)
        XCTAssertNotNil(q, "Should fall back to draw a general question if profile has no weak topics")
    }

    func testEliminationSimulationPullsQuestion() {
        drillEngine.currentMode = .eliminationSim
        let emptyProfile = StudentProfile()
        let q = drillEngine.selectNextQuestion(quizEngine: quizEngine, profile: emptyProfile)
        XCTAssertNotNil(q)
    }

    func testWrongQuestionIdRecordedForRevision() {
        let profileManager = StudentProfileManager.shared
        profileManager.resetProfile()

        let question = NSBQuestion(
            id: 999,
            stem: "What is the speed of light in vacuum?",
            back: "3.0 x 10^8 m/s",
            format: "Short Answer",
            type: "Toss-Up",
            choices: [:]
        )

        // Record a wrong answer
        profileManager.recordAnswer(question: question, isCorrect: false)
        XCTAssertTrue(profileManager.profile.wrongQuestionIds.contains(999), "Wrong question ID must be recorded for revision")

        // Record a correct answer upon revision
        profileManager.recordAnswer(question: question, isCorrect: true)
        XCTAssertFalse(profileManager.profile.wrongQuestionIds.contains(999), "Question ID must be cleared from revision queue when mastered")
    }

    func testRevisionDrillModeSelection() {
        drillEngine.currentMode = .revisionDrill
        var profile = StudentProfile()

        // Find an actual question ID from the repository
        guard let existingQ = quizEngine.drawQuestion() else {
            XCTFail("Repository should contain questions")
            return
        }
        profile.wrongQuestionIds = [existingQ.id]

        let q = drillEngine.selectNextQuestion(quizEngine: quizEngine, profile: profile)
        XCTAssertNotNil(q)
        XCTAssertEqual(q?.id, existingQ.id, "Revision drill mode must pull the question flagged in wrongQuestionIds")
    }
}
