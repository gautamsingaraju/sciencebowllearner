import Foundation

/// Downloader using background URLSession so downloads continue uninterrupted
/// even when the window or sheet is closed.
@MainActor
public final class ModelDownloadManager: NSObject, ObservableObject, URLSessionDownloadDelegate {
    public static let shared = ModelDownloadManager()

    @Published public var downloadProgress: [String: Double] = [:] // 0.0 to 1.0
    @Published public var isDownloading: [String: Bool] = [:]
    @Published public var downloadSpeedString: [String: String] = [:]
    @Published public var errorMessage: String?
    @Published public var recentNotification: String?
    @Published public var downloadedStateVersion: Int = 0

    private var downloadTasks: [URLSessionDownloadTask: (item: ModelDownloadItem, startTime: Date)] = [:]
    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 3600
        config.waitsForConnectivity = true
        return URLSession(configuration: config, delegate: self, delegateQueue: .main)
    }()

    /// Always target ~/models/
    public var modelsDirectory: URL {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("models")
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        ensureDefaultModelsConfigExists(in: dir)
        return dir
    }

    /// URL to ~/models/defaultmodels.cfg
    public var defaultModelsConfigURL: URL {
        return modelsDirectory.appendingPathComponent("defaultmodels.cfg")
    }

    /// Writes or verifies ~/models/defaultmodels.cfg containing the default curated models
    public func ensureDefaultModelsConfigExists(in dir: URL) {
        let configFile = dir.appendingPathComponent("defaultmodels.cfg")
        guard !FileManager.default.fileExists(atPath: configFile.path) else { return }

        var lines: [String] = [
            "# Science Bowl Learner - Default Models Configuration",
            "# Format: id|filename|url|is_reasoning|description",
            "# Preferred default model is stored in UserDefaults and loaded at launch.",
            ""
        ]

        for item in CuratedModelRegistry.shared.availableModels {
            lines.append("\(item.id)|\(item.destinationFilename)|\(item.downloadURL.absoluteString)|\(item.isReasoning)|\(item.name)")
        }

        let content = lines.joined(separator: "\n")
        try? content.write(to: configFile, atomically: true, encoding: .utf8)
        AppLogger.shared.log(.info, category: "Model", "Created ~/models/defaultmodels.cfg with default curated models.")
    }

    /// Records the user's preferred default model into defaultmodels.cfg
    public func updatePreferredDefaultInConfig(filename: String) {
        let configFile = defaultModelsConfigURL
        guard FileManager.default.fileExists(atPath: configFile.path),
              var content = try? String(contentsOf: configFile, encoding: .utf8) else { return }

        let marker = "# PREFERRED_DEFAULT="
        var lines = content.components(separatedBy: "\n").filter { !$0.hasPrefix(marker) }
        lines.insert("\(marker)\(filename)", at: min(3, lines.count))
        content = lines.joined(separator: "\n")
        try? content.write(to: configFile, atomically: true, encoding: .utf8)
        AppLogger.shared.log(.info, category: "Model", "Updated ~/models/defaultmodels.cfg preferred default to \(filename)")
    }

    /// Downloads all default models specified in defaultmodels.cfg that are not yet downloaded
    public func downloadAllMissingDefaultModels() {
        for item in CuratedModelRegistry.shared.availableModels {
            if !isModelDownloaded(item) && isDownloading[item.id] != true {
                startDownload(item: item)
            }
        }
    }

    public func isModelDownloaded(_ item: ModelDownloadItem) -> Bool {
        let path = modelsDirectory.appendingPathComponent(item.destinationFilename)
        return FileManager.default.fileExists(atPath: path.path)
    }

    public func startDownload(item: ModelDownloadItem) {
        guard isDownloading[item.id] != true else { return }

        isDownloading[item.id] = true
        downloadProgress[item.id] = 0.0
        recentNotification = "Started background download for \(item.name)"

        let task = session.downloadTask(with: item.downloadURL)
        downloadTasks[task] = (item: item, startTime: Date())
        task.resume()
    }

    /// Agentic / LLM Tool hook to download any model by name or key in the background
    public func requestModelDownload(modelKey: String) -> String {
        let registry = CuratedModelRegistry.shared
        if let match = registry.availableModels.first(where: {
            $0.id.localizedCaseInsensitiveContains(modelKey) ||
            $0.destinationFilename.localizedCaseInsensitiveContains(modelKey)
        }) {
            if isModelDownloaded(match) {
                return "Model \(match.name) is already downloaded in ~/models/."
            }
            startDownload(item: match)
            return "Triggered background download for \(match.name). It will automatically load once ready."
        }
        return "Model key '\(modelKey)' not found in curated registry."
    }

    public func deleteModel(item: ModelDownloadItem) {
        let path = modelsDirectory.appendingPathComponent(item.destinationFilename)
        try? FileManager.default.removeItem(at: path)
        downloadedStateVersion += 1
        LocalLLMManager.shared.refreshDiscoveredModels()
        SpeechManager.shared.checkKokoroStatus()
        objectWillChange.send()
    }

    // MARK: - URLSessionDownloadDelegate
    public nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        Task { @MainActor in
            guard let entry = self.downloadTasks[downloadTask] else { return }
            let fraction = Double(totalBytesWritten) / Double(max(totalBytesExpectedToWrite, 1))
            self.downloadProgress[entry.item.id] = fraction

            let elapsed = Date().timeIntervalSince(entry.startTime)
            if elapsed > 0 {
                let bytesPerSec = Double(totalBytesWritten) / elapsed
                let mbps = bytesPerSec / (1024 * 1024)
                self.downloadSpeedString[entry.item.id] = String(format: "%.1f MB/s", mbps)
            }
        }
    }

    public nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        Task { @MainActor in
            guard let entry = self.downloadTasks[downloadTask] else { return }
            let dest = self.modelsDirectory.appendingPathComponent(entry.item.destinationFilename)
            AppLogger.shared.log(.info, category: "Model", "Download finished for \(entry.item.name) at temporary location: \(location.path). Transferring to \(dest.path)...")

            do {
                if FileManager.default.fileExists(atPath: dest.path) {
                    try FileManager.default.removeItem(at: dest)
                }
                // Try moving the file first; if across filesystem boundaries, fall back to copy then remove
                do {
                    try FileManager.default.moveItem(at: location, to: dest)
                } catch {
                    AppLogger.shared.log(.warning, category: "Model", "moveItem failed (\(error.localizedDescription)), attempting copyItem...")
                    try FileManager.default.copyItem(at: location, to: dest)
                    try? FileManager.default.removeItem(at: location)
                }

                let fileSize = (try? FileManager.default.attributesOfItem(atPath: dest.path)[.size] as? Int64) ?? 0
                AppLogger.shared.log(.info, category: "Model", "Successfully installed \(entry.item.name) (\(fileSize) bytes) to \(dest.path)")

                self.isDownloading[entry.item.id] = false
                self.downloadProgress[entry.item.id] = 1.0
                self.downloadedStateVersion += 1
                self.recentNotification = "Download complete: \(entry.item.name) is ready in ~/models/"

                // If Kokoro neural weights downloaded, notify SpeechManager
                if entry.item.destinationFilename.contains("kokoro") {
                    SpeechManager.shared.checkKokoroStatus()
                }

                // Refresh catalog and auto-select downloaded model if GGUF
                let llm = LocalLLMManager.shared
                llm.refreshDiscoveredModels()
                self.objectWillChange.send()
                if entry.item.destinationFilename.hasSuffix(".gguf"),
                   let downloaded = llm.discoveredModels.first(where: { $0.path.path == dest.path }) {
                    llm.activeModel = downloaded
                    Task {
                        await llm.loadModel(model: downloaded)
                    }
                }
            } catch {
                AppLogger.shared.log(.error, category: "Model", "Failed to save downloaded model \(entry.item.name): \(error.localizedDescription)")
                self.errorMessage = "Failed to save downloaded model: \(error.localizedDescription)"
                self.isDownloading[entry.item.id] = false
            }
            self.downloadTasks.removeValue(forKey: downloadTask)
        }
    }

    public nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        Task { @MainActor in
            if let downloadTask = task as? URLSessionDownloadTask,
               let entry = self.downloadTasks[downloadTask] {
                self.isDownloading[entry.item.id] = false
                if let err = error {
                    AppLogger.shared.log(.error, category: "Model", "Download task failed for \(entry.item.name): \(err.localizedDescription)")
                    self.errorMessage = "Download error for \(entry.item.name): \(err.localizedDescription)"
                }
                self.downloadTasks.removeValue(forKey: downloadTask)
                self.objectWillChange.send()
            }
        }
    }
}
