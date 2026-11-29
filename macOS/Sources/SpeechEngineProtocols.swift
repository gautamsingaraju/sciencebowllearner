import Foundation

/// Strategy protocol for Speech-To-Text Engines
@MainActor
public protocol STTEngineProtocol: AnyObject {
    var isRecording: Bool { get }
    var recognizedText: String { get }
    var statusMessage: String { get }

    func requestUpfrontPermissions()
    func startAutoListening(onSubmit: @escaping (String) -> Void)
    func toggleRecording(onFinalResult: @escaping (String) -> Void)
    func stopRecordingWithoutSubmit()
    func markSubmissionComplete()
    func applyPhoneticCorrection(_ text: String) -> String
}

/// Strategy protocol for Text-To-Speech Engines
@MainActor
public protocol TTSEngineProtocol: AnyObject {
    var isSpeaking: Bool { get }
    var statusDescription: String { get }

    func speak(text: String, completion: (() -> Void)?)
    func stop()
}
