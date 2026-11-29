import Foundation

public struct ModelDownloadItem: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let description: String
    public let sizeDescription: String
    public let downloadURL: URL
    public let destinationFilename: String
    public let isReasoning: Bool
}

public final class CuratedModelRegistry: @unchecked Sendable {
    public static let shared = CuratedModelRegistry()

    public let availableModels: [ModelDownloadItem] = [
        // 1. DeepSeek-R1 Distill Qwen 1.5B (Quantized Q4_K_M - Ultra lightweight, fast reasoning on any Mac)
        ModelDownloadItem(
            id: "deepseek-r1-1.5b",
            name: "DeepSeek-R1 Distill 1.5B (Q4_K_M)",
            description: "Fast reasoning model; ideal for swift Socratic feedback & battery efficiency.",
            sizeDescription: "~1.1 GB",
            downloadURL: URL(string: "https://huggingface.co/bartowski/DeepSeek-R1-Distill-Qwen-1.5B-GGUF/resolve/main/DeepSeek-R1-Distill-Qwen-1.5B-Q4_K_M.gguf")!,
            destinationFilename: "DeepSeek-R1-Distill-Qwen-1.5B-Q4_K_M.gguf",
            isReasoning: true
        ),

        // 2. Qwen 2.5 Coder 1.5B Instruct (Fast logic / math deduction)
        ModelDownloadItem(
            id: "qwen-2.5-coder-1.5b",
            name: "Qwen 2.5 Coder 1.5B (Q4_K_M)",
            description: "High-speed logic and mathematics model for quick turnarounds.",
            sizeDescription: "~1.0 GB",
            downloadURL: URL(string: "https://huggingface.co/Qwen/Qwen2.5-Coder-1.5B-Instruct-GGUF/resolve/main/qwen2.5-coder-1.5b-instruct-q4_k_m.gguf")!,
            destinationFilename: "qwen2.5-coder-1.5b-instruct-q4_k_m.gguf",
            isReasoning: true
        ),

        // 3. DeepSeek-R1 Distill Qwen 7B (Gold standard for Science Bowl STEM reasoning)
        ModelDownloadItem(
            id: "deepseek-r1-7b",
            name: "DeepSeek-R1 Distill 7B (Q4_K_M)",
            description: "Deep chain-of-thought STEM reasoning model for advanced physics and chemistry.",
            sizeDescription: "~4.7 GB",
            downloadURL: URL(string: "https://huggingface.co/bartowski/DeepSeek-R1-Distill-Qwen-7B-GGUF/resolve/main/DeepSeek-R1-Distill-Qwen-7B-Q4_K_M.gguf")!,
            destinationFilename: "DeepSeek-R1-Distill-Qwen-7B-Q4_K_M.gguf",
            isReasoning: true
        ),

        // 4. Kokoro-82M Neural Audio Model (ONNX)
        ModelDownloadItem(
            id: "kokoro-82m",
            name: "Kokoro-82M Voice Weights (ONNX)",
            description: "Neural TTS model weights for question reading.",
            sizeDescription: "~310 MB",
            downloadURL: URL(string: "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files/kokoro-v0_19.onnx")!,
            destinationFilename: "kokoro-v0_19.onnx",
            isReasoning: false
        ),

        // 5. OpenAI Whisper Base.en (GGUF for whisper.cpp / on-device STT)
        ModelDownloadItem(
            id: "whisper-base-en",
            name: "Whisper Base English (GGUF)",
            description: "Open-source OpenAI Whisper model for speech recognition.",
            sizeDescription: "~148 MB",
            downloadURL: URL(string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.en.bin")!,
            destinationFilename: "ggml-base.en.bin",
            isReasoning: false
        ),

        // 6. OpenAI Whisper Small.en (GGUF for whisper.cpp / high accuracy STEM STT)
        ModelDownloadItem(
            id: "whisper-small-en",
            name: "Whisper Small English (GGUF)",
            description: "High-accuracy OpenAI Whisper model for complex scientific terminology.",
            sizeDescription: "~466 MB",
            downloadURL: URL(string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small.en.bin")!,
            destinationFilename: "ggml-small.en.bin",
            isReasoning: false
        )
    ]
}
