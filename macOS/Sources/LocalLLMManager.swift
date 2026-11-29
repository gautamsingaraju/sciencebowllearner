import Foundation

/// Manages the embedded local inference runner.
/// Checks running ports (8088, etc.), auto-attaches to live engines, and spawns/unloads models.
@MainActor
public final class LocalLLMManager: ObservableObject {
    public static let shared = LocalLLMManager()

    @Published public var isLoaded: Bool = false
    @Published public var isRunning: Bool = false
    @Published public var statusMessage: String = "Checking Engine..."
    @Published public var activeModel: LocalModelInfo?
    @Published public var discoveredModels: [LocalModelInfo] = []
    @Published public var port: Int = 8088
    @Published public var defaultModelFilename: String {
        didSet {
            UserDefaults.standard.set(defaultModelFilename, forKey: "defaultModelFilename")
        }
    }
    @Published public var autoLoadOnStartup: Bool {
        didSet {
            UserDefaults.standard.set(autoLoadOnStartup, forKey: "autoLoadLLMOnStartup")
        }
    }

    private var process: Process?

    private init() {
        self.autoLoadOnStartup = UserDefaults.standard.bool(forKey: "autoLoadLLMOnStartup")
        self.defaultModelFilename = UserDefaults.standard.string(forKey: "defaultModelFilename") ?? "DeepSeek-R1-Distill-Qwen-1.5B-Q4_K_M.gguf"
        refreshDiscoveredModels()

        Task {
            if await checkServerHealth() {
                isRunning = true
                isLoaded = true
                statusMessage = "Connected to Live Local Engine (Port \(port))"
            } else if self.autoLoadOnStartup, let model = self.activeModel ?? self.discoveredModels.first {
                _ = await self.loadModel(model: model)
            } else {
                isRunning = false
                isLoaded = false
                statusMessage = "Model Unloaded (VRAM Free). Click 'Load into VRAM' to activate."
            }
        }
    }

    /// Sets the user's preferred default model and persists it to UserDefaults and defaultmodels.cfg
    public func setDefaultModel(filename: String) {
        defaultModelFilename = filename
        if let match = discoveredModels.first(where: { $0.name == filename }) {
            activeModel = match
        }
        ModelDownloadManager.shared.updatePreferredDefaultInConfig(filename: filename)
    }

    /// Automatically detects if an engine is already running on port 8088, or boots the best available model
    public func autoDetectAndAttach() async {
        if await checkServerHealth() {
            isRunning = true
            isLoaded = true
            statusMessage = "Connected to Live Local Engine (Port \(port))"
            print("Auto-detected live local LLM server on port \(port)")
            return
        }

        // If not running, find the user-preferred default model or the best available model
        let preferred = discoveredModels.first(where: { $0.name == defaultModelFilename })
        if let model = preferred ?? activeModel ?? discoveredModels.first {
            print("Auto-starting model: \(model.name)")
            _ = await loadModel(model: model)
        } else {
            statusMessage = "No GGUF models found in ~/models. Download one to start."
        }
    }

    public func refreshDiscoveredModels() {
        let catalog = ModelCatalog.shared
        self.discoveredModels = catalog.discoverModels()
        if let match = discoveredModels.first(where: { $0.name == defaultModelFilename }) {
            activeModel = match
        } else if activeModel == nil {
            activeModel = discoveredModels.first(where: { $0.isReasoningModel }) ?? discoveredModels.first
        }
    }

    /// Explicitly loads a GGUF model into Metal GPU VRAM by launching the runner process
    public func loadModel(model: LocalModelInfo) async -> Bool {
        unloadModel()

        statusMessage = "Loading \(model.name) into Metal GPU..."
        activeModel = model

        let binaryCandidates = [
            "/Users/gsingaraju/.docker/bin/inference/llama-server",
            "/opt/homebrew/bin/llama-server",
            "/usr/local/bin/llama-server",
            Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/llama-server").path
        ]

        guard let binaryPath = binaryCandidates.first(where: { FileManager.default.fileExists(atPath: $0) }) else {
            statusMessage = "llama-server binary not found on system"
            return false
        }

        let p = Process()
        p.executableURL = URL(fileURLWithPath: binaryPath)
        p.arguments = [
            "-m", model.path.path,
            "--port", "\(port)",
            "--host", "127.0.0.1",
            "-c", "4096",
            "-ngl", "99",
            "--parallel", "1",
            "--cont-batching",
            "--reasoning-format", "deepseek",
            "--reasoning-budget", "150"
        ]

        p.standardOutput = Pipe()
        p.standardError = Pipe()

        do {
            try p.run()
            self.process = p
            statusMessage = "Initializing Metal GPU shaders for \(model.name)..."

            for _ in 0..<25 {
                try await Task.sleep(nanoseconds: 1_000_000_000)
                if await checkServerHealth() {
                    isRunning = true
                    isLoaded = true
                    statusMessage = "Loaded & Ready: \(model.name)"
                    return true
                }
            }

            statusMessage = "Timed out loading model into memory."
            unloadModel()
            return false
        } catch {
            statusMessage = "Load error: \(error.localizedDescription)"
            return false
        }
    }

