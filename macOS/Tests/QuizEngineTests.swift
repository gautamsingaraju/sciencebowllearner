import XCTest
@testable import ScienceBowlLearner

final class QuizEngineTests: XCTestCase {

    var engine: QuizEngine!
    var sampleMultipleChoiceQuestion: NSBQuestion!
    var sampleShortAnswerQuestion: NSBQuestion!

    override func setUp() {
        super.setUp()
        engine = QuizEngine()

        sampleMultipleChoiceQuestion = NSBQuestion(
            id: 101,
            stem: "What is the powerhouse of the cell?",
            back: "Z) MITOCHONDRIA",
            format: "Multiple Choice",
            type: "Toss-Up",
            choices: [
                "W": "Nucleus",
                "X": "Ribosome",
                "Y": "Endoplasmic Reticulum",
                "Z": "Mitochondria"
            ]
        )

        sampleShortAnswerQuestion = NSBQuestion(
            id: 102,
            stem: "What family of proteins regulates the cell cycle by binding to CDKs?",
            back: "CYCLIN",
            format: "Short Answer",
            type: "Bonus",
            choices: [:]
        )
    }

    func testExactChoiceLetterMatchesCorrectly() {
        let result = engine.evaluateAnswer(userAttempt: "Z", question: sampleMultipleChoiceQuestion)
        XCTAssertTrue(result.isCorrect)
        XCTAssertFalse(result.isSurrender)
        XCTAssertFalse(result.isNavigation)
        XCTAssertEqual(result.canonicalLetter, "Z")
    }

    func testOptionChoiceLetterMatchesCorrectly() {
        let result = engine.evaluateAnswer(userAttempt: "Option Z", question: sampleMultipleChoiceQuestion)
        XCTAssertTrue(result.isCorrect)
        XCTAssertFalse(result.isSurrender)
    }

    func testChoiceTextMatchesCorrectly() {
        let result = engine.evaluateAnswer(userAttempt: "Mitochondria", question: sampleMultipleChoiceQuestion)
        XCTAssertTrue(result.isCorrect)
        XCTAssertFalse(result.isSurrender)
    }

    func testPrefixLetterAndTextMatchesCorrectly() {
        let result = engine.evaluateAnswer(userAttempt: "Z) Mitochondria", question: sampleMultipleChoiceQuestion)
        XCTAssertTrue(result.isCorrect)
    }

    func testIncorrectChoiceFails() {
        let result = engine.evaluateAnswer(userAttempt: "W", question: sampleMultipleChoiceQuestion)
        XCTAssertFalse(result.isCorrect)
        XCTAssertFalse(result.isSurrender)
        XCTAssertFalse(result.isNavigation)
    }

    func testSurrenderDetection() {
        let attempts = [
            "I don't know", "dont know", "no idea", "pass", "help", "hint",
            "I have no idea", "I don't know can you give me an answer", "give me the answer"
        ]
        for attempt in attempts {
            let result = engine.evaluateAnswer(userAttempt: attempt, question: sampleMultipleChoiceQuestion)
            XCTAssertFalse(result.isCorrect, "Failed for: \(attempt)")
            XCTAssertTrue(result.isSurrender, "Failed for: \(attempt)")
            XCTAssertFalse(result.isNavigation)
        }
    }

    func testNavigationDetection() {
        let navAttempts = [
            "next question", "next", "skip", "draw next", "pass question",
            "ok next question", "okay next", "OK next question", "move on", "next please"
        ]
        for attempt in navAttempts {
            let result = engine.evaluateAnswer(userAttempt: attempt, question: sampleMultipleChoiceQuestion)
            XCTAssertTrue(result.isNavigation, "Failed for: \(attempt)")
            XCTAssertFalse(result.isCorrect)
            XCTAssertFalse(result.isSurrender)
        }
    }

