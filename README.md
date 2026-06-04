# Top Up Lah iOS 🇸🇬

> Native iOS app for tracking Singapore restaurant stored-value balances.
> Uses Apple Vision framework for OCR + on-device LLM (Qwen3-8B) for parsing.

The **web version** lives in a separate repo: [yuanfengli168/top-up-lah](https://github.com/yuanfengli168/top-up-lah).
This iOS app is a native rewrite for iPhone 15 Pro+ that runs **fully on-device, no servers, no API costs**.

## Why a separate iOS app?

| | Web (Tesseract) | iOS (Vision + MLX) |
|---|---|---|
| OCR accuracy | ~70% (Tesseract) | **~99% (Apple Vision)** |
| LLM hosting | Needs Ollama server | **On-device (Apple Neural Engine)** |
| Cost to user | $0 | $0 (free) or $4.99/mo for cloud API |
| Offline | Yes (web), no (LLM) | **Yes (everything)** |
| Privacy | Receipts → Ollama server | **100% on-device** |
| Speed | Network round-trip | 8-12 tok/s on A17 Pro |

## Tech Stack

- **Language**: Swift 6
- **UI**: SwiftUI (iOS 17+)
- **OCR**: Apple Vision framework (`VNRecognizeTextRequest`)
- **LLM**: MLX (Apple's framework) + Hugging Face's `MLXLLM` Swift wrapper
- **Storage**: CloudKit (free sync via Apple ID) or local Core Data
- **Camera**: AVFoundation
- **Build**: Xcode 16+ (macOS 15+)
- **Min target**: iOS 17, iPhone 15 Pro / 16 recommended

## Architecture

```
┌────────────────────────────────────────┐
│ TopUpLah.app (SwiftUI)                 │
│                                        │
│  ┌──────────┐   ┌──────────────────┐   │
│  │ Camera   │──▶│ Apple Vision     │   │
│  │ AVFound. │   │ VNRecognizeText   │   │
│  └──────────┘   └────────┬─────────┘   │
│                          │             │
│                          ▼             │
│                 ┌──────────────────┐   │
│                 │ MLX              │   │
│                 │ Qwen3-8B-INT4    │   │
│                 │ (default)        │   │
│                 │                  │   │
│                 │ Pluggable:       │   │
│                 │  - Phi-3.5-mini  │   │
│                 │  - Llama-3.1-8B  │   │
│                 │  - GPT-4o (paid) │   │
│                 └────────┬─────────┘   │
│                          │             │
│                          ▼             │
│                 ┌──────────────────┐   │
│                 │ CloudKit         │   │
│                 │ (or local only)  │   │
│                 └──────────────────┘   │
└────────────────────────────────────────┘
```

## Project Structure (planned)

```
top-up-lah-ios/
├── README.md
├── LICENSE
├── TopUpLah.xcodeproj/        # Xcode project
├── TopUpLah/
│   ├── App/
│   │   ├── TopUpLahApp.swift  # @main entry point
│   │   └── AppState.swift     # Global state (ObservableObject)
│   ├── Models/
│   │   ├── Card.swift         # Stored-value card
│   │   ├── HistoryEntry.swift # Top-up / spend record
│   │   └── OcrResult.swift    # OCR + LLM result
│   ├── Views/
│   │   ├── DashboardView.swift
│   │   ├── AddCardView.swift
│   │   ├── CardDetailView.swift
│   │   └── ModelPickerView.swift
│   ├── Services/
│   │   ├── OCRService.swift       # Apple Vision wrapper
│   │   ├── LLMService.swift       # MLX wrapper, model loading
│   │   ├── StorageService.swift   # CloudKit + local cache
│   │   └── ModelManager.swift     # Download/manage LLM models
│   ├── Resources/
│   │   ├── Assets.xcassets
│   │   └── Info.plist
│   └── Utilities/
└── TopUpLahTests/
```

## Development Status

🚧 **Early stage — not yet started.** This repo is currently just a planning document.

### Roadmap

- [ ] Set up Xcode project (SwiftUI app, iOS 17+)
- [ ] Implement Apple Vision OCR pipeline (camera → text)
- [ ] Integrate MLX + Qwen3-8B-INT4
- [ ] Build SwiftUI views (Dashboard, Add Card, Detail)
- [ ] CloudKit sync
- [ ] Model picker UI (download alternative LLMs)
- [ ] Optional: cloud API integration (GPT-4o, Claude) for paid tier
- [ ] TestFlight beta
- [ ] App Store submission

## Setup (when we start coding)

Requires:
- macOS 15+ with Xcode 16+
- iPhone 15 Pro / 16 for testing (older iPhones work but slower)
- Apple Developer account ($99/yr for App Store; free for TestFlight)

## References

- [Apple Vision Framework](https://developer.apple.com/documentation/vision)
- [MLX (Apple's ML framework)](https://github.com/ml-explore/mlx)
- [MLXLLM Swift wrapper](https://github.com/ml-explore/mlx-swift-examples)
- [Qwen3-8B-INT4 (MLX format)](https://huggingface.co/mlx-community/Qwen3-8B-Instruct-4bit)
- [CloudKit docs](https://developer.apple.com/documentation/cloudkit)

## License

TBD — likely MIT to match the web app.
