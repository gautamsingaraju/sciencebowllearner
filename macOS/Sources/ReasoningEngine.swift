import Foundation

/// Strategy Pattern for reasoning LLMs
public protocol ReasoningEngineProtocol: Sendable {
    func evaluate(
        question: NSBQuestion,
        history: [ChatMessage],
        userAttempt: String,
        currentAttempt: Int?
    ) async throws -> String

    func generateAnswerForQuestion(
        question: NSBQuestion
    ) async throws -> String

    func correctPhoneticTranscript(
        question: NSBQuestion,
        userAttempt: String
    ) async throws -> String
}

extension ReasoningEngineProtocol {
    public func evaluate(question: NSBQuestion, history: [ChatMessage], userAttempt: String) async throws -> String {
        return try await evaluate(question: question, history: history, userAttempt: userAttempt, currentAttempt: nil)
    }
}

/// Socratic Reasoning Engine backed directly by our internal LocalLLMManager.
/// Strictly enforces the Jane Street Socratic Prompt Contract across all models.
public final class InternalManagedReasoningEngine: ReasoningEngineProtocol, @unchecked Sendable {
    public init() {}

    public func evaluate(question: NSBQuestion, history: [ChatMessage], userAttempt: String, currentAttempt: Int? = nil) async throws -> String {
        // Use explicitly tracked attempt number if provided; otherwise count previous user turns excluding this attempt
        let studentTurns = currentAttempt ?? (history.filter { $0.role == .user && $0.text != userAttempt }.count + 1)
        let systemPrompt = SocraticPromptContract.buildSystemPrompt(question: question, studentTurns: studentTurns)

        let manager = await LocalLLMManager.shared
        if await manager.isRunning {
            var result = try await manager.generateCompletion(systemPrompt: systemPrompt, history: history, userAttempt: userAttempt)
            // Safety guard: if not Turn 3, strictly strip any accidental canonical answer leak from LLM output
            if studentTurns < 3 && !question.back.isEmpty {
                result = result.replacingOccurrences(of: "(?i)the correct answer is[^.]*\\.", with: "", options: .regularExpression)
                    .replacingOccurrences(of: "(?i)the answer is[^.]*\\.", with: "", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return result
        }

        // Adaptive offline fallback when local LLM server is not active
        return MockReasoningEngine().evaluateOffline(question: question, studentTurns: studentTurns, userAttempt: userAttempt)
    }

    /// Generates a concise, canonical Science Bowl answer when a question lacks one
    public func generateAnswerForQuestion(question: NSBQuestion) async throws -> String {
        let choicesStr = question.choices.isEmpty ? "None (Short Answer)" : question.choices.map { "\($0.key)) \($0.value)" }.joined(separator: "\n")
        var prompt = ""
        if let template = SocraticPromptContract.loadPromptTemplate(named: "canonical_answer_generation.txt") {
            prompt = template
                .replacingOccurrences(of: "{{STEM}}", with: question.stem)
                .replacingOccurrences(of: "{{FORMAT}}", with: question.format)
                .replacingOccurrences(of: "{{CHOICES}}", with: choicesStr)
                .replacingOccurrences(of: "{{DISCIPLINE}}", with: question.discipline)
                .replacingOccurrences(of: "{{SUBTOPIC}}", with: question.subtopic)
        } else {
            prompt = """
            You are an official National Science Bowl competition moderator.
            Provide ONLY the concise, definitive canonical answer for this competition question.
            Stem: \(question.stem)
            Format: \(question.format)
            Choices:
            \(choicesStr)
            Discipline: \(question.discipline) • Subtopic: \(question.subtopic)

            RULES:
            - If Multiple Choice, output the exact letter followed by the option (e.g. "W) MITOCHONDRIA").
            - If Short Answer, output the exact term, value, or scientific name (e.g. "HYDROGEN BONDING" or "3/16").
            - Output the answer ONLY. Zero commentary, zero reasoning, zero extra words.

            EXAMPLES:
            Example 1 (Multiple Choice):
            Stem: Which of the following organelles is known as the powerhouse of the cell?
            Format: Multiple Choice
            Choices:
            W) Mitochondria
            X) Ribosome
            Y) Endoplasmic Reticulum
            Z) Golgi Apparatus
            Answer: W) Mitochondria

            Example 2 (Short Answer):
            Stem: What type of intermolecular force is primarily responsible for the high boiling point of water?
            Format: Short Answer
            Choices:
            None (Short Answer)
            Answer: Hydrogen bonding
            """
        }

        let manager = await LocalLLMManager.shared
        if await manager.isRunning {
            let result = try await manager.generateCompletion(systemPrompt: prompt, history: [], userAttempt: "Please provide the canonical answer.")
            return result.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        return MockReasoningEngine().fallbackGeneratedAnswer(for: question)
    }

    /// Step 5: Silent STT Acoustic Error Correction.
    /// Replaces noisy automatic speech recognition transcripts (e.g., "a channels" -> "W) Ion CHANNELS" or "new kiss" -> "Nucleus").
    /// Strictly NEVER lectures the student on phonetics or pronunciation.
    public func correctPhoneticTranscript(
        question: NSBQuestion,
        userAttempt: String
    ) async throws -> String {
        let choicesStr = question.choices.isEmpty ? "None (Short Answer)" : question.choices.map { "\($0.key)) \($0.value)" }.joined(separator: "\n")
        var prompt = ""
        if let template = SocraticPromptContract.loadPromptTemplate(named: "stt_acoustic_correction.txt") {
            prompt = template
                .replacingOccurrences(of: "{{STEM}}", with: question.stem)
                .replacingOccurrences(of: "{{CANONICAL_ANSWER}}", with: question.back)
                .replacingOccurrences(of: "{{CHOICES}}", with: choicesStr)
                .replacingOccurrences(of: "{{DISCIPLINE}}", with: question.discipline)
                .replacingOccurrences(of: "{{SUBTOPIC}}", with: question.subtopic)
                .replacingOccurrences(of: "{{USER_ATTEMPT}}", with: userAttempt)
        } else {
            prompt = """
            You are an internal Speech-to-Text (STT) acoustic cleaner for National Science Bowl.
            Reconstruct what scientific term or competition choice letter the student spoke.
            Never mention phonetics or pronunciation.

            Question Stem: \(question.stem)
            Expected Canonical Answer: \(question.back)
            Choices:
            \(choicesStr)
            Discipline: \(question.discipline) • Subtopic: \(question.subtopic)
            Raw STT Transcript: "\(userAttempt)"

            Output ONLY the clean intended term or choice (e.g. "W) Ion CHANNELS").
            """
        }

        let manager = await LocalLLMManager.shared
        if await manager.isRunning {
            let output = try await manager.generateCompletion(systemPrompt: prompt, history: [], userAttempt: userAttempt)
            // Extract from RESOLVED: [Term] if present
            if let range = output.range(of: "(?i)RESOLVED:\\s*\\[?([^\\]\\n]+)\\]?", options: .regularExpression) {
                let match = String(output[range])
                let parts = match.split(separator: ":", maxSplits: 1)
                if parts.count == 2 {
                    let cleaned = parts[1].trimmingCharacters(in: CharacterSet(charactersIn: "[] \t\r\n"))
                    if !cleaned.isEmpty {
                        return cleaned
                    }
                }
            }

            // Fallback: Check if last non-empty line contains the answer or choice
            let lines = output.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if let last = lines.last, !last.lowercased().contains("student's response") && !last.lowercased().contains("phonetic") {
                return last
            }

            // If the model output contains a matching choice, map cleanly to that choice
            for choice in question.choices {
                if output.localizedCaseInsensitiveContains("\(choice.key))") || output.localizedCaseInsensitiveContains(choice.value) {
                    return "\(choice.key)) \(choice.value)"
                }
            }

            if !question.back.isEmpty && output.localizedCaseInsensitiveContains(question.back) {
                return question.back
            }
        }

        return MockReasoningEngine().correctPhoneticOffline(question: question, userAttempt: userAttempt)
    }
}

/// Offline Fallback Reasoning Engine enforcing the identical Socratic contract
public final class MockReasoningEngine: ReasoningEngineProtocol, @unchecked Sendable {
    public init() {}

    public func evaluate(question: NSBQuestion, history: [ChatMessage], userAttempt: String, currentAttempt: Int? = nil) async throws -> String {
        let studentTurns = currentAttempt ?? (history.filter { $0.role == .user && $0.text != userAttempt }.count + 1)
        return evaluateOffline(question: question, studentTurns: studentTurns, userAttempt: userAttempt)
    }

    public func generateAnswerForQuestion(question: NSBQuestion) async throws -> String {
        return fallbackGeneratedAnswer(for: question)
    }

    public func correctPhoneticTranscript(question: NSBQuestion, userAttempt: String) async throws -> String {
        return correctPhoneticOffline(question: question, userAttempt: userAttempt)
    }

    public func correctPhoneticOffline(question: NSBQuestion, userAttempt: String) -> String {
        let lower = userAttempt.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let canon = question.back.lowercased()

        // Match choices
        for (k, v) in question.choices {
            if lower == k.lowercased() || lower.contains(v.lowercased()) || v.lowercased().contains(lower) {
                return v
            }
        }

        // Acoustic near-miss patterns
        if lower.contains("new kiss") || lower.contains("nucleus") {
            return "Nucleus"
        }
        if lower.contains("sight toe") || lower.contains("cytoplasm") {
            return "Cytoplasm"
        }
        if lower.contains("mito chondria") || lower.contains("mitochondria") {
            return "Mitochondria"
        }

        if lower.contains(canon) || (!canon.isEmpty && canon.contains(lower)) {
            return question.back.isEmpty ? userAttempt : question.back
        }

        return userAttempt
    }

    public func fallbackGeneratedAnswer(for question: NSBQuestion) -> String {
        if !question.choices.isEmpty, let firstKey = question.choices.keys.sorted().first, let firstVal = question.choices[firstKey] {
            return "\(firstKey)) \(firstVal.uppercased())"
        }
        return "CANONICAL CONCEPT"
    }

    public func evaluateOffline(question: NSBQuestion, studentTurns: Int, userAttempt: String) -> String {
        let attemptLower = userAttempt.lowercased()

        // Check if student's answer contains canonical answer
        if attemptLower.contains(question.back.lowercased()) {
            return "Spot on! That directly matches the expected answer for \(question.discipline). Excellent deduction!"
        }

        if studentTurns <= 1 {
            // Turn 1: First Principles Foundation Clue
            return "Let's explore the foundational mechanism. In \(question.subtopic), what underlying biological pathway, force balance, or conservation law dictates how this system behaves?"
        } else if studentTurns == 2 {
            // Turn 2: Comparative Distractor Elimination & Directional Clue
            let otherChoices = question.choices.filter { !$0.value.lowercased().contains(question.back.lowercased()) && !$0.key.lowercased().contains(question.back.lowercased()) }
            if let distractor = otherChoices.values.randomElement() {
                return "Consider why alternatives like \(distractor) don't fit here: how does the directional relationship or energy requirement differentiate them from what this specific process demands?"
            } else {
                return "Consider the directional relationship: does this process consume energy or generate it, and how does that rule out competing behaviors in \(question.subtopic)?"
            }
        } else {
            // Turn 3: Complete Conceptual Synthesis & Final Reveal
            return "Synthesizing the core concept: this process is fundamentally driven by the thermodynamics and structural organization in \(question.subtopic). The correct answer is \(question.back)."
        }
    }
}