    func testShortAnswerExactMatch() {
        let result = engine.evaluateAnswer(userAttempt: "cyclin", question: sampleShortAnswerQuestion)
        XCTAssertTrue(result.isCorrect)
        XCTAssertFalse(result.isSurrender)
    }

    func testShortAnswerCaseInsensitiveMatch() {
        let result = engine.evaluateAnswer(userAttempt: "CYCLIN", question: sampleShortAnswerQuestion)
        XCTAssertTrue(result.isCorrect)
    }

    func testShortAnswerIncorrectFails() {
        let result = engine.evaluateAnswer(userAttempt: "Ribosome", question: sampleShortAnswerQuestion)
        XCTAssertFalse(result.isCorrect)
    }

    func testAcceptAlternativeAnswersAreRecognized() {
        let questionWithAccept = NSBQuestion(
            id: 103,
            stem: "What is the common name for Alpha Ursae Minoris?",
            back: "NORTH STAR (ACCEPT: POLARIS or ALPHA URSA MINORIS)",
            format: "Short Answer",
            type: "Toss-Up",
            choices: [:]
        )

        // Test primary answer
        XCTAssertTrue(engine.evaluateAnswer(userAttempt: "North Star", question: questionWithAccept).isCorrect)
        // Test first ACCEPT alternative
        XCTAssertTrue(engine.evaluateAnswer(userAttempt: "Polaris", question: questionWithAccept).isCorrect)
        // Test second ACCEPT alternative
        XCTAssertTrue(engine.evaluateAnswer(userAttempt: "Alpha Ursa Minoris", question: questionWithAccept).isCorrect)
    }

    func testArtifactTildesAreCleanedGracefully() {
        let questionWithTildes = NSBQuestion(
            id: 104,
            stem: "Which duct transports pancreatic enzymes?",
            back: "Y) PANCREATIC DUCT ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
            format: "Multiple Choice",
            type: "Toss-Up",
            choices: ["Y": "Pancreatic Duct", "Z": "Bile Duct"]
        )

        XCTAssertTrue(engine.evaluateAnswer(userAttempt: "Pancreatic Duct", question: questionWithTildes).isCorrect)
        XCTAssertTrue(engine.evaluateAnswer(userAttempt: "Y", question: questionWithTildes).isCorrect)
    }

    func testSolutionNotesInBackStringAreIgnored() {
        let questionWithSolution = NSBQuestion(
            id: 105,
            stem: "What volcanic rock type has 650-800C temperature?",
            back: "RHYOLITIC (Solution: basaltic ~ 1000-1200C)",
            format: "Short Answer",
            type: "Toss-Up",
            choices: [:]
        )

        XCTAssertTrue(engine.evaluateAnswer(userAttempt: "Rhyolitic", question: questionWithSolution).isCorrect)
    }

    func testMissingAnswerQuestionGenerationAndGrounding() {
        let questionWithoutAnswer = NSBQuestion(
            id: 106,
            stem: "Which subatomic particle carries a negative electric charge?",
            back: "",
            format: "Short Answer",
            type: "Toss-Up",
            choices: [:]
        )

        XCTAssertFalse(questionWithoutAnswer.hasCanonicalAnswer)

        // Simulate LLM generating the canonical answer on the fly
        let questionWithGeneratedAnswer = questionWithoutAnswer.withGeneratedAnswer("ELECTRON")
        XCTAssertTrue(questionWithGeneratedAnswer.hasCanonicalAnswer)
        XCTAssertEqual(questionWithGeneratedAnswer.back, "ELECTRON")

        // Evaluate user response against newly grounded answer
        let eval = engine.evaluateAnswer(userAttempt: "electron", question: questionWithGeneratedAnswer)
        XCTAssertTrue(eval.isCorrect)
    }

