import XCTest
@testable import ScienceBowlLearner

@MainActor
final class SpeechAndPromptTests: XCTestCase {

    var voiceInput: VoiceInputManager!

    override func setUp() {
        super.setUp()
        voiceInput = VoiceInputManager.shared
    }

    func testPhoneticCorrectionMapsZVariants() {
        let zVariants = ["c", "see", "sea", "c.", "option c", "zee", "zed", "C", "See"]
        for v in zVariants {
            let corrected = voiceInput.applyPhoneticCorrection(v)
            XCTAssertEqual(corrected, "Z", "Failed mapping for: \(v)")
        }
    }

    func testPhoneticCorrectionMapsWVariants() {
        let wVariants = ["double u", "double you", "dub", "w.", "option double you", "Wait"]
        for v in wVariants {
            let corrected = voiceInput.applyPhoneticCorrection(v)
            XCTAssertEqual(corrected, "W", "Failed mapping for: \(v)")
        }
    }

    func testPhoneticCorrectionMapsXVariants() {
        let xVariants = ["ex", "eggs", "x.", "axe", "act", "option ex"]
        for v in xVariants {
            let corrected = voiceInput.applyPhoneticCorrection(v)
            XCTAssertEqual(corrected, "X", "Failed mapping for: \(v)")
        }
    }

    func testPhoneticCorrectionMapsYVariants() {
        let yVariants = ["why", "y.", "wire", "wide", "option why"]
        for v in yVariants {
            let corrected = voiceInput.applyPhoneticCorrection(v)
            XCTAssertEqual(corrected, "Y", "Failed mapping for: \(v)")
        }
    }

    func testPhoneticCorrectionMapsNavigationCommands() {
        let navVariants = ["next", "next one", "skip"]
        for v in navVariants {
            let corrected = voiceInput.applyPhoneticCorrection(v)
            XCTAssertEqual(corrected, "Next question", "Failed mapping for: \(v)")
        }
    }

    func testSocraticPromptInstructsLLMPhoneticSTTResolution() {
        let q = NSBQuestion(
            id: 202,
            stem: "What organelle houses chromosomes in eukaryotes?",
            back: "W) NUCLEUS",
            format: "Multiple Choice",
            type: "Toss-Up",
            choices: ["W": "Nucleus", "X": "Ribosome", "Y": "Golgi", "Z": "Lysosome"]
        )
        let prompt = SocraticPromptContract.buildSystemPrompt(question: q, studentTurns: 1)
        XCTAssertTrue(prompt.contains("CONTROL SIGNALS & INTENT CONSTRAINTS"))
        XCTAssertTrue(prompt.contains("SURRENDER / HELP"))
        XCTAssertTrue(prompt.contains("new kiss"))
    }

    func testSocraticPromptForbidsMarkdownAndEnforcesRole() {
        let q = NSBQuestion(
            id: 201,
            stem: "What enzyme catalyzes ATP synthesis?",
            back: "W) ATP SYNTHASE",
            format: "Multiple Choice",
            type: "Toss-Up",
            choices: ["W": "ATP Synthase", "X": "Helicase", "Y": "Polymerase", "Z": "Ligase"]
        )

        let prompt = SocraticPromptContract.buildSystemPrompt(question: q, studentTurns: 1)
        XCTAssertTrue(prompt.contains("NO markdown"), "Prompt must instruct plain text output")
        XCTAssertTrue(prompt.contains("CRITICAL ROLE ENFORCEMENT"), "Prompt must enforce tutor coaching role")
        XCTAssertTrue(prompt.contains("I DON'T KNOW"), "Prompt must contain explicit surrender instructions")
        XCTAssertTrue(prompt.contains("Current Turn: 1"))

        let promptTurn3 = SocraticPromptContract.buildSystemPrompt(question: q, studentTurns: 3)
        XCTAssertTrue(promptTurn3.contains("PROGRESSIVE HINT") || promptTurn3.contains("TURN 3"))
        XCTAssertTrue(promptTurn3.contains("Current Turn: 3"))
    }
}
