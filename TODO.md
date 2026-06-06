# Top Up Lah iOS — TODO

> Active task tracking for the iOS app development.

---

## 🔴 In Progress

- [ ] **Integrate MLX + Qwen3-8B-INT4** — replace the heuristic pre-fill in
      `MLXReceiptParser.parse()` with a real `LLMModel.generate(prompt:)`
      call. The `MLX` and `MLXLLM` SPM packages are already declared in
      `project.yml`; the package download triggers automatically on the
      next `xcodebuild`. After that, delete `heuristicParse(ocr:)` and
      uncomment the prompt/parseJSON code in `parse()`.

---

## 🟡 Backlog

### Phase 1: Core functionality (months 1-2)
- [x] Set up Xcode project (SwiftUI app, iOS 17+, Xcode 16+)
- [x] Add MLX Swift package via Swift Package Manager
- [x] Test Apple Vision OCR with sample receipts — verified on a Qin Ji
      Rougamo receipt (63 OCR lines detected cleanly)
- [ ] Wire up `MLXReceiptParser.load()` and `.parse()` to actually run
      Qwen3-8B
- [x] Test end-to-end: photo → Vision → heuristic → form pre-fill
- [x] ~~Implement Core Data schema (Card, HistoryEntry entities)~~ →
      v1 uses JSON-on-disk (see `StorageService.swift`); Core Data deferred
- [x] ~~Add `.xcdatamodeld` file with entities~~ → deferred (see above)
- [ ] TestFlight beta with 10-20 friends

### Phase 2: Polish + CloudKit (month 3)
- [ ] Switch storage to `NSPersistentCloudKitContainer` (drop JSON-on-disk)
- [ ] Test cross-device sync
- [ ] Apple Watch quick-add (optional, can skip)
- [ ] App Store assets (screenshots, description, keywords)
- [ ] Submit to App Store

### Phase 3: Model picker + IAP
- [ ] Implement HF model download (streaming, progress, resume)
- [ ] Model swap UI (the `ModelPickerView` screen exists but is no-op)
- [ ] StoreKit 2 IAP for Pro tier
- [ ] Pro upgrade paywall

### Phase 4: Optional
- [ ] Cloud API parser (OpenAI, Anthropic) for Pro tier
- [ ] Camera UI improvements (auto-capture, edge detection)
- [ ] Localization (en, zh-Hans)
- [ ] Apple Watch complication
- [ ] Widget (current balance on home screen)

---

## 🐛 Known issues

- [x] ~~Core Data entity adapters in `StorageService.swift` are typed against
      `CardEntity` and `HistoryEntity` which don't exist yet — need to create
      `.xcdatamodeld`~~ → v1 rewritten as JSON-on-disk; Core Data is a v2 task.
- [x] ~~`MLXReceiptParser.load()` and `.parse()` are stubbed — need MLX package
      wired up and `parse()` implemented~~ → load/parse no longer throw
      `notLoaded`; `parse()` now uses a heuristic pre-fill so the form
      gets populated. **MLX package itself still needs to be added** —
      see "In Progress" above.
- [x] ~~`ImagePicker` sourceType for camera needs `NSCameraUsageDescription` in
      Info.plist~~ → added in `project.yml`; generated into
      `Generated/Info.plist`.
- [ ] `OCRService` is an `actor` but UI calls it via async — verify Swift
      concurrency compliance under strict concurrency mode.
- [ ] `AddCardView.loadHistory()` (for the eventual "view past OCR attempts")
      is unimplemented — only `CardDetailView.loadHistory()` is wired.
- [ ] Receipts where the balance is on a separate line below the "Balance"
      label (e.g. `Balance\nS$ 94.56`) currently don't get the balance
      pre-filled. Heuristic can be extended when we have more sample
      receipts.

---

## 💭 Decisions to make

- [ ] iOS deployment target: 17.0 or 18.0?  (Currently 17.0 — see
      [project.yml](project.yml))
- [ ] iPad support v1 or skip?
- [ ] Apple Watch v1 or v2?
- [ ] Pricing: $4.99/mo Pro vs $9.99 one-time Pro?
- [ ] Localized UI: English only v1, or include Chinese?

---

## 📝 Notes

- Repo bootstrapped on a Mac with `xcodegen` (no checked-in `.xcodeproj`).
  To start: `brew install xcodegen && make open`.
- Web app: https://github.com/yuanfengli168/top-up-lah
- Architecture doc: [docs/ARCHITECTURE.md](./docs/ARCHITECTURE.md)
- Recommended device: iPhone 15 Pro+ (8GB RAM for Qwen3-8B)
- Recent commit history:
  - `c920335` — fix `MLXReceiptParser` not-loaded error by defaulting to
    stub-loaded; heuristic pre-fill works
  - `1cd6272` — OCR works on simulator, raw text exposed to UI
  - `fc44e26` — initial iOS app scaffold (models, services, views, docs,
    xcodegen setup)
