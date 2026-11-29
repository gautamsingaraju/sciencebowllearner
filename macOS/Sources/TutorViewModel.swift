import SwiftUI

@MainActor
public final class TutorViewModel: ObservableObject {
    @Published public var selectedDiscipline: String = ""
    @Published public var selectedSubtopic: String = ""
    @Published public var selectedTier: String = ""
    
    @Published public var currentQuestion: NSBQuestion?
    @Published public var chatMessages: [ChatMessage] = []
    @Published public var currentInput: String = ""
    @Published public var isGenerating: Bool = false
    @Published public var autoReadAloud: Bool = true
    @Published public var isBuzzed: Bool = false
    @Published public var autoListenAfterReading: Bool = true
    @Published public var currentQuestionAttempts: Int = 0
    @Published public var isPaused: Bool = false
    @Published public var drillMode: DrillMode = .standard {
        didSet {
            drillEngine.currentMode = drillMode
        }
    }
    
    // Extracted Engine Protocols and Services
    public let quizEngine: QuizEngine
    public let scoreEngine: ScoreEngine
    public let drillEngine: DrillEngine
    public let speech: SpeechManager
    public let voice: VoiceInputManager
    public let llmManager: LocalLLMManager
    public var reasoningEngine: ReasoningEngineProtocol

    public init(
        quizEngine: QuizEngine = QuizEngine(),
        scoreEngine: ScoreEngine = ScoreEngine.shared,
        drillEngine: DrillEngine = DrillEngine.shared,
        speech: SpeechManager = SpeechManager.shared,
        voice: VoiceInputManager = VoiceInputManager.shared,
        llmManager: LocalLLMManager = LocalLLMManager.shared,
        reasoningEngine: ReasoningEngineProtocol = InternalManagedReasoningEngine()
    ) {
        self.quizEngine = quizEngine
        self.scoreEngine = scoreEngine
        self.drillEngine = drillEngine
        self.speech = speech
        self.voice = voice
        self.llmManager = llmManager
        self.reasoningEngine = reasoningEngine

        if let firstDisc = quizEngine.repository.disciplines.first {
            selectedDiscipline = firstDisc
        }
        drawNewQuestion()
    }

    public func drawNewQuestion() {
        isBuzzed = false
        currentQuestionAttempts = 0
        voice.stopRecordingWithoutSubmit()

        let p = StudentProfileManager.shared.profile
        var nextQ: NSBQuestion? = nil

        if drillEngine.currentMode != .standard {
            nextQ = drillEngine.selectNextQuestion(quizEngine: quizEngine, profile: p)
        } else {
            nextQ = quizEngine.drawQuestion(
                discipline: selectedDiscipline.isEmpty ? nil : selectedDiscipline,
                subtopic: selectedSubtopic.isEmpty ? nil : selectedSubtopic,
                tier: selectedTier.isEmpty ? nil : selectedTier
            )
        }

        if let q = nextQ {
            currentQuestion = q
            chatMessages = [
                ChatMessage(role: .assistant, text: "Here is your question in \(q.discipline) (\(q.subtopic)). State your answer or reasoning!")
            ]
            if autoReadAloud {
                speech.speak(text: q.spokenText) { [weak self] in
                    guard let self = self, self.autoListenAfterReading else { return }
                    self.voice.startAutoListening { spokenAnswer in
                        self.submitAnswer(spokenAnswer)
                    }
                }
            }
        }
    }

    public func buzzIn() {
        guard !isPaused, !isBuzzed else { return }
        isBuzzed = true
        speech.stop()
        chatMessages.append(ChatMessage(role: .system, text: "⚡ BUZZ IN! Recognition given. State your answer."))
        
        voice.startAutoListening { [weak self] spokenAnswer in
            self?.submitAnswer(spokenAnswer)
        }
    }

    public func togglePause() {
        isPaused.toggle()
        if isPaused {
            // Pause action: Halt speech synthesis, stop voice recognizer, record notice in chat
            speech.stop()
            voice.stopRecordingWithoutSubmit()
            chatMessages.append(ChatMessage(role: .system, text: "⏸️ Session Paused. Click Resume to continue."))
            AppLogger.shared.log(.socratic, category: "Tutor", "Quiz session paused by user.")
        } else {
            // Resume action: Announce session resumption and re-read stem if autoReadAloud is enabled
            chatMessages.append(ChatMessage(role: .system, text: "▶️ Session Resumed."))
            AppLogger.shared.log(.socratic, category: "Tutor", "Quiz session resumed by user.")
            if let q = currentQuestion, autoReadAloud {
                speech.speak(text: q.spokenText) { [weak self] in
                    guard let self = self, self.autoListenAfterReading, !self.isPaused else { return }
                    self.voice.startAutoListening { spokenAnswer in
                        self.submitAnswer(spokenAnswer)
                    }
                }
            }
        }
    }

