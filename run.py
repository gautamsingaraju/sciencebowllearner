#!/usr/bin/env python3
"""
Science Bowl Socratic Learner — Zero-Dev-Setup Cross-Platform Launcher.
Works on macOS, Windows, and Linux.

1. Automatically ensures dependencies are present (auto-provisions lightweight venv if needed).
2. Spawns the local web server and local model runner.
3. Automatically opens the user's default web browser to http://localhost:8000.
"""

from __future__ import annotations
import os
import sys
import subprocess
import threading
import time
import webbrowser
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent

def check_and_bootstrap_env():
    # If already running inside virtualenv with langgraph installed, proceed
    try:
        import langgraph
        import soundfile
        import onnxruntime
        return sys.executable
    except ImportError:
        pass

    # Check if .kokoro-env or .venv exists with dependencies
    venv_python_candidates = [
        ROOT_DIR / ".kokoro-env" / "bin" / "python",
        ROOT_DIR / ".kokoro-env" / "Scripts" / "python.exe",
        ROOT_DIR / ".venv" / "bin" / "python",
        ROOT_DIR / ".venv" / "Scripts" / "python.exe",
    ]
    for candidate in venv_python_candidates:
        if candidate.exists():
            test_cmd = [str(candidate), "-c", "import langgraph"]
            if subprocess.run(test_cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0:
                return str(candidate)

    # Auto-install dependencies if uv or pip is available
    print("Preparing Science Bowl Socratic Learner environment (one-time setup)...")
    try:
        subprocess.run([sys.executable, "-m", "pip", "install", "-q", "langgraph", "langchain-core", "kokoro-onnx", "soundfile"], check=True)
        return sys.executable
    except Exception as e:
        print(f"Notice: Running with available standard environment ({e})")
        return sys.executable

def main():
    os.chdir(str(ROOT_DIR))
    python_bin = check_and_bootstrap_env()

    # If this script wasn't called by the bootstrapped python, re-exec
    if os.path.abspath(sys.executable) != os.path.abspath(python_bin):
        os.execv(python_bin, [python_bin, str(ROOT_DIR / "run.py")])

    print("==========================================================")
    print("   Science Bowl Socratic Learner (Python + LangGraph)")
    print("==========================================================")

    # Start server in background thread
    from server.app import run_server, find_free_port
    port = find_free_port(8000)

    server_thread = threading.Thread(target=run_server, args=(port,), daemon=True)
    server_thread.start()

    url = f"http://localhost:{port}/"
    print(f"✓ Opening Web Interface at {url}")

    def open_browser():
        time.sleep(0.5)
        webbrowser.open(url)

    threading.Thread(target=open_browser, daemon=True).start()

    try:
        while True:
            time.sleep(1)
    except KeyboardInterrupt:
        print("\nShutting down Science Bowl Learner.")

if __name__ == "__main__":
    main()
