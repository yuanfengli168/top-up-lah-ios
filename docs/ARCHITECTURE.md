# Top Up Lah iOS — Architecture & Roadmap

> Detailed design doc for the native iOS app. Mirrors `docs/DESIGN.md` from
> the web app but is iOS-specific.

## Goals

1. **Replace Tesseract** with Apple Vision (~99% OCR accuracy on receipts)
2. **Run Qwen3-8B on-device** via MLX (no server, no API cost)
3. **Ship to TestFlight** within ~3 months of active dev
4. **Optional paid tier** for cloud LLM API access (GPT-4o, Claude)

## Tech Stack

| Layer | Choice | Why |
|---|---|---|
| Language | Swift 6 | Modern, safe, fast |
| UI | SwiftUI | Apple's recommended, less code than UIKit |
| Min iOS | 17.0 | Stable SwiftUI APIs, broad device support |
| Recommended device | iPhone 15 Pro+ | 8GB RAM, A17 Pro, fast Neural Engine |
| OCR | Apple Vision (`VNRecognizeTextRequest`) | Free, on-device, multilingual, ~99% accurate |
| LLM | MLX + Qwen3-8B-INT4 | Best on-device multilingual model in 2026 |
| Storage | CloudKit (with local Core Data cache) | Free sync via Apple ID, offline-first |
| In-app purchase | StoreKit 2 | Modern Swift-native IAP API |
| Camera | AVFoundation | Direct control over capture quality |

## Core Models

### `Card.swift`

Mirrors the Firestore schema from the web app.

```swift
struct Card: Identifiable, Codable, Hashable {
    let id: UUID
    var storeName: String
    var balance: Int          // in cents (SGD)
    var bonusBalance: Int     // in cents
    var totalTopUp: Int       // in cents
    var totalBonus: Int       // in cents
    var totalSpent: Int       // in cents
    var currency: String      // "SGD"
    var expiryDate: Date?
    var lastUpdated: Date
    var lastScreenshotURL: String?  // CloudKit asset URL
    var createdAt: Date
}
```

### `HistoryEntry.swift`

```swift
struct HistoryEntry: Identifiable, Codable, Hashable {
    let id: UUID
    let cardId: UUID
    var type: EntryType      // .topup, .spend, .adjustment
    var amount: Int          // in cents
    var balanceAfter: Int    // in cents
    var note: String
    var screenshotURL: String?
    var ocrRawText: String?
    var date: Date

    enum EntryType: String, Codable {
        case topup, spend, adjustment
    }
}
```

### `OcrResult.swift`

```swift
struct OcrLine: Codable, Hashable {
    let text: String
    let boundingBox: CGRect      // normalized 0-1
    let confidence: Float        // 0-1
}

struct OcrResult: Codable {
    let lines: [OcrLine]
    let fullText: String
    let imageSize: CGSize
}
```

## OCR Pipeline (Apple Vision)

```swift
import Vision
import UIKit

enum OCRError: Error {
    case noCGImage
    case visionFailed
}

func recognizeText(in image: UIImage) async throws -> OcrResult {
    guard let cgImage = image.cgImage else { throw OCRError.noCGImage }

    return try await withCheckedThrowingContinuation { continuation in
        let request = VNRecognizeTextRequest { request, error in
            if let error = error {
                continuation.resume(throwing: error)
                return
            }
            guard let observations = request.results as? [VNRecognizedTextObservation] else {
                continuation.resume(throwing: OCRError.visionFailed)
                return
            }

            let lines: [OcrLine] = observations.compactMap { obs in
                guard let candidate = obs.topCandidates(1).first else { return nil }
                return OcrLine(
                    text: candidate.string,
                    boundingBox: obs.boundingBox,    // already normalized
                    confidence: candidate.confidence
                )
            }

            let fullText = lines.map(\.text).joined(separator: "\n")
            continuation.resume(returning: OcrResult(
                lines: lines,
                fullText: fullText,
                imageSize: CGSize(width: cgImage.width, height: cgImage.height)
            ))
        }

        request.recognitionLevel = .accurate          // not .fast
        request.usesLanguageCorrection = false        // receipts don't need spellcheck
        request.recognitionLanguages = ["en-US", "zh-Hans", "zh-Hant"]

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            continuation.resume(throwing: error)
        }
    }
}
```

**Performance**: ~200-500ms per receipt on iPhone 15 Pro.

## LLM Pipeline (MLX + Qwen3-8B)

### Model loading

