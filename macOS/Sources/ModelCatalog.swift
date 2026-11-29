import Foundation

public struct LocalModelInfo: Identifiable, Sendable, Hashable {
    public let id: String
    public let name: String
    public let path: URL
    public let sizeBytes: Int64
    public let isReasoningModel: Bool

    public var formattedSize: String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: sizeBytes)
    }
}

/// Discovers user-downloaded GGUF models ONLY in ~/models/
/// Strictly does NOT search outside caches or ship unrequested models.
public final class ModelCatalog: @unchecked Sendable {
    public static let shared = ModelCatalog()

    public init() {}

    public func discoverModels() -> [LocalModelInfo] {
        var models: [LocalModelInfo] = []
        let modelsDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("models")
        let fileManager = FileManager.default

        guard fileManager.fileExists(atPath: modelsDir.path) else { return [] }

        guard let contents = try? fileManager.contentsOfDirectory(at: modelsDir, includingPropertiesForKeys: [.fileSizeKey]) else {
            return []
        }

        for fileURL in contents {
            if fileURL.pathExtension.lowercased() == "gguf" {
                let filename = fileURL.lastPathComponent
                let isReasoning = filename.localizedCaseInsensitiveContains("r1") ||
                                  filename.localizedCaseInsensitiveContains("qwq") ||
                                  filename.localizedCaseInsensitiveContains("deepseek") ||
                                  filename.localizedCaseInsensitiveContains("reasoning")

                let size = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
                models.append(LocalModelInfo(
                    id: fileURL.path,
                    name: filename,
                    path: fileURL,
                    sizeBytes: Int64(size),
                    isReasoningModel: isReasoning
                ))
            }
        }

        // Return reasoning models first
        return models.sorted { (m1, m2) in
            if m1.isReasoningModel && !m2.isReasoningModel { return true }
            return m1.name < m2.name
        }
    }
}
