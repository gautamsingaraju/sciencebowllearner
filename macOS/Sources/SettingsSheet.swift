import SwiftUI

/// Dedicated Application Settings Page covering:
/// 1. Reasoning LLM (downloading, VRAM load/unload, active selection, auto-load toggle)
/// 2. Audio & Speech Synthesis (Kokoro-82M neural TTS vs native Apple voice, volume, speed)
/// 3. Speech-to-Text Dictation (Apple Neural STT vs Whisper, acoustic sensitivity)
/// 4. Competition & Socratic Rules (attempt limits, timer, auto-advance speed)
struct SettingsSheet: View {
    @ObservedObject var downloadManager = ModelDownloadManager.shared
    @ObservedObject var llm = LocalLLMManager.shared
    @ObservedObject var voice = VoiceInputManager.shared
    @ObservedObject var speech = SpeechManager.shared
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: SettingsTab = .models
    @State private var customURL: String = ""
    @State private var customFilename: String = ""

    enum SettingsTab: String, CaseIterable, Identifiable {
        case models = "Models & VRAM"
        case speech = "Audio & STT"
        case gameplay = "Game Rules"

        var id: String { rawValue }
        var icon: String {
            switch self {
            case .models: return "cpu"
            case .speech: return "waveform"
            case .gameplay: return "slider.horizontal.3"
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                HStack(spacing: 10) {
                    Image(systemName: "gearshape.fill")
                        .font(.title2)
                        .foregroundColor(.blue)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Settings")
                            .font(.title2).fontWeight(.bold)
                        Text("Configure Local Models, Audio Engines, and Competition Pacing")
                            .font(.caption).foregroundColor(.secondary)
                    }
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding()
            .background(Color(NSColor.windowBackgroundColor))
            .overlay(Divider(), alignment: .bottom)

            // Error or Status Notification Banner
            if let error = downloadManager.errorMessage {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                    Text(error)
                        .font(.caption).fontWeight(.medium)
                        .foregroundColor(.red)
                    Spacer()
                    Button("Dismiss") { downloadManager.errorMessage = nil }
                        .buttonStyle(.plain)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.red.opacity(0.12))
            } else if let note = downloadManager.recentNotification {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundColor(.blue)
                    Text(note)
                        .font(.caption).fontWeight(.medium)
                        .foregroundColor(.primary)
                    Spacer()
                    Button("Dismiss") { downloadManager.recentNotification = nil }
                        .buttonStyle(.plain)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.blue.opacity(0.12))
            }