```swift
import MLX
import MLXLLM
import MLXLMCommon

actor LLMService {
    private var model: LLMModel?
    private let modelId = "mlx-community/Qwen3-8B-Instruct-4bit"

    func load() async throws {
        if model != nil { return }
        let config = ModelConfiguration(id: modelId)
        model = try await LLMModelFactory.shared.load(configuration: config)
    }

    func parseReceipt(_ ocr: OcrResult) async throws -> ParsedReceipt {
        try await load()
        guard let model = model else { throw LLMError.notLoaded }

        let prompt = buildPrompt(ocr: ocr)
        let result = try await model.generate(
            prompt: prompt,
            parameters: .init(
                temperature: 0.1,   // deterministic
                topP: 0.9,
                maxTokens: 512
            )
        )
        return try parseJSON(result.output)
    }

    private func buildPrompt(ocr: OcrResult) -> String {
        let formattedLines = ocr.lines.enumerated().map { (i, line) in
            "L\(String(format: "%03d", i)): \(line.text)"
        }.joined(separator: "\n")

        return """
        <|im_start|>system
        You are a receipt parser for Singapore restaurant stored-value cards.

        Extract these fields from the OCR text:
        - storeName: restaurant name (e.g., "Qin Ji Rougamo")
        - balance: REMAINING stored-value balance in dollars (e.g., 94.56)
        - bonusBalance: bonus/free credit balance in dollars
        - currency: "SGD" by default
        - expiryDate: ISO date string if shown, else null
        - confidence: 0.0 to 1.0
        - reasoning: brief 1-sentence explanation

        CRITICAL RULES:
        1. "balance" is the REMAINING value, NOT the charge/total paid.
           "Grand Total" / "Sub Total" / "GST" are NEVER the balance.
        2. Prefer the LAST "Balance:" line if multiple shown.
        3. Store name is usually near the TOP of the receipt.
        4. Ignore "POS", "REF", "Bill", "Card" prefixes.
        5. Return ONLY valid JSON. No markdown, no explanation.
        <|im_end|>

        <|im_start|>user
        OCR text from a receipt (L000 is top, last line is bottom):
        \(formattedLines)

        Return JSON only:
        {"storeName": "...", "balance": 0.00, "bonusBalance": null, "currency": "SGD", "expiryDate": null, "confidence": 0.0, "reasoning": "..."}
        <|im_end|>

        <|im_start|>assistant
        """
    }
}
```

**Performance**: ~2-3 seconds for 150-token JSON output on iPhone 15 Pro.

### Current state (June 2026) — heuristic stub

The MLX Swift packages are declared in [project.yml](../project.yml) and the
code that calls `model.generate(prompt:)` is written (see the code snippet
above). However, at the time of writing we have not yet downloaded the
~4.5 GB Qwen3-8B model to a device, so `MLXReceiptParser.parse()` returns
a `ParsedReceipt` produced by a small **heuristic** over the OCR text
instead. The heuristic lives at the bottom of
[LLMService.swift](../TopUpLah/Services/LLMService.swift) →
`heuristicParse(ocr:)`.

Heuristic rules (intentionally simple — Qwen3 will replace all of these):

1. **Store name** — first OCR line containing letters, not starting with
   `POS` / `REF` / `BILL` / `CARD` / `TAX INVOICE` / `RECEIPT`, and not
   matching a date / time regex.
2. **Balance** — walk OCR lines **bottom-up**, pick the first line
   containing `Balance` / `Stored Card` / `Remaining` that has a
   monetary value matching `(S\$|SGD|USD|\$)\s*[0-9]+(?:\.[0-9]{2})?`.
3. **Bonus balance** — same as balance but for lines mentioning
   `Bonus` / `Free`.
4. **Confidence** — hard-coded to `0.3` so the UI can flag it as a
   guess.
5. **Reasoning** — set to `"Heuristic stub (Qwen3-8B not yet
   integrated). Please verify."` so the source of the value is
   traceable.

**Why a heuristic and not just throw?** The product owner wanted the
Add-Card flow to remain usable end-to-end while the real LLM is not
integrated. Pre-filling with a best-effort guess is much better than
showing a red error and forcing the user to type everything by hand.

**To swap in real MLX:**

1. Let `xcodegen generate` download the `MLX` and `MLXLLM` SPM packages
   (happens automatically on the next `xcodebuild`).
2. In [LLMService.swift](../TopUpLah/Services/LLMService.swift),
   uncomment the `TODO: Real MLX call` block in `parse()` and delete
   the `heuristicParse(ocr:)` call.
3. Re-introduce a proper `isLoaded` flag (or use `model != nil`) so
   `load()` is no longer a no-op stub.
4. Test on a real iPhone 15 Pro+ — the 4.5 GB model needs ~8 GB of RAM
   to load.

## Pluggable Model Architecture