    public func submitAnswer(_ answer: String) {
        guard !isPaused, let q = currentQuestion, !answer.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        
        voice.stopRecordingWithoutSubmit()
        let eval = quizEngine.evaluateAnswer(userAttempt: answer, question: q)

        // 1. Navigation Intercept ("Next question", "Skip", etc.)
        if eval.isNavigation || eval.controlSignal == .nextQuestion {
            chatMessages.append(ChatMessage(role: .user, text: "Next question"))
            speech.stop()
            chatMessages.append(ChatMessage(role: .assistant, text: "Moving to the next question!"))
            if autoReadAloud {
                speech.speak(text: "Moving to the next question.") { [weak self] in
                    self?.drawNewQuestion()
                }
            } else {
                drawNewQuestion()
            }
            return
        }

        // 2. Repeat Question Control Signal ("Repeat", "Read again", etc.)
        if eval.controlSignal == .repeatQuestion {
            chatMessages.append(ChatMessage(role: .user, text: "Repeat question"))
            speech.stop()
            if autoReadAloud {
                speech.speak(text: q.spokenText) { [weak self] in
                    self?.voice.markSubmissionComplete()
                }
            }
            return
        }

        currentInput = ""
        isGenerating = true
        currentQuestionAttempts += 1
        let attemptNumber = currentQuestionAttempts

        Task { [weak self] in
            guard let self = self else { return }
            var activeQuestion = q

            // Steps 3 & 4: Check if correct answer is present.
            // If not present, ask LLM to generate the correct answer first.
            if !activeQuestion.hasCanonicalAnswer {
                AppLogger.shared.log(.socratic, category: "Tutor", "Question ID #\(activeQuestion.id) lacks canonical answer. Generating answer via LLM before evaluation...")
                if let generated = try? await reasoningEngine.generateAnswerForQuestion(question: activeQuestion), !generated.isEmpty {
                    activeQuestion = activeQuestion.withGeneratedAnswer(generated)
                    self.currentQuestion = activeQuestion
                    AppLogger.shared.log(.socratic, category: "Tutor", "Generated canonical answer: '\(generated)'. Re-evaluating student response against generated target.")
                }
            }

            // Step 5: The LLM is just doing phonetic correction first; based on the correct answer generated.
            var phoneticallyCorrectedAttempt = eval.cleanedUserAnswer
            if !eval.isSurrender {
                if let corrected = try? await reasoningEngine.correctPhoneticTranscript(question: activeQuestion, userAttempt: eval.cleanedUserAnswer) {
                    let trimmed = corrected.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        phoneticallyCorrectedAttempt = trimmed
                        AppLogger.shared.log(.socratic, category: "Tutor", "Step 5 Phonetic Disambiguation: '\(eval.cleanedUserAnswer)' -> '\(phoneticallyCorrectedAttempt)'")
                    }
                }
            }

            // Step 6: Direct grading against canonical answer and choices.
            let gradedEval = quizEngine.evaluateAnswer(userAttempt: phoneticallyCorrectedAttempt, question: activeQuestion)
            let verifiedCorrect = gradedEval.isCorrect

            // Step 7: The cleaned intended student response is shown in the user bubble.
            // Ensure no meta-critique or internal reasoning text leaks into the user's bubble.
            var displayBubbleText = phoneticallyCorrectedAttempt
            if displayBubbleText.lowercased().contains("student's response") || displayBubbleText.lowercased().contains("phonetic") {
                displayBubbleText = activeQuestion.choices.first(where: {
                    displayBubbleText.localizedCaseInsensitiveContains($0.key) || displayBubbleText.localizedCaseInsensitiveContains($0.value)
                }).map { "\($0.key)) \($0.value)" } ?? activeQuestion.back
            }

            await MainActor.run {
                self.chatMessages.append(ChatMessage(role: .user, text: displayBubbleText))
            }

            let hintsUsed = chatMessages.filter { $0.role == .assistant }.count
            StudentProfileManager.shared.recordAnswer(question: activeQuestion, isCorrect: verifiedCorrect, hintsUsed: hintsUsed)
            scoreEngine.recordOutcome(isCorrect: verifiedCorrect, isBuzzedEarly: isBuzzed, hintsUsed: hintsUsed)

            AppLogger.shared.log(
                .socratic,
                category: "Tutor",
                "Evaluated attempt #\(attemptNumber) correctness: \(verifiedCorrect ? "CORRECT" : (eval.isSurrender ? "SURRENDER" : "WRONG")) for '\(phoneticallyCorrectedAttempt)' (Canonical: '\(activeQuestion.back)')"
            )

            // Step 8: If the student did not get it right, then you can go into the tutor mode.
            let isFinalChance = (attemptNumber >= 3)
            let shouldAdvance = verifiedCorrect || isFinalChance

            do {
                var response: String
                if verifiedCorrect {
                    response = "Correct! \(phoneticallyCorrectedAttempt) is spot on."
                } else if eval.isSurrender {
                    if isFinalChance {
                        response = "No problem! The correct answer is \(activeQuestion.back). In \(activeQuestion.subtopic), this mechanism is fundamental—let's tackle the next question!"
                    } else if attemptNumber == 1 {
                        response = "(Hint 1/3 - Foundation): Focus on the core mechanism in \(activeQuestion.subtopic)—what fundamental law or cellular structure governs this behavior?"
                    } else {
                        // Turn 2 hint expanding on comparative differences
                        let otherChoices = activeQuestion.choices.filter { !$0.value.lowercased().contains(activeQuestion.back.lowercased()) && !$0.key.lowercased().contains(activeQuestion.back.lowercased()) }
                        let contrastText = otherChoices.values.first.map { " Unlike \($0), this process specifically requires distinct conditions." } ?? ""
                        response = "(Hint 2/3 - Distractor Elimination): Notice how this system regulates energy and direction.\(contrastText) Which choice aligns with that role?"
                    }
                } else {
                    // Enter Socratic tutor mode with history and exact attempt number
                    let tutorResponse = try await reasoningEngine.evaluate(question: activeQuestion, history: chatMessages, userAttempt: phoneticallyCorrectedAttempt, currentAttempt: attemptNumber)
                    if isFinalChance {
                        response = "Incorrect (3/3). You've reached 3 attempts for this question. The correct answer is \(activeQuestion.back). Let's review and move to the next challenge!"
                    } else {
                        var cleanTutor = tutorResponse
                            .replacingOccurrences(of: "(?i)^(correct!?|incorrect\\.?|wrong\\.?|not quite\\.?)\\s*", with: "", options: .regularExpression)
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        // Defensive guard: never reveal answer in Hint 1 or 2
                        cleanTutor = cleanTutor.replacingOccurrences(of: "(?i)the correct answer is[^.]*\\.", with: "", options: .regularExpression)
                            .replacingOccurrences(of: "(?i)the answer is[^.]*\\.", with: "", options: .regularExpression)
                            .trimmingCharacters(in: .whitespacesAndNewlines)

                        let hintLabel = attemptNumber == 1 ? "Hint 1/3 - First Principles" : "Hint 2/3 - Distractor Contrast"
                        response = "Not quite (\(hintLabel)). " + (cleanTutor.isEmpty ? "Consider how the governing principles in \(activeQuestion.subtopic) rule out other choices." : cleanTutor)
                    }
                }

                chatMessages.append(ChatMessage(role: .assistant, text: response))

                if autoReadAloud {
                    speech.speak(text: response) { [weak self] in
                        guard let self = self else { return }
                        if shouldAdvance {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                                self.drawNewQuestion()
                            }
                        } else {
                            self.voice.markSubmissionComplete()
                        }
                    }
                } else {
                    if shouldAdvance {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                            self.drawNewQuestion()
                        }
                    } else {
                        self.voice.markSubmissionComplete()
                    }
                }
            } catch {
                AppLogger.shared.log(.error, category: "LLM", "LLM evaluation error: \(error.localizedDescription)")
                let shouldAdvance = eval.isCorrect || isFinalChance
                let fallback: String
                if eval.isCorrect {
                    fallback = "Correct! That directly matches the expected answer for \(q.discipline)."
                } else if eval.isSurrender {
                    if isFinalChance {
                        fallback = "No problem. The expected answer is \(q.back). Moving to the next question!"
                    } else {
                        fallback = "(Hint \(attemptNumber)/3): Think about the basic mechanism in \(q.subtopic)—what fundamental law governs this behavior?"
                    }
                } else {
                    if isFinalChance {
                        fallback = "Incorrect. That was your 3rd attempt. The expected answer is \(q.back). Moving to the next question!"
                    } else {
                        fallback = "Incorrect (Attempt \(attemptNumber)/3). Notice the key mechanism here in \(q.subtopic)—what fundamental principle governs this?"
                    }
                }

                chatMessages.append(ChatMessage(role: .assistant, text: fallback))
                if autoReadAloud {
                    speech.speak(text: fallback) { [weak self] in
                        guard let self = self else { return }
                        if shouldAdvance {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                                self.drawNewQuestion()
                            }
                        } else {
                            self.voice.markSubmissionComplete()
                        }
                    }
                } else {
                    if shouldAdvance {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                            self.drawNewQuestion()
                        }
                    } else {
                        self.voice.markSubmissionComplete()
                    }
                }
            }
            isGenerating = false
        }
    }
}
