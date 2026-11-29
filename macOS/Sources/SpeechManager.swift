import Foundation
import AVFoundation

/// Text-to-Speech manager using Kokoro-82M Neural Audio Model.
/// Notifies listeners when speech playback completes so hands-free listening can engage.
@MainActor
public final class SpeechManager: NSObject, ObservableObject, AVAudioPlayerDelegate, TTSEngineProtocol {
    public static let shared = SpeechManager()
    
    @Published public var isSpeaking: Bool = false
    @Published public var speechRate: Float = 1.0
    @Published public var kokoroStatus: String = "Kokoro-82M Active (Neural Audio)"

    public var statusDescription: String { kokoroStatus }

    public var onPlaybackFinished: (() -> Void)?

    private var customPlayer: AVAudioPlayer?
    private var synthesisTask: Task<Void, Never>?
    private var speechQueue: [String] = []
    private var synthesizedFiles: [Int: URL] = [:] // index -> wav URL
    private var currentChunkIndex: Int = 0

    private override init() {
        super.init()
        checkKokoroStatus()
    }

    public func checkKokoroStatus() {
        let modelsDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("models")
        let modelPath = modelsDir.appendingPathComponent("kokoro-v0_19.onnx")
        let voicesPath = modelsDir.appendingPathComponent("voices.bin")

        if FileManager.default.fileExists(atPath: modelPath.path) && FileManager.default.fileExists(atPath: voicesPath.path) {
            kokoroStatus = "Kokoro-82M Neural Active (~/models)"
        } else {
            kokoroStatus = "Kokoro-82M weights missing in ~/models"
        }
    }

    /// Splits text into smaller natural sentences/paragraphs so the first chunk can synthesize
    /// and play immediately while subsequent chunks are pre-fetched in the background.
    public func speak(text: String, completion: (() -> Void)? = nil) {
        stop()

        self.onPlaybackFinished = completion
        isSpeaking = true

        let rawChunks = text.components(separatedBy: "\n").flatMap { paragraph in
            paragraph.components(separatedBy: ". ")
        }.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }

        let chunks = rawChunks.isEmpty ? [text] : rawChunks
        self.speechQueue = chunks
        self.synthesizedFiles = [:]
        self.currentChunkIndex = 0

        // Asynchronously prefetch chunks in order, playing chunk 0 as soon as it is ready
        synthesisTask = Task.detached { [weak self] in
            guard let self = self else { return }
            for (idx, chunk) in chunks.enumerated() {
                if Task.isCancelled { break }
                if let wavURL = await self.synthesizeChunk(text: chunk) {
                    await MainActor.run {
                        self.synthesizedFiles[idx] = wavURL
                        // If we are waiting for this chunk to play, start playing immediately
                        if idx == self.currentChunkIndex && self.customPlayer == nil {
                            self.playNextChunkInQueue()
                        }
                    }
                }
            }
        }
    }

    private func playNextChunkInQueue() {
        guard isSpeaking else { return }
        if currentChunkIndex < speechQueue.count {
            if let wavURL = synthesizedFiles[currentChunkIndex] {
                playAudioFile(url: wavURL)
            }
        } else {
            // All chunks finished
            isSpeaking = false
            onPlaybackFinished?()
        }
    }

    private func synthesizeChunk(text: String) async -> URL? {
        let pythonCandidates = [
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".kokoro-env/bin/python").path,
            "/Users/gsingaraju/git/sciencebowllearner/.kokoro-env/bin/python",
            Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/.kokoro-env/bin/python").path
        ]
        let scriptCandidates = [
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("scripts/kokoro_synth.py").path,
            "/Users/gsingaraju/git/sciencebowllearner/scripts/kokoro_synth.py",
            Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/scripts/kokoro_synth.py").path
        ]

        guard let pythonPath = pythonCandidates.first(where: { FileManager.default.fileExists(atPath: $0) }),
              let scriptPath = scriptCandidates.first(where: { FileManager.default.fileExists(atPath: $0) }) else {
            return nil
        }

        let p = Process()
        p.executableURL = URL(fileURLWithPath: pythonPath)
        p.arguments = [scriptPath, text, "af_sarah", "1.0"]

        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()

        do {
            try p.run()
            p.waitUntilExit()

            if p.terminationStatus == 0 {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                if let wavPathStr = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   FileManager.default.fileExists(atPath: wavPathStr) {
                    return URL(fileURLWithPath: wavPathStr)
                }
            }
        } catch {
            print("Kokoro chunk synthesis failed: \(error)")
        }
        return nil
    }

    private func playAudioFile(url: URL) {
        do {
            customPlayer = try AVAudioPlayer(contentsOf: url)
            customPlayer?.delegate = self
            customPlayer?.play()
            isSpeaking = true
        } catch {
            print("Failed to play synthesized WAV: \(error)")
            isSpeaking = false
            onPlaybackFinished?()
        }
    }

    public nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.customPlayer = nil
            self.currentChunkIndex += 1
            if self.currentChunkIndex < self.speechQueue.count {
                self.playNextChunkInQueue()
            } else {
                self.isSpeaking = false
                self.onPlaybackFinished?()
            }
        }
    }

    public func stop() {
        synthesisTask?.cancel()
        customPlayer?.stop()
        customPlayer = nil
        speechQueue.removeAll()
        synthesizedFiles.removeAll()
        currentChunkIndex = 0
        isSpeaking = false
    }
}
