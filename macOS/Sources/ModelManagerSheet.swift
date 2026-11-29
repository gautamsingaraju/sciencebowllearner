import SwiftUI

struct ModelManagerSheet: View {
    @ObservedObject var downloadManager = ModelDownloadManager.shared
    @ObservedObject var llm = LocalLLMManager.shared
    @Environment(\.dismiss) private var dismiss
    
    @State private var customURL: String = ""
    @State private var customFilename: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading) {
                    Text("Model Downloader & VRAM Manager")
                        .font(.title2).fontWeight(.bold)
                    Text("Models download directly into ~/models/ and load into Apple Silicon Metal GPU VRAM")
                        .font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }

            Divider()

            // Active Loaded Model Status Card
            HStack(spacing: 12) {
                Image(systemName: llm.isLoaded ? "cpu.fill" : "cpu")
                    .font(.system(size: 24))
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
            .padding()
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(8)

            Text("CURATED REASONING & AUDIO MODELS").font(.caption).fontWeight(.bold).foregroundColor(.secondary)

            // Available Curated Models
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(CuratedModelRegistry.shared.availableModels) { item in
                        let isDownloaded = downloadManager.isModelDownloaded(item)
                        let isDownloading = downloadManager.isDownloading[item.id] ?? false
                        let progress = downloadManager.downloadProgress[item.id] ?? 0.0
                        let speed = downloadManager.downloadSpeedString[item.id] ?? ""
                        let isCurrentlyLoaded = llm.isLoaded && (llm.activeModel?.name == item.destinationFilename)

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack {
                                        Text(item.name).fontWeight(.semibold)
                                        if item.isReasoning {
                                            Text("Reasoning")
                                                .font(.caption2).fontWeight(.bold)
                                                .padding(.horizontal, 6).padding(.vertical, 2)
                                                .background(Color.orange.opacity(0.2))
                                                .foregroundColor(.orange)
                                                .cornerRadius(4)
                                        }
                                    }
                                    Text(item.description)
                                        .font(.caption).foregroundColor(.secondary)
                                }

                                Spacer()

                                Text(item.sizeDescription)
                                    .font(.caption).foregroundColor(.secondary)

                                // Actions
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
                                            if isCurrentlyLoaded {
                                                Button("Unload") {
                                                    llm.unloadModel()
                                                }
                                                .buttonStyle(.borderedProminent)
                                                .tint(.red)
                                            } else {
                                                Button("Load into VRAM") {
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
                                            Text("Installed")
                                                .font(.caption).fontWeight(.semibold).foregroundColor(.green)
                                        }

                                        Button(action: { downloadManager.deleteModel(item: item) }) {
                                            Image(systemName: "trash")
                                                .foregroundColor(.secondary)
                                        }
                                        .buttonStyle(.plain)
                                        .help("Delete model file")
                                    }
                                } else {
                                    Button(action: { downloadManager.startDownload(item: item) }) {
                                        Label("Download", systemImage: "arrow.down.circle")
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                        .padding(12)
                        .background(Color(NSColor.controlBackgroundColor).opacity(0.5))
                        .cornerRadius(6)
                    }
                }
            }

            Divider()

            // Custom HuggingFace GGUF URL Downloader
            VStack(alignment: .leading, spacing: 6) {
                Text("DOWNLOAD CUSTOM GGUF MODEL").font(.caption).fontWeight(.bold).foregroundColor(.secondary)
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
        }
        .padding(20)
        .frame(minWidth: 720, minHeight: 540)
    }
}
