import SwiftUI

struct WelcomeStartView: View {
    var onStartSession: () -> Void
    @ObservedObject var llm = LocalLLMManager.shared
    @ObservedObject var speech = SpeechManager.shared
    @State private var showLogs: Bool = false
    @State private var showSettings: Bool = false

    var body: some View {
        ZStack {
            // Background Subtle Glow
            LinearGradient(
                colors: [Color.black.opacity(0.85), Color(NSColor.windowBackgroundColor)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            // Top-right Settings Button for immediate configuration before session starts
            VStack {
                HStack {
                    Spacer()
                    Button(action: {
                        showSettings = true
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "gearshape.fill")
                            Text("Settings")
                        }
                        .font(.subheadline)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                    .help("Open Settings (Models, VRAM, Audio & STT)")
                }
                .padding()
                Spacer()
            }

            VStack(spacing: 28) {
                Spacer()

                // Hero Logo & Title
                VStack(spacing: 12) {
                    Image(systemName: "atom")
                        .font(.system(size: 72))
                        .foregroundStyle(
                            LinearGradient(colors: [.blue, .purple, .cyan], startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                        .shadow(color: .blue.opacity(0.4), radius: 12, x: 0, y: 6)

                    Text("Science Bowl Socratic Learner")
                        .font(.system(size: 32, weight: .bold))

                    Text("12,018 DOE National Science Bowl Competition Questions • Jane Street Socratic Inquiry")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                // Status Highlights Card
                HStack(spacing: 18) {
                    StatusCard(
                        icon: "brain.head.profile",
                        title: "Reasoning LLM",
                        status: llm.isLoaded ? "Ready in VRAM" : "Engine Standby",
                        color: llm.isLoaded ? .green : .orange
                    )

                    StatusCard(
                        icon: "waveform.circle.fill",
                        title: "Audio Engine",
                        status: "Kokoro-82M Neural",
                        color: .cyan
                    )

                    StatusCard(
                        icon: "books.vertical.fill",
                        title: "Question Corpus",
                        status: "12,018 Questions",
                        color: .purple
                    )
                }
                .padding(.horizontal)

                // Feature Highlights
                VStack(alignment: .leading, spacing: 8) {
                    FeatureCheckRow(text: "Jane Street adaptive Socratic scaffolding when you struggle (no answer spoilers)")
                    FeatureCheckRow(text: "Kokoro-82M reads questions and multiple-choice options W, X, Y, Z aloud")
                    FeatureCheckRow(text: "Multi-modal input: Type, Dictate Voice 🎙️, or Buzz in with Spacebar ⚡")
                }
                .padding(16)
                .background(Color(NSColor.controlBackgroundColor).opacity(0.6))
                .cornerRadius(10)
                .frame(maxWidth: 620)

                // Main CTA Button
                VStack(spacing: 12) {
                    Button(action: {
                        AppLogger.shared.log(.info, category: "UI", "User started training session from Welcome Screen.")
                        onStartSession()
                    }) {
                        HStack(spacing: 10) {
                            Text("Start Training Session")
                                .font(.title3).fontWeight(.bold)
                            Image(systemName: "arrow.right.circle.fill")
                                .font(.title3)
                        }
                        .frame(minWidth: 260)
                        .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                    .keyboardShortcut(.defaultAction)

                    HStack(spacing: 16) {
                        Button("Open Settings & Models") {
                            showSettings = true
                        }
                        .buttonStyle(.link)

                        Text("•").foregroundColor(.secondary)

                        Button("View System Logs") {
                            showLogs = true
                        }
                        .buttonStyle(.link)
                    }
                    .font(.caption)

                    // App Version & Build Number Info
                    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
                    let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Dev"
                    let commit = Bundle.main.infoDictionary?["GitCommit"] as? String ?? "local"
                    Text("Version \(version) (Build \(build) • \(commit))")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.secondary.opacity(0.8))
                }

                Spacer()
            }
            .padding()
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet()
        }
        .sheet(isPresented: $showLogs) {
            LogViewerSheet()
        }
        .onAppear {
            VoiceInputManager.shared.requestUpfrontPermissions()
        }
        .frame(minWidth: 940, minHeight: 650)
    }
}

struct StatusCard: View {
    let icon: String
    let title: String
    let status: String
    let color: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption2).fontWeight(.bold).foregroundColor(.secondary)
                Text(status).font(.subheadline).fontWeight(.semibold)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(8)
    }
}

struct FeatureCheckRow: View {
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(.green)
                .font(.subheadline)
            Text(text)
                .font(.subheadline)
                .foregroundColor(.primary)
            Spacer()
        }
    }
}
