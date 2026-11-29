import Foundation
import Speech
import AVFoundation

/// Resilient, Always-Listening Voice Manager for macOS.
/// Solves SFSpeechRecognizer 60-second timeouts, audio engine stalls,
/// and automatically keeps the microphone active while waiting for student answers.
@MainActor
public final class VoiceInputManager: NSObject, ObservableObject, SFSpeechRecognizerDelegate, STTEngineProtocol {
    public static let shared = VoiceInputManager()

    @Published public var isRecording: Bool = false
    @Published public var recognizedText: String = ""
    @Published public var statusMessage: String = "🎙️ Always Listening Active"
    @Published public var isHandsFreeEnabled: Bool = true

    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()

    private var silenceTimer: Timer?
    private var watchdogTimer: Timer?
    private var onAnswerSubmission: ((String) -> Void)?
    private var isSubmitting: Bool = false

    private override init() {
        super.init()
        speechRecognizer?.delegate = self
        setupWatchdog()
    }

    /// Watchdog that automatically re-engages the microphone if macOS terminates the task due to inactivity
    private func setupWatchdog() {
        watchdogTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self else { return }
                // If hands-free is enabled and we are not speaking Kokoro audio and not generating, keep mic listening
                if self.isHandsFreeEnabled && !self.isRecording && !SpeechManager.shared.isSpeaking && !self.isSubmitting {
                    AppLogger.shared.log(.debug, category: "Speech", "Watchdog: Re-activating always-listening microphone.")
                    self.startRecordingInternal()
                }
            }
        }
    }

    /// Proactively request Speech Recognition and Microphone authorizations upfront ONCE on initial application launch
    public func requestUpfrontPermissions() {
        let hasRequested = UserDefaults.standard.bool(forKey: "hasRequestedSpeechPermissions")
        if hasRequested {
            return
        }
        UserDefaults.standard.set(true, forKey: "hasRequestedSpeechPermissions")

        SFSpeechRecognizer.requestAuthorization { authStatus in
            Task { @MainActor in
                if authStatus != .authorized {
                    AppLogger.shared.log(.warning, category: "Speech", "Speech recognition not authorized: \(authStatus.rawValue)")
                } else {
                    AppLogger.shared.log(.info, category: "Speech", "Speech recognition authorized upfront.")
                }
            }
        }

        AVCaptureDevice.requestAccess(for: .audio) { granted in
            Task { @MainActor in
                if granted {
                    AppLogger.shared.log(.info, category: "Speech", "Microphone access granted upfront.")
                } else {
                    AppLogger.shared.log(.warning, category: "Speech", "Microphone access denied upfront.")
                }
            }
        }
    }

    public func startAutoListening(onSubmit: @escaping (String) -> Void) {
        guard isHandsFreeEnabled else { return }
        self.onAnswerSubmission = onSubmit
        self.isSubmitting = false
        self.startRecordingInternal()
    }

    public func toggleRecording(onFinalResult: @escaping (String) -> Void) {
        self.onAnswerSubmission = onFinalResult
        if isRecording {
            stopRecordingAndSubmit()
        } else {
            startRecordingInternal()
        }
    }

    private func startRecordingInternal() {
        guard !isSubmitting else { return }
        guard !SpeechManager.shared.isSpeaking else { return } // Don't record moderator voice
        
        cleanupEngine()

        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            statusMessage = "Speech Recognizer initializing..."
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = false // uses high-accuracy Apple neural transcription
        // Boost Science Bowl vocabulary: choices, short answer commands, numbers/fractions, and common terms
        request.contextualStrings = [
            "W", "X", "Y", "Z", "Option W", "Option X", "Option Y", "Option Z",
            "Biology", "Chemistry", "Physics", "Earth and Space", "Mathematics", "Energy",
            "Next question", "Buzz", "Pass", "Half", "One half", "One fourth", "Three sixteenths", "Quarter",
            "Sponge", "Ammonia", "Uric acid", "Mitochondria", "Polaris", "Pancreatic duct"
        ]
        self.recognitionRequest = request

        let inputNode = audioEngine.inputNode
        let bus = 0
        inputNode.removeTap(onBus: bus)

        let recordingFormat = inputNode.outputFormat(forBus: bus)
        inputNode.installTap(onBus: bus, bufferSize: 1024, format: recordingFormat) { buffer, _ in
            request.append(buffer)
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
            isRecording = true
            statusMessage = "🎙️ Listening... (State your answer)"
        } catch {
            statusMessage = "Audio tap error: \(error.localizedDescription)"
            return
        }

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor in
                guard let self = self else { return }
                if let result = result {
                    let raw = result.bestTranscription.formattedString
                    // Apply phonetic normalization live so user sees the corrected text on screen
                    self.recognizedText = self.applyPhoneticCorrection(raw)
                    self.resetSilenceTimer()
                }

                if let _ = error {
                    // Apple SFSpeechRecognizer can trigger "No speech detected" if quiet; delay slightly before restart
                    self.cleanupEngine()
                    let text = self.recognizedText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty {
                        self.submitCapturedText(text)
                    } else if self.isHandsFreeEnabled && !SpeechManager.shared.isSpeaking && !self.isSubmitting {
                        // Debounce restart so audio tap doesn't hammer in an error loop
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            if self.isHandsFreeEnabled && !SpeechManager.shared.isSpeaking && !self.isSubmitting && !self.isRecording {
                                self.startRecordingInternal()
                            }
                        }
                    }
                }
            }
        }
    }

    /// Common Science Bowl acoustic / phonetic normalizer
    /// Only normalizes strict competition letters (W, X, Y, Z) and navigation keywords.
    /// Does NOT perform hardcoded dictionary overrides on individual vocabulary words.
    public func applyPhoneticCorrection(_ text: String) -> String {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = normalized.lowercased()

        // Science Bowl multiple choice strictly uses W, X, Y, Z.
        // 'Z': 'c', 'see', 'sea', 'c.', 'zed', 'zee'
        if lower == "c" || lower == "see" || lower == "sea" || lower == "c." || lower == "option c" || lower == "zee" || lower == "zed" {
            return "Z"
        } else if lower.hasPrefix("c)") || lower.hasPrefix("c ") {
            return "Z" + normalized.dropFirst()
        }
        // 'W': 'double u', 'dub', 'w.', 'wait', 'double you'
        if lower == "double u" || lower == "double you" || lower == "dub" || lower == "w." || lower == "option double you" || lower == "wait" {
            return "W"
        }
        // 'X': 'ex', 'eggs', 'x.', 'axe', 'act'
        if lower == "ex" || lower == "eggs" || lower == "x." || lower == "axe" || lower == "act" || lower == "option ex" {
            return "X"
        }
        // 'Y': 'why', 'y.', 'wire', 'wide'
        if lower == "why" || lower == "y." || lower == "wire" || lower == "wide" || lower == "option why" {
            return "Y"
        }
        // Navigation commands:
        if lower.contains("next question") || lower == "next" || lower == "next one" || lower == "skip" || lower == "move on" {
            return "Next question"
        }

        return normalized
    }

    /// Silence detector: submits answer when user pauses speaking for 1.2 seconds (reduced for faster responsiveness)
    private func resetSilenceTimer() {
        silenceTimer?.invalidate()
        silenceTimer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, self.isRecording else { return }
                let text = self.recognizedText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    AppLogger.shared.log(.info, category: "Speech", "Detected completed spoken answer: '\(text)'")
                    self.submitCapturedText(text)
                }
            }
        }
    }

    private func submitCapturedText(_ text: String) {
        isSubmitting = true
        cleanupEngine()
        recognizedText = ""
        statusMessage = "Evaluating your answer..."

        let corrected = applyPhoneticCorrection(text)
        onAnswerSubmission?(corrected)
    }

    public func markSubmissionComplete() {
        isSubmitting = false
        if isHandsFreeEnabled && !SpeechManager.shared.isSpeaking {
            startRecordingInternal()
        }
    }

    public func stopRecordingAndSubmit() {
        let text = recognizedText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            submitCapturedText(text)
        } else {
            cleanupEngine()
        }
    }

    public func stopRecordingWithoutSubmit() {
        cleanupEngine()
        recognizedText = ""
    }

    private func cleanupEngine() {
        silenceTimer?.invalidate()
        silenceTimer = nil

        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionRequest = nil
        recognitionTask = nil
        isRecording = false
    }
}
