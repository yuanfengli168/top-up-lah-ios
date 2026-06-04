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

    private var isLoaded = false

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
        // TODO: Load MLX model
        // let config = ModelConfiguration(id: modelId)
        // self.model = try await LLMModelFactory.shared.load(configuration: config)
        isLoaded = true
    }

    func parse(_ ocr: OcrResult) async throws -> ParsedReceipt {
        guard isLoaded else { throw LLMError.notLoaded }

        let prompt = Self.buildPrompt(ocr: ocr)

        // TODO: Call MLX
        // guard let model = model else { throw LLMError.notLoaded }
        // let result = try await model.generate(
        //     prompt: prompt,
        //     parameters: .init(temperature: 0.1, topP: 0.9, maxTokens: 512)
        // )
        // return try Self.parseJSON(result.output)

        // Stub for now — would return parsed JSON from MLX
        throw LLMError.notLoaded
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