```swift
protocol ReceiptParser: Sendable {
    var name: String { get }
    var sizeBytes: Int64 { get }
    func parse(_ ocr: OcrResult) async throws -> ParsedReceipt
}

// Default on-device
struct Qwen3Parser: ReceiptParser {
    let name = "Qwen3-8B"
    let sizeBytes: Int64 = 4_500_000_000  // 4.5GB
    // ...uses MLX
}

// Optional downloads
struct Phi35Parser: ReceiptParser { /* ... */ }
struct Llama31Parser: ReceiptParser { /* ... */ }

// Paid cloud API
struct OpenAIParser: ReceiptParser {
    let name = "GPT-4o (Cloud)"
    let sizeBytes: Int64 = 0
    // ...calls OpenAI API
}
```

## Model Manager

Handles downloading/listing/deleting LLMs from Hugging Face:

```swift
@MainActor
class ModelManager: ObservableObject {
    @Published var installedModels: [ModelInfo] = []
    @Published var downloadingModel: ModelInfo?
    @Published var downloadProgress: Double = 0

    func availableModels() -> [ModelInfo] {
        [
            ModelInfo(id: "qwen3-8b", name: "Qwen3-8B", size: 4.5GB,
                      downloadURL: "https://huggingface.co/mlx-community/Qwen3-8B-Instruct-4bit/...",
                      recommended: true),
            ModelInfo(id: "phi-3.5-mini", name: "Phi-3.5-mini", size: 2.3GB, ...),
            ModelInfo(id: "llama-3.1-8b", name: "Llama-3.1-8B", size: 4.5GB, ...),
        ]
    }

    func download(_ model: ModelInfo) async throws {
        // Stream download from Hugging Face, save to ~/Library/Application Support/Models/
    }

    func delete(_ modelId: String) { /* ... */ }
}
```

## CloudKit Integration

Three-layer storage:

1. **In-memory**: SwiftUI ObservableObjects (current view state)
2. **Local Core Data** (offline cache): instant reads, no network
3. **CloudKit** (sync): private database per iCloud account, free

Schema:
- `Card` record type: matches `Card.swift`
- `HistoryEntry` record type: matches `HistoryEntry.swift`
- Subscriptions: listen for changes, sync to local cache

## Pricing Model

| Tier | Price | What you get |
|---|---|---|
| **Free** | $0 | Qwen3-8B on-device, all core features, local storage, CloudKit sync |
| **Pro** (IAP) | $4.99 one-time | All of the above + ability to download other LLMs (Phi, Llama) + cloud API (GPT-4o, Claude) for harder cases |

**Why one-time not subscription**: Receipts are a low-frequency use case.
Users won't pay monthly. A $4.99 one-time IAP is easier to sell and requires
no recurring billing.

**Why make Pro IAP vs free**: Power users will want cloud API for edge cases
where on-device LLM fails. Hobbyists are fine with free tier.

## Test Plan

### Unit Tests
- OCR text parsing (Vision mocked)
- LLM prompt building
- JSON response parsing
- Core Data migrations

### UI Tests
- Camera capture flow
- Add card flow
- Top-up / spend flow
- Model picker download flow

### Manual Tests
- Real receipts from various SG restaurants
- Chinese text recognition
- Edge cases: blurry photos, tilted receipts, low light
- Multi-currency (SGD, USD, MYR)

## Release Plan

1. **Phase 1** (months 1-2): Core functionality
   - Vision OCR + Qwen3-8B LLM
   - Local storage (Core Data only, no CloudKit)
   - Basic SwiftUI views
   - TestFlight beta with 10-20 friends

2. **Phase 2** (month 3): Polish + CloudKit
   - CloudKit sync
   - Apple Watch quick-add (optional)
   - App Store assets (screenshots, description)
   - Submit to App Store review

3. **Phase 3** (post-launch): Iterate
   - User feedback → fix common OCR failures
   - Add model picker UI
   - Add IAP for Pro tier
   - Localization (EN/ZH/JA/KO)

## Open Questions

- [ ] Min iOS version: 17 or 18?
  - iOS 17: broader device support (~95% of active iPhones)
  - iOS 18: newer APIs, smaller user base
- [ ] iPad support? (probably not v1)
- [ ] Apple Watch support? (nice-to-have, can be v2)
- [ ] Localized UI? (English only v1, Chinese v2?)

## See Also

- `README.md` — overview
- `TODO.md` — task tracking (will create when we start coding)
- [Web app repo](https://github.com/yuanfengli168/top-up-lah) — for comparison
- [Web app ROADMAP.md](https://github.com/yuanfengli168/top-up-lah/blob/main/docs/ROADMAP.md) — milestones
