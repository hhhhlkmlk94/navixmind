# NavixMind

**一款适用于 Android 的 AI 助手，支持本地代码执行和设备端推理。**

NavixMind 将 Python 3.10 运行时嵌入 APK，可完成多步骤任务、处理文件并自动执行工作流。云端可配置 OpenAI 兼容 API；本地推理支持导入 GGUF 模型，具体兼容性取决于设备和模型。

## Why NavixMind?

Current mobile AI apps run on a "remote runtime" model. They're great for chat, but fail when tasks require:
- **Iterative loops** — checking results and retrying with adjusted parameters
- **Local file manipulation** — without uploading to cloud sandboxes
- **Multi-step workflows** — combining multiple tools in sequence

NavixMind 使用 [Chaquopy](https://chaquo.com/chaquopy/) 在本机运行 Python，并由配置的 OpenAI 兼容模型或导入的本地模型协助执行任务。

### Example Use Cases

| Task | Cloud AI Apps | NavixMind |
|------|---------------|-----------|
| "Compress this video to under 25MB with best quality" | One-shot attempt, no feedback loop | Runs FFmpeg iteratively, adjusting bitrate until target is met |
| "Split this recording into 10-min MP3 segments and zip them" | Requires uploading huge files | Processes in-place, on-device |
| "Generate a PDF summary for each meeting tomorrow" | Cannot create/save files locally | Creates files directly on your phone |

## Architecture

```
┌──────────────────────────────────────────────────────────────┐
│                       Flutter UI                              │
│                 (Cyber-Clean dark theme)                       │
├──────────────────────────────────────────────────────────────┤
│                     Kotlin Bridge                              │
│            (MethodChannel / EventChannel)                      │
├──────────────┬───────────────────────────────────────────────┤
│ llama.cpp   │           Python 3.10 (Chaquopy)               │
│  Engine      │  ┌─────────────┐ ┌──────────┐ ┌───────────┐  │
│  (On-Device) │  │ ReAct Agent │ │  Tools   │ │ Libraries │  │
│  ┌─────────┐ │  │ OpenAI API  │ │ (Web,    │ │ (requests,│  │
│  │ llama   │◄├──┤   — or —   │ │  PDF,    │ │  pypdf,   │  │
│  │ .cpp    │ │  │ Local LLM  │ │  FFmpeg) │ │  pandas)  │  │
│  └─────────┘ │  └─────────────┘ └──────────┘ └───────────┘  │
├──────────────┴───────────────────────────────────────────────┤
│                   Native Tools (Flutter)                       │
│          FFmpeg  │  OCR (ML Kit)  │  File Sharing              │
└──────────────────────────────────────────────────────────────┘
```

**Key design decisions:**
- **Python runs inside the APK** — no server, no cloud dependency
- **Dual inference paths** — OpenAI-compatible API (cloud) or imported GGUF (on-device), user's choice
- **Native tools for performance** — FFmpeg runs on Flutter side
- **JSON-RPC bridge** — clean separation between Python logic and native execution
- **ReAct agent loop** — model reasons, acts, observes, repeats (works with both cloud and local models)

### Why Android Only (For Now)?

NavixMind relies on [Chaquopy](https://chaquo.com/chaquopy/) to embed a full Python runtime inside the APK. This technology is Android-specific.

The same architecture could work on iOS with slightly alternative approaches for embedding Python. Apple's App Store has different guidelines around code execution, so the path forward looks a bit different. Would be interesting to explore that as well.

## Features

- **Local AI** — import a GGUF model and run it on-device through llama.cpp
- **Cloud AI** — configure an OpenAI-compatible API endpoint and model ID
- **Interactive HTML & Games** — create fullscreen mobile-optimized games, apps, and animations with touch controls
- **Image Manipulation** — concat, overlay, resize, adjust, crop, grayscale, blur via image_compose
- **Video/Audio Processing** — crop, resize, extract audio, convert formats, adjust volume (FFmpeg)
- **Document Handling** — read/create PDFs, convert DOCX, Excel, PowerPoint
- **Web Integration** — fetch pages, headless browser for JS-heavy sites
- **Google Services** — Calendar and Gmail integration (optional)
- **Data Analysis** — pandas and matplotlib for data processing and visualization
- **Self-Improvement** — the agent can analyze successful workflows and update its own system prompt to handle similar requests better next time (opt-in, updates prompt file only — not the app binary)
- **Your Choice** — configure an OpenAI-compatible API, or import a local GGUF model

## On-Device LLM (Offline Mode)

NavixMind supports importing GGUF language models for on-device inference through llama.cpp. Import and model compatibility depend on the device and model; model downloads are not included in the app.

### Model Compatibility

No model catalog is bundled. Users choose and import a GGUF file; supported architecture, quantization, memory needs and performance depend on the selected model and device.

### How It Works

1. Import a user-provided GGUF file in Settings.
2. Load the selected model when needed; load time and performance vary by model and device.
3. Local inference uses the shared ReAct loop and tool bridge, subject to the selected model's capabilities.

### Architecture (Offline Path)

```text
User message → Flutter LocalLLMService → native llama.cpp inference
             → normalized model response → Python ReAct loop
             → tool bridge → response to user
```

Local model responses are normalized for the shared ReAct tool-use loop.

## Getting Started

### Prerequisites

- Android device (API 24+) — iOS support is possible in the future
- **Cloud mode:** API key (if required) and model ID for an OpenAI-compatible endpoint
- **Local mode:** Import a GGUF model from Settings. Model downloads are not included, and device compatibility varies.

### Installation

**Option A: Download APK**
- Get the latest APK from [GitHub Releases](https://github.com/alexandertaboriskiy/navixmind/releases)

**Option B: Google Play** (coming soon)
- Will be available once submitted to Play Store

**Option C: Build from source**

```bash
# Clone the repository
git clone https://github.com/alexandertaboriskiy/navixmind.git
cd navixmind

# Install Flutter dependencies
flutter pub get

# Build arm64 llama.cpp GPU/NPU/CPU runtime (Snapdragon toolchain image + Hexagon SDK required)
bash android/llama-native/build.sh

# Build debug APK
export JAVA_HOME="/path/to/jdk17"
flutter build apk --debug --target-platform android-arm64

# Install on connected device
adb install build/app/outputs/flutter-apk/app-debug.apk
```

### First Run

1. Launch NavixMind
2. Accept Terms of Service and Privacy Policy
3. Choose your AI mode:
   - **Cloud mode:** Configure an OpenAI-compatible API in Settings
   - **Offline mode:** Import a GGUF file from Settings
4. Start chatting!

## Configuration

Access Settings (gear icon) to configure:

| Setting | Description | Default |
|---------|-------------|---------|
| AI Mode | OpenAI-compatible cloud API or imported local model | Cloud |
| OpenAI-compatible model ID | User-configured model ID | — |
| On-Device Model | Imported GGUF file | — |
| Tool Timeout | Max seconds per tool execution | 30s |
| Max Steps | Reasoning steps before stopping | 50 |
| Max Tool Calls | Tool executions per query | 50 |
| Daily Token Limit | Token-use control | 100,000 |

## Project Structure

```
navixmind/
├── lib/                       # Flutter/Dart code
│   ├── app/                  # App setup, theme, routes
│   ├── core/
│   │   ├── bridge/           # Python↔Flutter JSON-RPC bridge
│   │   ├── models/           # Registry of user-imported on-device models
│   │   └── services/         # LocalLLMService, NativeToolExecutor, StorageService
│   └── features/             # UI screens (chat, settings, legal)
├── python/                    # Python agent code
│   └── navixmind/            # ReAct agent, tools, local LLM client
├── android/
│   ├── app/src/main/kotlin/  # Kotlin bridge and llama.cpp local inference
│   └── llama-native/         # llama.cpp JNI wrapper and native build scripts
├── test/                     # Dart tests
├── python/tests/             # Python tests
└── www/                      # Website (navixmind.ai)
```

## Tech Stack

| Layer | Technology |
|-------|------------|
| UI | Flutter 3.x |
| Python Runtime | Chaquopy |
| Cloud AI | OpenAI-compatible API |
| On-Device AI | Imported GGUF through llama.cpp (hardware support varies) |
| Video/Audio | FFmpeg Kit |
| Database | Isar |
| Secure Storage | Flutter Secure Storage |
| Local Models | User-imported GGUF files |

## Development

### Running Tests

```bash
# Flutter tests
flutter test

# Python tests
cd python && pytest
```

### Building Release

```bash
flutter build appbundle --release
```

### Debug Logging

```bash
adb logcat -s flutter,PythonBridge,NativeToolResponse
```

## Privacy & Data

See [Privacy Policy](https://navixmind.ai/privacy.html) for full details.

## Contributing

Contributions welcome! Please:

1. Fork the repository
2. Create a feature branch
3. Submit a pull request

For bugs or feature requests, [open an issue](https://github.com/alexandertaboriskiy/navixmind/issues).

## License

Apache 2.0 — see [LICENSE](LICENSE) for details.

## Links

- **Website:** [navixmind.ai](https://navixmind.ai)
- **Issues:** [GitHub Issues](https://github.com/alexandertaboriskiy/navixmind/issues)
- **Contact:** support@navixmind.ai