    /// Explicitly unloads the model, releasing all VRAM and memory immediately
    public func unloadModel() {
        if let p = process, p.isRunning {
            p.terminate()
            p.waitUntilExit()
        }
        process = nil

        // If the process was spawned externally or survived, terminate any llama-server on port 8088
        let killProcess = Process()
        killProcess.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
        killProcess.arguments = ["-9", "-f", "llama-server.*8088"]
        try? killProcess.run()
        killProcess.waitUntilExit()

        isRunning = false
        isLoaded = false
        statusMessage = "Model Unloaded (VRAM Free)"
    }

    public func checkServerHealth() async -> Bool {
        let healthURL = URL(string: "http://127.0.0.1:\(port)/health")!
        var req = URLRequest(url: healthURL)
        req.timeoutInterval = 1.5
        do {
            let (_, resp) = try await URLSession.shared.data(for: req)
            return (resp as? HTTPURLResponse)?.statusCode == 200
        } catch {
            return false
        }
    }

    /// Removes repetitive looping phrases or paragraphs from generated output
    public static func deduplicateLoopingSentences(_ text: String) -> String {
        let paragraphs = text.components(separatedBy: "\n")
        var cleanedParagraphs: [String] = []

        for p in paragraphs {
            let trimmed = p.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            // Ignore if identical to immediately preceding paragraph or if already repeated
            if cleanedParagraphs.contains(trimmed) { continue }
            cleanedParagraphs.append(trimmed)
        }

        let combined = cleanedParagraphs.joined(separator: "\n\n")
        return combined.isEmpty ? text : combined
    }

    public func generateCompletion(systemPrompt: String, history: [ChatMessage], userAttempt: String) async throws -> String {
        // Double-check if endpoint is alive
        if !isRunning || !isLoaded {
            if await checkServerHealth() {
                isRunning = true
                isLoaded = true
            } else {
                throw NSError(domain: "LocalLLMManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "Local model engine is not running."])
            }
        }

        let chatEndpoint = URL(string: "http://127.0.0.1:\(port)/v1/chat/completions")!

        var messages: [[String: String]] = [
            ["role": "system", "content": systemPrompt]
        ]
        
        // Pass only the student's prior attempts/queries to the model, omitting assistant responses
        // that contain full canonical answers. This completely eliminates the model reading its own
        // previous explanations and falsely declaring the student "correct".
        for msg in history.suffix(4) {
            if msg.role == .user && msg.text != userAttempt {
                messages.append(["role": "user", "content": "Previous student attempt: " + msg.text])
            }
        }
        messages.append(["role": "user", "content": "Student's current response: " + userAttempt])

        let payload: [String: Any] = [
            "messages": messages,
            "temperature": 0.3,
            "repeat_penalty": 1.15,
            "max_tokens": 500,
            "stream": false
        ]

        var req = URLRequest(url: chatEndpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)
        req.timeoutInterval = 30

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let httpResp = response as? HTTPURLResponse, httpResp.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }

        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
           let choices = json["choices"] as? [[String: Any]],
           let firstChoice = choices.first,
           let msg = firstChoice["message"] as? [String: Any] {
            
            // Strictly take the final answer (content), NEVER return reasoning_content
            var text = (msg["content"] as? String) ?? ""
            
            // If content was empty or contains unextracted thought tags, strip them cleanly
            if let thinkEnd = text.range(of: "</think>", options: .backwards) {
                text = String(text[thinkEnd.upperBound...])
            }
            var cleaned = text.replacingOccurrences(of: "<think>[\\s\\S]*?<\\/think>", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            
            // Strip markdown asterisks (**bold**, *italic*), backticks, and headers
            cleaned = cleaned.replacingOccurrences(of: "\\*\\*", with: "", options: .regularExpression)
            cleaned = cleaned.replacingOccurrences(of: "(?<!\\w)\\*(?!\\w)", with: "", options: .regularExpression)
            cleaned = cleaned.replacingOccurrences(of: "`", with: "")
            cleaned = cleaned.replacingOccurrences(of: "^#+\\s*", with: "", options: .regularExpression)

            // Deduplicate repeating runaway sentences/paragraphs often caused by low-entropy loops
            cleaned = Self.deduplicateLoopingSentences(cleaned)

            var finalOutput = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)

            // Guard against LLM echoing the user's surrender phrase
            let lowerOut = finalOutput.lowercased()
            if lowerOut.hasPrefix("i don't know") || lowerOut.hasPrefix("i do not know") {
                finalOutput = finalOutput.replacingOccurrences(of: "(?i)^i don't know,?\\s*(but\\s*)?", with: "", options: .regularExpression)
                    .replacingOccurrences(of: "(?i)^i do not know,?\\s*(but\\s*)?", with: "", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }

            if finalOutput.isEmpty {
                // If content was empty due to token boundary, fall back to clean Socratic redirect
                finalOutput = "Consider the key scientific principle involved here. What fundamental rule or structure distinguishes this from the alternatives?"
            }

            return finalOutput
        }

        throw URLError(.cannotParseResponse)
    }
}
