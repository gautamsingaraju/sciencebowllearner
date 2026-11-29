#!/bin/bash
# Standalone model downloader for Science Bowl Socratic Learner
# Downloads verified GGUF reasoning models and Kokoro TTS into ~/models/

set -e

MODELS_DIR="$HOME/models"
mkdir -p "$MODELS_DIR"

echo "=========================================================="
echo "   Science Bowl Learner: Model Downloader for macOS"
echo "=========================================================="
echo "Target Directory: $MODELS_DIR"
echo ""

download_file() {
    local url="$1"
    local dest="$MODELS_DIR/$2"
    local desc="$3"

    if [ -f "$dest" ] && [ -s "$dest" ]; then
        echo "✓ Already downloaded: $2 ($desc)"
    else
        echo "⬇️ Downloading: $2 ($desc)..."
        curl -L -C - --progress-bar "$url" -o "$dest"
        echo "✓ Complete: $dest"
    fi
    echo ""
}

show_menu() {
    echo "Select models to download to $MODELS_DIR:"
    echo "  1) Kokoro-82M Voice Weights (ONNX + Voices) (~315 MB) [Required for Neural TTS]"
    echo "  2) DeepSeek-R1 Distill Qwen 1.5B Q4_K_M (~1.1 GB)     [Fast STEM Reasoning]"
    echo "  3) Qwen 2.5 Coder 1.5B Instruct Q4_K_M (~1.0 GB)       [Fast Math / Logic]"
    echo "  4) DeepSeek-R1 Distill Qwen 7B Q4_K_M (~4.7 GB)       [High-Precision STEM Reasoning]"
    echo "  5) Download Recommended Bundle (Kokoro-82M + DeepSeek-R1 1.5B)"
    echo "  6) Exit"
    echo ""
    read -p "Enter choice [1-6]: " choice

    case $choice in
        1)
            download_file "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files/kokoro-v0_19.onnx" "kokoro-v0_19.onnx" "Kokoro 82M ONNX"
            download_file "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files/voices.bin" "voices.bin" "Kokoro Voice Profiles"
            ;;
        2)
            download_file "https://huggingface.co/bartowski/DeepSeek-R1-Distill-Qwen-1.5B-GGUF/resolve/main/DeepSeek-R1-Distill-Qwen-1.5B-Q4_K_M.gguf" "DeepSeek-R1-Distill-Qwen-1.5B-Q4_K_M.gguf" "DeepSeek-R1 1.5B Reasoning"
            ;;
        3)
            download_file "https://huggingface.co/Qwen/Qwen2.5-Coder-1.5B-Instruct-GGUF/resolve/main/qwen2.5-coder-1.5b-instruct-q4_k_m.gguf" "qwen2.5-coder-1.5b-instruct-q4_k_m.gguf" "Qwen 2.5 Coder 1.5B"
            ;;
        4)
            download_file "https://huggingface.co/bartowski/DeepSeek-R1-Distill-Qwen-7B-GGUF/resolve/main/DeepSeek-R1-Distill-Qwen-7B-Q4_K_M.gguf" "DeepSeek-R1-Distill-Qwen-7B-Q4_K_M.gguf" "DeepSeek-R1 7B Reasoning"
            ;;
        5)
            download_file "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files/kokoro-v0_19.onnx" "kokoro-v0_19.onnx" "Kokoro 82M ONNX"
            download_file "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files/voices.bin" "voices.bin" "Kokoro Voice Profiles"
            download_file "https://huggingface.co/bartowski/DeepSeek-R1-Distill-Qwen-1.5B-GGUF/resolve/main/DeepSeek-R1-Distill-Qwen-1.5B-Q4_K_M.gguf" "DeepSeek-R1-Distill-Qwen-1.5B-Q4_K_M.gguf" "DeepSeek-R1 1.5B Reasoning"
            ;;
        6)
            echo "Done."
            exit 0
            ;;
        *)
            echo "Invalid option."
            ;;
    esac
}

# If arguments passed, allow non-interactive CLI usage:
if [ "$1" = "kokoro" ]; then
    download_file "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files/kokoro-v0_19.onnx" "kokoro-v0_19.onnx" "Kokoro 82M ONNX"
    download_file "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files/voices.bin" "voices.bin" "Kokoro Voice Profiles"
elif [ "$1" = "deepseek1.5b" ]; then
    download_file "https://huggingface.co/bartowski/DeepSeek-R1-Distill-Qwen-1.5B-GGUF/resolve/main/DeepSeek-R1-Distill-Qwen-1.5B-Q4_K_M.gguf" "DeepSeek-R1-Distill-Qwen-1.5B-Q4_K_M.gguf" "DeepSeek-R1 1.5B Reasoning"
elif [ "$1" = "bundle" ]; then
    download_file "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files/kokoro-v0_19.onnx" "kokoro-v0_19.onnx" "Kokoro 82M ONNX"
    download_file "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files/voices.bin" "voices.bin" "Kokoro Voice Profiles"
    download_file "https://huggingface.co/bartowski/DeepSeek-R1-Distill-Qwen-1.5B-GGUF/resolve/main/DeepSeek-R1-Distill-Qwen-1.5B-Q4_K_M.gguf" "DeepSeek-R1-Distill-Qwen-1.5B-Q4_K_M.gguf" "DeepSeek-R1 1.5B Reasoning"
else
    show_menu
fi
