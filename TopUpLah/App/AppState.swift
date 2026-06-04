//
//  AppState.swift
//  TopUpLah
//
//  Global app state. Owns the list of cards, the current LLM model, and
//  shared services (OCR, LLM, Storage).
//

import SwiftUI
import Combine

@MainActor
final class AppState: ObservableObject {
    // MARK: - User data

    @Published var cards: [Card] = []
    @Published var isLoadingCards: Bool = false
    @Published var cardsError: String?

    // MARK: - LLM

    @Published var activeParser: ReceiptParser
    @Published var isModelLoaded: Bool = false
    @Published var modelLoadingProgress: Double = 0
    @Published var modelError: String?

    // MARK: - Services

    let ocrService = OCRService.shared
    let storageService: StorageService

    // MARK: - Init

    init() {
        // Default to Qwen3-8B on-device
        self.activeParser = MLXReceiptParser()
        self.storageService = StorageService()
    }

    // MARK: - Card operations

    func loadCards() async {
        isLoadingCards = true
        cardsError = nil
        do {
            cards = try await storageService.loadCards()
        } catch {
            cardsError = error.localizedDescription
        }
        isLoadingCards = false
    }

    func addCard(_ card: Card) async {
        do {
            try await storageService.saveCard(card)
            cards.append(card)
            cards.sort { $0.lastUpdated > $1.lastUpdated }
        } catch {
            cardsError = "Failed to save card: \(error.localizedDescription)"
        }
    }

    func updateCard(_ card: Card) async {
        guard let index = cards.firstIndex(where: { $0.id == card.id }) else { return }
        var updated = card
        updated.lastUpdated = Date()
        do {
            try await storageService.saveCard(updated)
            cards[index] = updated
            cards.sort { $0.lastUpdated > $1.lastUpdated }
        } catch {
            cardsError = "Failed to update card: \(error.localizedDescription)"
        }
    }

    func deleteCard(_ card: Card) async {
        do {
            try await storageService.deleteCard(card)
            cards.removeAll { $0.id == card.id }
        } catch {
            cardsError = "Failed to delete card: \(error.localizedDescription)"
        }
    }

    func addHistoryEntry(_ entry: HistoryEntry) async {
        do {
            try await storageService.saveHistoryEntry(entry)
        } catch {
            cardsError = "Failed to save history: \(error.localizedDescription)"
        }
    }

    func loadHistory(for cardId: UUID) async -> [HistoryEntry] {
        do {
            return try await storageService.loadHistory(for: cardId)
        } catch {
            cardsError = "Failed to load history: \(error.localizedDescription)"
            return []
        }
    }

    // MARK: - LLM operations

    func loadModel() async {
        isModelLoaded = false
        modelError = nil
        modelLoadingProgress = 0
        do {
            try await activeParser.load()
            isModelLoaded = true
            modelLoadingProgress = 1
        } catch {
            modelError = error.localizedDescription
        }
    }

    func parseReceipt(ocr: OcrResult) async throws -> ParsedReceipt {
        return try await activeParser.parse(ocr)
    }
}
