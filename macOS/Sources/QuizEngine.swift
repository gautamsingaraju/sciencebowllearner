import Foundation

/// Discrete competition and tutor control signals issued by the user
public enum UserControlSignal: String, Sendable, CaseIterable {
    case nextQuestion = "next_question"
    case surrender = "surrender"
    case repeatQuestion = "repeat_question"
    case buzz = "buzz"
    case none = "none"
}

/// Outcome of evaluating a user response against a question
public struct QuizEvaluationResult: Sendable {
    public let isCorrect: Bool
    public let isSurrender: Bool
    public let isNavigation: Bool
    public let controlSignal: UserControlSignal
    public let canonicalLetter: String
    public let canonicalText: String
    public let cleanedUserAnswer: String

    public init(
        isCorrect: Bool,
        isSurrender: Bool,
        isNavigation: Bool,
        controlSignal: UserControlSignal = .none,
        canonicalLetter: String,
        canonicalText: String,
        cleanedUserAnswer: String
    ) {
        self.isCorrect = isCorrect
        self.isSurrender = isSurrender
        self.isNavigation = isNavigation
        self.controlSignal = controlSignal
        self.canonicalLetter = canonicalLetter
        self.canonicalText = canonicalText
        self.cleanedUserAnswer = cleanedUserAnswer
    }
}

/// Dedicated Quiz Engine encapsulating question draw, parsing, canonical answer matching,
/// and competition rules.
public final class QuizEngine: Sendable {
    public let repository: QuestionRepository

    public init(repository: QuestionRepository = QuestionRepository()) {
        self.repository = repository
    }

    /// Draws a random competition question matching optional filters
    public func drawQuestion(
        discipline: String? = nil,
        subtopic: String? = nil,
        tier: String? = nil
    ) -> NSBQuestion? {
        return repository.drawQuestion(discipline: discipline, subtopic: subtopic, tier: tier)
    }

    /// Evaluates user input against a question's canonical answers and competition conventions
    public func evaluateAnswer(userAttempt: String, question: NSBQuestion) -> QuizEvaluationResult {
        let trimmed = userAttempt.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        // 1. Navigation Control Signal: move forward
        let isNav = lower.contains("next question") ||
                    lower == "next" ||
                    lower.hasPrefix("next ") ||
                    lower.hasSuffix(" next") ||
                    lower.contains("next please") ||
                    lower.contains("skip") ||
                    lower.contains("draw next") ||
                    lower.contains("pass question") ||
                    lower.contains("move on")

        if isNav {
            return QuizEvaluationResult(
                isCorrect: false,
                isSurrender: false,
                isNavigation: true,
                controlSignal: .nextQuestion,
                canonicalLetter: "",
                canonicalText: "",
                cleanedUserAnswer: "Next question"
            )
        }

        // 2. Repeat Question Control Signal: re-read aloud
        let isRepeat = lower.contains("repeat") ||
                       lower.contains("read again") ||
                       lower.contains("say again") ||
                       lower.contains("read question")
        if isRepeat {
            return QuizEvaluationResult(
                isCorrect: false,
                isSurrender: false,
                isNavigation: false,
                controlSignal: .repeatQuestion,
                canonicalLetter: "",
                canonicalText: "",
                cleanedUserAnswer: "Repeat question"
            )
        }

        // 3. Surrender / Help Control Signal: student gives up or requests hint
        let surrenderKeywords = [
            "don't know", "dont know", "no idea", "not sure", "not certain",
            "pass", "help", "hint", "i dont know", "i don't know",
            "give me an answer", "give me the answer", "tell me the answer",
            "what's the answer", "what is the answer", "i have no idea", "clue"
        ]
        let isSurrender = surrenderKeywords.contains(where: { lower.contains($0) })

        if isSurrender {
            return QuizEvaluationResult(
                isCorrect: false,
                isSurrender: true,
                isNavigation: false,
                controlSignal: .surrender,
                canonicalLetter: "",
                canonicalText: "",
                cleanedUserAnswer: trimmed
            )
        }

        // 3. Extract and Sanitize Canonical Details from Question Back
        // Raw back strings can contain OCR artifacts (e.g. "Y) PANCREATIC DUCT ~~~~~~~"),
        // solutions (e.g. "(Solution: ...)"), or acceptance variants (e.g. "(ACCEPT: POLARIS or ALPHA URSA MINORIS)")
        var rawBack = question.back.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Strip trailing tildes, dashes, or OCR markers
        rawBack = rawBack.replacingOccurrences(of: "[~_\\-=]{2,}", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Extract any (ACCEPT: ...) alternatives
        var acceptedAlternatives: [String] = []
        if let acceptRange = rawBack.range(of: "\\(ACCEPT:[^\\)]+\\)", options: .regularExpression) {
            let acceptSubstring = String(rawBack[acceptRange])
            let cleanedAccept = acceptSubstring
                .replacingOccurrences(of: "(?i)^\\(ACCEPT:\\s*", with: "", options: .regularExpression)
                .replacingOccurrences(of: "\\)$", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            
            // Split multiple alternatives (e.g. "POLARIS or ALPHA URSA MINORIS", "OR", commas)
            let parts = cleanedAccept.components(separatedBy: " or ")
            for p in parts {
                let trimmedP = p.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmedP.isEmpty { acceptedAlternatives.append(trimmedP) }
            }
            // Strip the (ACCEPT: ...) clause from the primary canonical target
            rawBack.removeSubrange(acceptRange)
            rawBack = rawBack.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        // Strip any (Solution: ...) notes from canonical check
        if let solutionRange = rawBack.range(of: "\\(Solution:[^\\)]+\\)", options: .regularExpression) {
            rawBack.removeSubrange(solutionRange)
            rawBack = rawBack.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let canonical = rawBack.lowercased()
        var canonicalLetter = ""
        var canonicalText = canonical

        if canonical.count >= 2 && (canonical[canonical.index(after: canonical.startIndex)] == ")" || canonical[canonical.index(after: canonical.startIndex)] == " ") {
            canonicalLetter = String(canonical.prefix(1))
            canonicalText = String(canonical.dropFirst(2)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else if canonical.count == 1 {
            canonicalLetter = canonical
        }

        // If multiple-choice option text exists for this letter, resolve it
        if canonicalText.isEmpty, let choiceVal = question.choices[canonicalLetter.uppercased()] {
            canonicalText = choiceVal.lowercased()
        }

        // 4. Exact and Fuzzy Correctness Checking
        var isCorrect = false
        if !isSurrender {
            // Check primary text or canonical full string
            if (!canonical.isEmpty && lower.contains(canonical)) || (!canonicalText.isEmpty && lower.contains(canonicalText)) {
                isCorrect = true
            } else if !canonicalLetter.isEmpty {
                if lower == canonicalLetter ||
                   lower == "\(canonicalLetter))" ||
                   lower.hasPrefix("\(canonicalLetter) ") ||
                   lower.contains("option \(canonicalLetter)") {
                    isCorrect = true
                }
            }

            // Check accepted alternative variants if not yet matched
            if !isCorrect {
                for alt in acceptedAlternatives {
                    if lower.contains(alt) || lower == alt {
                        isCorrect = true
                        break
                    }
                }
            }
        }

        return QuizEvaluationResult(
            isCorrect: isCorrect,
            isSurrender: isSurrender,
            isNavigation: false,
            canonicalLetter: canonicalLetter.uppercased(),
            canonicalText: canonicalText,
            cleanedUserAnswer: trimmed
        )
    }
}
