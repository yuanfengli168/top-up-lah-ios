//
//  StorageService.swift
//
//  Local storage for cards and history entries.
//
//  v1 (current): JSON-on-disk + in-memory cache.
//    - No Core Data / no .xcdatamodeld yet (see TODO.md).
//    - Data lives in:
//        ~/Library/Application Support/TopUpLah/cards.json
//        ~/Library/Application Support/TopUpLah/history.json
//    - Atomic writes, no CloudKit yet.
//
//  v2 (planned): NSPersistentCloudKitContainer + sync.
//

import Foundation

// MARK: - Errors

enum StorageError: LocalizedError {
    case writeFailed(String)
    case readFailed(String)

    var errorDescription: String? {
        switch self {
        case .writeFailed(let msg): return "Could not save data: \(msg)"
        case .readFailed(let msg):  return "Could not read data: \(msg)"
        }
    }
}

// MARK: - StorageService

/// Thread-safe local storage. The public API is identical to the v2 Core Data
/// version, so swapping the backing store later is a non-breaking change.
actor StorageService {
    // In-memory cache
    private var cards: [UUID: Card] = [:]
    private var history: [UUID: HistoryEntry] = [:]
    private var loaded = false

    // Disk paths
    private let directory: URL
    private let cardsFile: URL
    private let historyFile: URL

    // MARK: Init

    init(inMemory: Bool = false) {
        if inMemory {
            // In-memory mode: don't touch disk
            self.directory  = URL(fileURLWithPath: "/dev/null")
            self.cardsFile  = URL(fileURLWithPath: "/dev/null")
            self.historyFile = URL(fileURLWithPath: "/dev/null")
        } else {
            let fm = FileManager.default
            let appSupport = try? fm.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
            let base = (appSupport ?? URL(fileURLWithPath: NSTemporaryDirectory()))
                .appendingPathComponent("TopUpLah", isDirectory: true)
            try? fm.createDirectory(at: base, withIntermediateDirectories: true)
            self.directory  = base
            self.cardsFile  = base.appendingPathComponent("cards.json")
            self.historyFile = base.appendingPathComponent("history.json")
        }
    }

    // MARK: - Load (lazy)

    private func ensureLoaded() throws {
        guard !loaded else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let data = try? Data(contentsOf: cardsFile) {
            let decoded = (try? decoder.decode([Card].self, from: data)) ?? []
            cards = Dictionary(uniqueKeysWithValues: decoded.map { ($0.id, $0) })
        }
        if let data = try? Data(contentsOf: historyFile) {
            let decoded = (try? decoder.decode([HistoryEntry].self, from: data)) ?? []
            history = Dictionary(uniqueKeysWithValues: decoded.map { ($0.id, $0) })
        }
        loaded = true
    }

    private func persist() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        do {
            let cardsData = try encoder.encode(Array(cards.values))
            try cardsData.write(to: cardsFile, options: [.atomic])
        } catch {
            throw StorageError.writeFailed("cards: \(error.localizedDescription)")
        }
        do {
            let historyData = try encoder.encode(Array(history.values))
            try historyData.write(to: historyFile, options: [.atomic])
        } catch {
            throw StorageError.writeFailed("history: \(error.localizedDescription)")
        }
    }

    // MARK: - Card CRUD

    func loadCards() async throws -> [Card] {
        try ensureLoaded()
        return cards.values.sorted { $0.lastUpdated > $1.lastUpdated }
    }

    func saveCard(_ card: Card) async throws {
        try ensureLoaded()
        cards[card.id] = card
        try persist()
    }

    func deleteCard(_ card: Card) async throws {
        try ensureLoaded()
        cards.removeValue(forKey: card.id)
        // Cascade: remove history for this card
        for (id, entry) in history where entry.cardId == card.id {
            history.removeValue(forKey: id)
        }
        try persist()
    }

    // MARK: - History CRUD

    func loadHistory(for cardId: UUID) async throws -> [HistoryEntry] {
        try ensureLoaded()
        return history.values
            .filter { $0.cardId == cardId }
            .sorted { $0.date > $1.date }
    }

    func saveHistoryEntry(_ entry: HistoryEntry) async throws {
        try ensureLoaded()
        history[entry.id] = entry
        try persist()
    }
}
