import Foundation

/// Centralized, high-performance logger that persists logs to disk and streams live events to the UI
@MainActor
public final class AppLogger: ObservableObject {
    public static let shared = AppLogger()

    public struct LogEntry: Identifiable, Sendable {
        public let id = UUID()
        public let timestamp: Date
        public let level: Level
        public let category: String
        public let message: String

        public enum Level: String, Sendable {
            case info = "INFO"
            case debug = "DEBUG"
            case warning = "WARN"
            case error = "ERROR"
            case socratic = "SOCRATIC"
        }

        public var formattedTime: String {
            let df = DateFormatter()
            df.dateFormat = "HH:mm:ss.SSS"
            return df.string(from: timestamp)
        }
    }

    @Published public private(set) var recentLogs: [LogEntry] = []
    
    private let logFileURL: URL
    private let fileHandle: FileHandle?

    private init() {
        let logsDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".sciencebowllearner/logs")
        try? FileManager.default.createDirectory(at: logsDir, withIntermediateDirectories: true)
        
        self.logFileURL = logsDir.appendingPathComponent("app.log")
        if !FileManager.default.fileExists(atPath: logFileURL.path) {
            FileManager.default.createFile(atPath: logFileURL.path, contents: nil)
        }
        self.fileHandle = try? FileHandle(forWritingTo: logFileURL)
        fileHandle?.seekToEndOfFile()

        log(.info, category: "System", "AppLogger initialized. Log file: \(logFileURL.path)")
    }

    public func log(_ level: LogEntry.Level, category: String, _ message: String) {
        let entry = LogEntry(timestamp: Date(), level: level, category: category, message: message)
        
        // Keep last 200 logs in memory for UI viewing
        recentLogs.append(entry)
        if recentLogs.count > 200 {
            recentLogs.removeFirst(recentLogs.count - 200)
        }

        // Write to persistent log file
        let line = "[\(entry.formattedTime)] [\(entry.level.rawValue)] [\(category)] \(message)\n"
        if let data = line.data(using: .utf8) {
            fileHandle?.write(data)
        }

        print("[\(category)] \(entry.level.rawValue): \(message)")
    }

    public func clearLogs() {
        recentLogs.removeAll()
    }
}
