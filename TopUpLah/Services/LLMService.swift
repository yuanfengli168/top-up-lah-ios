//
//  LLMService.swift
//  TopUpLah
//
//  Wraps the on-device LLM (Qwen3-8B via MLX) for receipt parsing.
//
//  Protocol-based so we can swap in:
//  - Qwen3-8B (default, on-device, MLX)
//  - Phi-3.5-mini (faster, weaker Chinese, on-device, MLX)
//  - Llama-3.1-8B (English only, on-device, MLX)
//  - OpenAI GPT-4o (paid cloud API, optional)
//

import Foundation

// MARK: - Protocol

protocol ReceiptParser: Sendable {
    var name: String { get }
    var modelId: String { get }
    var sizeBytes: Int64 { get }

    /// Load the model into memory. Must be called before `parse()`.
    /// For on-device models, this may take several seconds and use significant RAM.
    func load() async throws

    /// Parse a receipt from OCR result into structured fields.
    func parse(_ ocr: OcrResult) async throws -> ParsedReceipt

    /// Unload the model from memory to free RAM.
    func unload() async
}

// MARK: - On-device MLX implementation (Qwen3-8B default)

/// On-device LLM using MLX framework. Default model: Qwen3-8B-INT4.
actor MLXReceiptParser: ReceiptParser {
    let name: String
    let modelId: String
    let sizeBytes: Int64

    // The actual MLX model — loaded lazily on first use
    // (Commented out for now — requires MLX package to be added in Xcode)
    // private var model: LLMModel?

    // Start in a "stub-loaded" state so callers don't have to call load()
    // first — the heuristic parse path is always available. When the real
    // MLX model is wired up, load() will become a no-op for users who never
    // tap "Load model" but a guard inside load() will flip us into the real
    // code path.
    private var isLoaded = true

    init(
        name: String = "Qwen3-8B (4-bit)",
        modelId: String = "mlx-community/Qwen3-8B-Instruct-4bit",
        sizeBytes: Int64 = 4_500_000_000
    ) {
        self.name = name
        self.modelId = modelId
        self.sizeBytes = sizeBytes
    }

    func load() async throws {
        guard !isLoaded else { return }
        // TODO: Load real MLX model here.
        // For now we mark the parser as "loaded" so parse() can fall through
        // to its heuristic pre-fill path and the UI can populate the form.
        // let config = ModelConfiguration(id: modelId)
        // self.model = try await LLMModelFactory.shared.load(configuration: config)
        isLoaded = true
    }

    func parse(_ ocr: OcrResult) async throws -> ParsedReceipt {
        guard isLoaded else { throw LLMError.notLoaded }

        // TODO: Real MLX call (uncomment when MLX package is integrated).
        // let prompt = Self.buildPrompt(ocr: ocr)
        // guard let model = model else { throw LLMError.notLoaded }
        // let result = try await model.generate(
        //     prompt: prompt,
        //     parameters: .init(temperature: 0.1, topP: 0.9, maxTokens: 512)
        // )
        // return try Self.parseJSON(result.output)

        // Stub path: do a small heuristic over the OCR text so the form gets
        // pre-filled with our best guess. Better than nothing while MLX is
        // not yet wired up, and harmless when the real model is plugged in
        // (we'll just delete this branch).
        return Self.heuristicParse(ocr: ocr)
    }

    /// Best-effort pre-fill from raw OCR text. Used while the LLM is stubbed.
    /// Will be replaced by a real MLX call once the package is integrated.
    static func heuristicParse(ocr: OcrResult) -> ParsedReceipt {
        let lines = ocr.lines.map(\.text)

        // Store name: first line that contains letters and is not a number/date/POS header.
        // Skip empty / numeric / typical receipt header lines.
        let skipPrefixes = ["POS", "REF", "BILL", "CARD", "TAX INVOICE", "RECEIPT"]
        let storeName: String? = lines.first { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { return false }
            guard trimmed.contains(where: { $0.isLetter }) else { return false }
            let upper = trimmed.uppercased()
            if skipPrefixes.contains(where: { upper.hasPrefix($0) }) { return false }
            // Skip lines that look like dates, times, or pure metadata
            if trimmed.range(of: #"^\d{1,2}[/-]\d{1,2}[/-]\d{2,4}$"#, options: .regularExpression) != nil { return false }
            if trimmed.range(of: #"^\d{1,2}:\d{2}$"#, options: .regularExpression) != nil { return false }
            return true
        }?.trimmingCharacters(in: .whitespaces)

        // Balance: prefer the LAST "Balance:" / "S$" / "SGD" / "Stored Card" line.
        // Currency symbols: S$ / SGD / $ (last resort, since $ is ambiguous).
        // Use a regex that captures the first monetary value on a line, with
        // commas as thousands separators optional.
        let moneyPattern = #"(?:S\$|SGD|USD|\$)\s*([0-9]+(?:[,.][0-9]{3})*(?:[.][0-9]{1,2})?)"#
        // Also accept bare decimals like "94.56" as a last-resort fallback.
        let bareDecimalPattern = #"\b([0-9]+\.[0-9]{2})\b"#

        var balance: Double?
        var bonusBalance: Double?
        var currency: String? = "SGD"

        // Walk bottom-up so the LAST "Balance:" line wins.
        for line in lines.reversed() {
            let upper = line.uppercased()
            let isBalanceLine =
                upper.contains("BALANCE") ||
                upper.contains("STORED CARD") ||
                upper.contains("REMAINING")
            guard isBalanceLine else { continue }

            if let range = line.range(of: moneyPattern, options: .regularExpression) {
                let raw = String(line[range])
                if let m = raw.range(of: #"([0-9]+(?:[,.][0-9]{3})*(?:[.][0-9]{1,2})?)"#, options: .regularExpression) {
                    let num = String(raw[m]).replacingOccurrences(of: ",", with: "")
                    if let v = Double(num) {
                        if upper.contains("BONUS") || upper.contains("FREE") {
                            bonusBalance = v
                        } else {
                            balance = v
                        }
                        continue
                    }
                }
            }
        }

        // Fallback: if no "Balance:" line matched, try bare decimals on any line.
        if balance == nil {
            for line in lines.reversed() {
                if let r = line.range(of: bareDecimalPattern, options: .regularExpression),
                   let v = Double(String(line[r])) {
                    // Heuristic: pick the largest-looking value near the bottom.
                    balance = v
                    break
                }
            }
        }

        let reasoning =
            "Heuristic stub (Qwen3-8B not yet integrated). Please verify."

        return ParsedReceipt(
            storeName: storeName,
            balance: balance,
            bonusBalance: bonusBalance,
            currency: currency,
            expiryDate: nil,
            confidence: 0.3,
            reasoning: reasoning
        )
    }

    func unload() async {
        // self.model = nil
        isLoaded = false
    }

    // MARK: - Prompt building

    /// Build the system + user prompt for the LLM.
    /// Same prompt used in the web app's /api/parse-receipt route.
    static func buildPrompt(ocr: OcrResult) -> String {
        return """
        <|im_start|>system
        You are a receipt parser for Singapore restaurant stored-value cards.

        Extract these fields from the OCR text:
        - storeName: restaurant name (e.g., "Qin Ji Rougamo")
        - balance: REMAINING stored-value balance in dollars (e.g., 94.56)
        - bonusBalance: bonus/free credit balance in dollars
        - currency: "SGD" by default, "USD" if shown
        - expiryDate: ISO date string (YYYY-MM-DD) if shown, else null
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
        OCR text from a Singapore restaurant receipt (L000 is top, last line is bottom):

        \(ocr.formattedForLLM)

        Return JSON only:
        {"storeName": "...", "balance": 0.00, "bonusBalance": null, "currency": "SGD", "expiryDate": null, "confidence": 0.0, "reasoning": "..."}
        <|im_end|>

        <|im_start|>assistant
        """
    }

    /// Parse the LLM's JSON response into ParsedReceipt
    static func parseJSON(_ text: String) throws -> ParsedReceipt {
        // Try direct JSON parse
        if let data = text.data(using: .utf8),
           let parsed = try? JSONDecoder().decode(ParsedReceipt.self, from: data) {
            return parsed
        }

        // Try to extract JSON from markdown code block
        if let match = text.range(of: #"\{[\s\S]*\}"#, options: .regularExpression) {
            let jsonText = String(text[match])
            if let data = jsonText.data(using: .utf8),
               let parsed = try? JSONDecoder().decode(ParsedReceipt.self, from: data) {
                return parsed
            }
        }

        throw LLMError.invalidJSON(text)
    }
}

// MARK: - Cloud API parser (paid tier)

/// Calls OpenAI or Anthropic API for best-in-class accuracy.
/// Used by Pro tier (IAP).
actor CloudAPIParser: ReceiptParser {
    let name: String
    let modelId: String
    let sizeBytes: Int64 = 0  // no download

    private let apiKey: String  // from Keychain
    private let endpoint: URL

    init(
        name: String = "GPT-4o (Cloud)",
        modelId: String = "gpt-4o",
        apiKey: String,
        endpoint: URL = URL(string: "https://api.openai.com/v1/chat/completions")!
    ) {
        self.name = name
        self.modelId = modelId
        self.apiKey = apiKey
        self.endpoint = endpoint
    }

    func load() async throws {
        // Cloud models don't need loading
    }

    func parse(_ ocr: OcrResult) async throws -> ParsedReceipt {
        // TODO: Implement OpenAI API call
        // POST to /v1/chat/completions with the prompt
        // Parse JSON response into ParsedReceipt
        throw LLMError.generationFailed("Cloud API not yet implemented")
    }

    func unload() async {
        // Nothing to unload
    }
}