            // Segmented Picker
            Picker("Settings Section", selection: $selectedTab) {
                ForEach(SettingsTab.allCases) { tab in
                    Label(tab.rawValue, systemImage: tab.icon).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.vertical, 12)

            Divider()

            // Content Body
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch selectedTab {
                    case .models:
                        modelsSection
                    case .speech:
                        speechSection
                    case .gameplay:
                        gameplaySection
                    }
                }
                .padding(20)
            }
        }
        .frame(minWidth: 760, idealWidth: 840, maxWidth: 900, minHeight: 560, idealHeight: 640)
    }

    // MARK: - Models Section
    private var modelsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Active Engine Card
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: llm.isLoaded ? "cpu.fill" : "cpu")
                        .font(.title)
                        .foregroundColor(llm.isLoaded ? .green : .secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(llm.isLoaded ? "ACTIVE IN METAL VRAM" : "VRAM STATUS")
                            .font(.caption2).fontWeight(.bold).foregroundColor(.secondary)
                        Text(llm.statusMessage)
                            .font(.subheadline).fontWeight(.medium)
                    }
                    Spacer()
                    if llm.isLoaded {
                        Button("Unload Model (Free VRAM)") {
                            llm.unloadModel()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                    }
                }

                Divider()

                Toggle("Automatically load model into VRAM on app launch", isOn: $llm.autoLoadOnStartup)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(14)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(8)

            // Active Model Picker
            if !llm.discoveredModels.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("ACTIVE MODEL TO RUN").font(.caption).fontWeight(.bold).foregroundColor(.secondary)
                        Spacer()
                        if let active = llm.activeModel {
                            let isDefault = (llm.defaultModelFilename == active.name)
                            Button(action: {
                                llm.setDefaultModel(filename: active.name)
                            }) {
                                HStack(spacing: 4) {
                                    Image(systemName: isDefault ? "star.fill" : "star")
                                        .foregroundColor(isDefault ? .yellow : .secondary)
                                    Text(isDefault ? "Default Model (Runs on Startup)" : "Set as Default Model")
                                        .font(.caption2).fontWeight(.medium)
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .help("Mark this active model as the default to run at startup")
                        }
                    }

                    HStack {
                        Picker("", selection: Binding(
                            get: { llm.activeModel?.id ?? "" },
                            set: { id in
                                if let selected = llm.discoveredModels.first(where: { $0.id == id }) {
                                    llm.activeModel = selected
                                    Task { await llm.loadModel(model: selected) }
                                }
                            }
                        )) {
                            ForEach(llm.discoveredModels) { model in
                                let isDef = (llm.defaultModelFilename == model.name)
                                Text(model.name + (model.isReasoningModel ? " [Reasoning]" : "") + (isDef ? " ★" : "")).tag(model.id)
                            }
                        }
                        .pickerStyle(.menu)

                        if !llm.isLoaded, let active = llm.activeModel {
                            Button("Load into VRAM") {
                                Task { await llm.loadModel(model: active) }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.blue)
                        }
                    }
                }
                .padding(14)
                .background(Color(NSColor.controlBackgroundColor).opacity(0.6))
                .cornerRadius(8)
            }

            // Available Curated Models
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("DEFAULT MODELS (~/models/defaultmodels.cfg)").font(.caption).fontWeight(.bold).foregroundColor(.secondary)
                    Spacer()
                    Button("Download All Missing Defaults") {
                        downloadManager.downloadAllMissingDefaultModels()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                ForEach(CuratedModelRegistry.shared.availableModels) { item in
                    let _ = downloadManager.downloadedStateVersion
                    let isDownloaded = downloadManager.isModelDownloaded(item)
                    let isDownloading = downloadManager.isDownloading[item.id] ?? false
                    let progress = downloadManager.downloadProgress[item.id] ?? 0.0
                    let speed = downloadManager.downloadSpeedString[item.id] ?? ""
                    let isCurrentlyLoaded = llm.isLoaded && (llm.activeModel?.name == item.destinationFilename)

                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(item.name).fontWeight(.semibold)
                                if item.isReasoning {
                                    Text("Reasoning")
                                        .font(.caption2).fontWeight(.bold)
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(Color.orange.opacity(0.2))
                                        .foregroundColor(.orange)
                                        .cornerRadius(4)
                                } else if item.destinationFilename.contains("whisper") || item.destinationFilename.contains("ggml") {
                                    Text("Whisper STT")
                                        .font(.caption2).fontWeight(.bold)
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(Color.purple.opacity(0.2))
                                        .foregroundColor(.purple)
                                        .cornerRadius(4)
                                } else if item.destinationFilename.contains("onnx") {
                                    Text("Kokoro Audio")
                                        .font(.caption2).fontWeight(.bold)
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(Color.blue.opacity(0.2))
                                        .foregroundColor(.blue)
                                        .cornerRadius(4)
                                }
                            }
                            Text(item.description)
                                .font(.caption).foregroundColor(.secondary)
                        }

                        Spacer()

                        Text(item.sizeDescription)
                            .font(.caption).foregroundColor(.secondary)
                            .padding(.trailing, 8)

                        if isDownloading {
                            VStack(alignment: .trailing, spacing: 2) {
                                ProgressView(value: progress)
                                    .frame(width: 100)
                                Text(speed.isEmpty ? "\(Int(progress * 100))%" : "\(Int(progress * 100))% • \(speed)")
                                    .font(.caption2).foregroundColor(.secondary)
                            }
                        } else if isDownloaded {
                            HStack(spacing: 8) {
                                if item.destinationFilename.hasSuffix(".gguf") {
                                    let isDefault = (llm.defaultModelFilename == item.destinationFilename)
                                    Button(action: {
                                        llm.setDefaultModel(filename: item.destinationFilename)
                                    }) {
                                        HStack(spacing: 4) {
                                            Image(systemName: isDefault ? "star.fill" : "star")
                                                .foregroundColor(isDefault ? .yellow : .secondary)
                                            Text(isDefault ? "Default" : "Make Default")
                                                .font(.caption2)
                                        }
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                    .help("Set this model as the default to run at launch")

                                    if isCurrentlyLoaded {
                                        Button("Unload") {
                                            llm.unloadModel()
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(.red)
                                    } else {
                                        Button("Select & Run") {
                                            let modelPath = downloadManager.modelsDirectory.appendingPathComponent(item.destinationFilename)
                                            let modelInfo = LocalModelInfo(
                                                id: modelPath.path,
                                                name: item.destinationFilename,
                                                path: modelPath,
                                                sizeBytes: 0,
                                                isReasoningModel: item.isReasoning
                                            )
                                            Task { await llm.loadModel(model: modelInfo) }
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(.blue)
                                    }
                                } else {
                                    Text("Downloaded")
                                        .font(.caption).fontWeight(.semibold).foregroundColor(.green)
                                }

                                Button(action: { downloadManager.deleteModel(item: item) }) {
                                    Image(systemName: "trash")
                                        .foregroundColor(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help("Delete model file from ~/models/")
                            }
                        } else {
                            Button(action: { downloadManager.startDownload(item: item) }) {
                                Label("Download", systemImage: "arrow.down.circle")
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(12)
                    .background(Color(NSColor.controlBackgroundColor).opacity(0.5))
                    .cornerRadius(6)
                }
            }

            // Custom GGUF Downloader
            VStack(alignment: .leading, spacing: 8) {
                Text("DOWNLOAD CUSTOM MODEL FROM HUGGINGFACE").font(.caption).fontWeight(.bold).foregroundColor(.secondary)
                HStack {
                    TextField("https://huggingface.co/.../model.gguf", text: $customURL)
                        .textFieldStyle(.roundedBorder)
                    TextField("filename.gguf", text: $customFilename)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 160)
                    Button("Download") {
                        guard let url = URL(string: customURL.trimmingCharacters(in: .whitespaces)),
                              !customFilename.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                        let item = ModelDownloadItem(
                            id: UUID().uuidString,
                            name: customFilename,
                            description: "Custom GGUF Model",
                            sizeDescription: "Custom",
                            downloadURL: url,
                            destinationFilename: customFilename,
                            isReasoning: true
                        )
                        downloadManager.startDownload(item: item)
                        customURL = ""
                        customFilename = ""
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(customURL.isEmpty || customFilename.isEmpty)
                }
            }
            .padding(14)
            .background(Color(NSColor.controlBackgroundColor).opacity(0.4))
            .cornerRadius(8)
        }
    }

    // MARK: - Speech Section
    private var speechSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            // TTS Settings
            VStack(alignment: .leading, spacing: 10) {
                Text("TEXT-TO-SPEECH (QUESTION MODERATOR)").font(.caption).fontWeight(.bold).foregroundColor(.secondary)
                HStack {
                    Image(systemName: "speaker.wave.3.fill")
                        .font(.title2)
                        .foregroundColor(.blue)
                    VStack(alignment: .leading) {
                        Text("Moderator Voice Engine")
                            .fontWeight(.medium)
                        Text(speech.kokoroStatus)
                            .font(.caption).foregroundColor(.secondary)
                    }
                }
            }
            .padding(14)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(8)

            // STT Dictation Settings
            VStack(alignment: .leading, spacing: 10) {
                Text("SPEECH-TO-TEXT (STUDENT VOICE INPUT)").font(.caption).fontWeight(.bold).foregroundColor(.secondary)
                Toggle("Always-Listening Hands-Free Mode", isOn: $voice.isHandsFreeEnabled)
                    .help("Keeps the microphone ready after question readouts")

                Divider()

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Phonetic Normalization")
                            .font(.subheadline).fontWeight(.medium)
                        Text("Automatically maps homophones (e.g. 'see' -> 'Z', 'I have' -> 'Half', 'double u' -> 'W')")
                            .font(.caption).foregroundColor(.secondary)
                    }
                    Spacer()
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundColor(.green)
                }
            }
            .padding(14)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(8)
        }
    }

    // MARK: - Gameplay Section
    private var gameplaySection: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text("COMPETITION & ATTEMPT LIMITS").font(.caption).fontWeight(.bold).foregroundColor(.secondary)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("3-Chance Policy")
                            .font(.subheadline).fontWeight(.medium)
                        Text("Provides progressive Socratic hints on turns 1 and 2, then reveals the answer and advances on turn 3.")
                            .font(.caption).foregroundColor(.secondary)
                    }
                    Spacer()
                    Text("3 Attempts Max")
                        .font(.caption).fontWeight(.bold).foregroundColor(.blue)
                }

                Divider()

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Toss-Up & Buzz Scoring")
                            .font(.subheadline).fontWeight(.medium)
                        Text("+4 points per correct answer • 1.5x speed streak multiplier at 3+ streak • -4 points for early buzz interrupt penalty.")
                            .font(.caption).foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("Reset Score") {
                        ScoreEngine.shared.resetSessionScore()
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(14)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(8)
        }
    }
}