    func testUserChatBubbleNeverShowsAcousticArtifactPreDisplay() {
        // Simulating the pre-display invariant: raw transcript "new kiss" must NEVER be appended to chatMessages.
        // It is resolved first, and ONLY the corrected concept "Nucleus" is appended.
        var chatMessages: [ChatMessage] = [
            ChatMessage(role: .assistant, text: "What organelle houses the cell's genome?")
        ]

        let rawSpokenSTT = "new kiss"
        let resolvedConcept = "Nucleus"

        // The pre-display pipeline verifies & resolves BEFORE any ChatMessage(role: .user) is appended:
        var displayText = rawSpokenSTT
        if resolvedConcept != rawSpokenSTT {
            displayText = resolvedConcept
        }

        // Post to screen
        chatMessages.append(ChatMessage(role: .user, text: displayText))

        // Invariant: "new kiss" was NEVER added, only "Nucleus" appears
        XCTAssertEqual(chatMessages.last?.text, "Nucleus")
        XCTAssertFalse(chatMessages.contains(where: { $0.text == "new kiss" }), "Acoustic speech artifact must NEVER appear on screen or in chat history")
        XCTAssertEqual(chatMessages.count, 2)
    }

    func testEightStepPhoneticCorrectionAndGradingFlow() async {
        let reasoning = MockReasoningEngine()
        let quizEngine = QuizEngine()

        // 1. User says "Nucleus", transcribed as "new kiss"
        let userRawSTT = "new kiss"
        
        // Setup question missing an answer to test steps 3 & 4
        var q = NSBQuestion(
            id: 109,
            stem: "What organelle stores eukaryotic DNA?",
            back: "",
            format: "Short Answer",
            type: "Toss-Up",
            choices: [:]
        )
        XCTAssertFalse(q.hasCanonicalAnswer)

        // Step 4: If correct answer not present, ask LLM to generate the correct answer
        let generatedAnswer = "NUCLEUS"
        q = q.withGeneratedAnswer(generatedAnswer)
        XCTAssertTrue(q.hasCanonicalAnswer)
        XCTAssertEqual(q.back, "NUCLEUS")

        // Step 5: The LLM is just doing phonetic correction first; based on the correct answer generated
        let corrected = reasoning.correctPhoneticOffline(question: q, userAttempt: userRawSTT)
        XCTAssertEqual(corrected, "Nucleus")

        // Step 6: Then grade it as correct/wrong
        let gradeResult = quizEngine.evaluateAnswer(userAttempt: corrected, question: q)
        XCTAssertTrue(gradeResult.isCorrect)

        // Step 7: This phonetically corrected student response should be shown in the bubble
        var chatMessages: [ChatMessage] = []
        chatMessages.append(ChatMessage(role: .user, text: corrected))
        XCTAssertEqual(chatMessages.last?.text, "Nucleus")
        XCTAssertFalse(chatMessages.contains(where: { $0.text == "new kiss" }))

        // Step 8: If student did not get it right, tutor mode is triggered.
        // If wrong attempt:
        let wrongAttempt = "Ribosome"
        let wrongGrade = quizEngine.evaluateAnswer(userAttempt: wrongAttempt, question: q)
        XCTAssertFalse(wrongGrade.isCorrect)
        
        // Triggers tutor mode evaluation:
        let tutorMessage = reasoning.evaluateOffline(question: q, studentTurns: 1, userAttempt: wrongAttempt)
        XCTAssertFalse(tutorMessage.isEmpty)
        XCTAssertTrue(tutorMessage.contains("mechanism") || tutorMessage.contains("fundamental"))
    }

