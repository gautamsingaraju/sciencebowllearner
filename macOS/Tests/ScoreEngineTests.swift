import XCTest
@testable import ScienceBowlLearner

@MainActor
final class ScoreEngineTests: XCTestCase {

    var engine: ScoreEngine!

    override func setUp() {
        super.setUp()
        engine = ScoreEngine()
        engine.resetSessionScore()
    }

    func testInitialStateIsZero() {
        let snap = engine.snapshot
        XCTAssertEqual(snap.sessionScore, 0)
        XCTAssertEqual(snap.questionsAttempted, 0)
        XCTAssertEqual(snap.questionsCorrect, 0)
        XCTAssertEqual(snap.questionsWrong, 0)
        XCTAssertEqual(snap.currentStreak, 0)
    }

    func testCorrectAnswerAwardsFourPoints() {
        engine.recordOutcome(isCorrect: true, isBuzzedEarly: false, hintsUsed: 0)
        XCTAssertEqual(engine.snapshot.sessionScore, 4)
        XCTAssertEqual(engine.snapshot.questionsAttempted, 1)
        XCTAssertEqual(engine.snapshot.questionsCorrect, 1)
        XCTAssertEqual(engine.snapshot.questionsWrong, 0)
        XCTAssertEqual(engine.snapshot.currentStreak, 1)
    }

    func testStreakMultiplierKicksInAtThree() {
        // Correct 1: +4 (Total: 4)
        engine.recordOutcome(isCorrect: true)
        // Correct 2: +4 (Total: 8)
        engine.recordOutcome(isCorrect: true)
        // Correct 3: Streak=3 >= 3 threshold -> 4 * 1.5 = +6 (Total: 14)
        engine.recordOutcome(isCorrect: true)

        XCTAssertEqual(engine.snapshot.currentStreak, 3)
        XCTAssertEqual(engine.snapshot.bestStreak, 3)
        XCTAssertEqual(engine.snapshot.sessionScore, 14)
    }

    func testWrongAnswerResetsStreak() {
        engine.recordOutcome(isCorrect: true)
        engine.recordOutcome(isCorrect: true)
        XCTAssertEqual(engine.snapshot.currentStreak, 2)

        engine.recordOutcome(isCorrect: false)
        XCTAssertEqual(engine.snapshot.currentStreak, 0)
        XCTAssertEqual(engine.snapshot.bestStreak, 2)
        XCTAssertEqual(engine.snapshot.questionsWrong, 1)
    }

    func testEarlyBuzzPenaltyDeductsFourPoints() {
        // Gain 8 points
        engine.recordOutcome(isCorrect: true)
        engine.recordOutcome(isCorrect: true)
        XCTAssertEqual(engine.snapshot.sessionScore, 8)

        // Buzz early and get wrong: penalty -4
        engine.recordOutcome(isCorrect: false, isBuzzedEarly: true)
        XCTAssertEqual(engine.snapshot.sessionScore, 4)
    }

    func testSessionResetClearsActiveStats() {
        engine.recordOutcome(isCorrect: true)
        engine.recordOutcome(isCorrect: true)
        XCTAssertGreaterThan(engine.snapshot.sessionScore, 0)

        engine.resetSessionScore()
        XCTAssertEqual(engine.snapshot.sessionScore, 0)
        XCTAssertEqual(engine.snapshot.questionsAttempted, 0)
        XCTAssertEqual(engine.snapshot.questionsCorrect, 0)
        XCTAssertEqual(engine.snapshot.currentStreak, 0)
    }
}
