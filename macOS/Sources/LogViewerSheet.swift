import SwiftUI

struct LogViewerSheet: View {
    @ObservedObject var logger = AppLogger.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Application Logs & Telemetry")
                        .font(.title2).fontWeight(.bold)
                    Text("Live events from Kokoro TTS, Local LLM Inference, and Socratic Engine")
                        .font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Button("Clear") { logger.clearLogs() }
                    .buttonStyle(.bordered)
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(logger.recentLogs) { entry in
                            HStack(alignment: .top, spacing: 8) {
                                Text(entry.formattedTime)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(.secondary)

                                Text(entry.level.rawValue)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 4).padding(.vertical, 2)
                                    .background(colorForLevel(entry.level).opacity(0.2))
                                    .foregroundColor(colorForLevel(entry.level))
                                    .cornerRadius(3)

                                Text("[\(entry.category)]")
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundColor(.blue)

                                Text(entry.message)
                                    .font(.system(size: 11, design: .monospaced))
                                    .lineLimit(nil)
                                Spacer()
                            }
                            .id(entry.id)
                        }
                    }
                    .padding(8)
                }
                .background(Color(NSColor.textBackgroundColor))
                .cornerRadius(6)
                .onChange(of: logger.recentLogs.count) {
                    if let last = logger.recentLogs.last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
        }
        .padding(20)
        .frame(minWidth: 780, minHeight: 480)
    }

    private func colorForLevel(_ level: AppLogger.LogEntry.Level) -> Color {
        switch level {
        case .info: return .blue
        case .debug: return .gray
        case .warning: return .orange
        case .error: return .red
        case .socratic: return .purple
        }
    }
}