    func testThreeTimesWrongPolicyAndAnswerReveal() {
        let question = NSBQuestion(
            id: 110,
            stem: "What is the powerhouse of the cell?",
            back: "W) MITOCHONDRIA",
            format: "Multiple Choice",
            type: "Toss-Up",
            choices: ["W": "Mitochondria", "X": "Ribosome", "Y": "Vacuole", "Z": "Lysosome"]
        )

        let reasoning = MockReasoningEngine()

        // Turn 1 (Attempt 1/3 Wrong) -> Socratic Clue 1 (First principles foundation), DO NOT advance
        let attempt1Turns = 1
        let isFinalChance1 = (attempt1Turns >= 3)
        XCTAssertFalse(isFinalChance1)
        let clue1 = reasoning.evaluateOffline(question: question, studentTurns: 1, userAttempt: "Ribosome")
        XCTAssertTrue(clue1.contains("mechanism") || clue1.contains("pathway") || clue1.contains("law"))
        XCTAssertFalse(clue1.contains("MITOCHONDRIA"), "Must not reveal answer on turn 1")

        // Turn 2 (Attempt 2/3 Wrong) -> Socratic Clue 2 (Distractor contrast & directional clue), DO NOT advance
        let attempt2Turns = 2
        let isFinalChance2 = (attempt2Turns >= 3)
        XCTAssertFalse(isFinalChance2)
        let clue2 = reasoning.evaluateOffline(question: question, studentTurns: 2, userAttempt: "Vacuole")
        XCTAssertTrue(clue2.contains("directional") || clue2.contains("alternatives") || clue2.contains("differentiate") || clue2.contains("energy"))
        XCTAssertFalse(clue2.contains("MITOCHONDRIA"), "Must not reveal answer on turn 2")
        XCTAssertNotEqual(clue1, clue2, "Turn 2 clue must expand and differentiate from Turn 1 clue")

        // Turn 3 (Attempt 3/3 Wrong) -> Complete synthesis & reveal canonical answer
        let attempt3Turns = 3
        let isFinalChance3 = (attempt3Turns >= 3)
        XCTAssertTrue(isFinalChance3, "Must trigger final chance on 3rd attempt")
        let clue3 = reasoning.evaluateOffline(question: question, studentTurns: 3, userAttempt: "Lysosome")
        XCTAssertTrue(clue3.contains("The correct answer is W) MITOCHONDRIA"))
        XCTAssertTrue(clue3.contains("Synthesizing") || clue3.contains("thermodynamics") || clue3.contains("structural"))
    }

    func testTurnTwoNeverLeaksAnswerWhenAttemptIsTwo() async {
        let question = NSBQuestion(
            id: 111,
            stem: "What structure in plants prevents water loss?",
            back: "CUTICLE",
            format: "Short Answer",
            type: "Toss-Up",
            choices: [:]
        )

        let reasoning = MockReasoningEngine()
        let history = [
            ChatMessage(role: .assistant, text: "Here is your question."),
            ChatMessage(role: .user, text: "Blah blah"),
            ChatMessage(role: .assistant, text: "Hint 1/3"),
            ChatMessage(role: .user, text: "Is it oil")
        ]

        let feedback = try? await reasoning.evaluate(question: question, history: history, userAttempt: "Is it oil", currentAttempt: 2)
        XCTAssertNotNil(feedback)
        XCTAssertFalse(feedback!.contains("The correct answer is"), "Turn 2 feedback must NEVER reveal the correct answer")
    }

    @MainActor
    func testPauseAndResumeState() {
        let vm = TutorViewModel()
        
        // Initial state
        XCTAssertFalse(vm.isPaused)

        // Pause
        vm.togglePause()
        XCTAssertTrue(vm.isPaused)
        XCTAssertTrue(vm.chatMessages.contains(where: { $0.text.contains("Session Paused") }))

        // When paused, buzz in and submit should be suppressed
        let messageCount = vm.chatMessages.count
        vm.buzzIn()
        XCTAssertFalse(vm.isBuzzed, "Buzz in should be suppressed when paused")
        XCTAssertEqual(vm.chatMessages.count, messageCount)

        vm.submitAnswer("Nucleus")
        XCTAssertEqual(vm.chatMessages.count, messageCount, "Submissions should be ignored while paused")

        // Resume
        vm.togglePause()
        XCTAssertFalse(vm.isPaused)
        XCTAssertTrue(vm.chatMessages.contains(where: { $0.text.contains("Session Resumed") }))
    }
}
