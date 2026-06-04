# Top Up Lah iOS — TODO

> Active task tracking for the iOS app development.

---

## 🔴 In Progress

(nothing yet)

---

## 🟡 Backlog

### Phase 1: Core functionality (months 1-2)
- [ ] Set up Xcode project (SwiftUI app, iOS 17+, Xcode 16+)
- [ ] Add MLX Swift package via Swift Package Manager
- [ ] Test Apple Vision OCR with sample receipts
- [ ] Wire up MLXReceiptParser.load() to actually load Qwen3-8B
- [ ] Test end-to-end: photo → Vision → LLM → ParsedReceipt
- [ ] Implement Core Data schema (Card, HistoryEntry entities)
- [ ] Add `.xcdatamodeld` file with entities
- [ ] TestFlight beta with 10-20 friends

### Phase 2: Polish + CloudKit (month 3)
- [ ] Switch Core Data to NSPersistentCloudKitContainer
- [ ] Test cross-device sync
- [ ] Apple Watch quick-add (optional, can skip)
- [ ] App Store assets (screenshots, description, keywords)
- [ ] Submit to App Store

### Phase 3: Model picker + IAP
- [ ] Implement HF model download (streaming, progress, resume)
- [ ] Model swap UI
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
- [ ] `MLXReceiptParser.load()` and `.parse()` are stubbed — need MLX package
      wired up and `parse()` implemented.
- [x] ~~`ImagePicker` sourceType for camera needs `NSCameraUsageDescription` in
      Info.plist~~ → added in `project.yml`; generated into `Generated/Info.plist`.
- [ ] `OCRService` is an `actor` but UI calls it via async — need to verify
      Swift concurrency compliance under strict concurrency mode.

---

## 💭 Decisions to make

- [ ] iOS deployment target: 17.0 or 18.0?
- [ ] iPad support v1 or skip?
- [ ] Apple Watch v1 or v2?
- [ ] Pricing: $4.99/mo Pro vs $9.99 one-time Pro?
- [ ] Localized UI: English only v1, or include Chinese?

---

## 📝 Notes

- Last commit: not yet initialized (this is a fresh repo)
- Web app: https://github.com/yuanfengli168/top-up-lah
- Architecture doc: [docs/ARCHITECTURE.md](./docs/ARCHITECTURE.md)
- Recommended device: iPhone 15 Pro+ (8GB RAM for Qwen3-8B)
