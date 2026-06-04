//
//  StorageService.swift
//  TopUpLah
//
//  Local Core Data + CloudKit sync for cards and history entries.
//
//  v1: Local Core Data only (no sync).
//  v2: Add CloudKit private database for cross-device sync.
//

import Foundation
import CoreData

actor StorageService {
    private let container: NSPersistentContainer

    init(inMemory: Bool = false) {
        // For now, use an in-memory or local Core Data store
        // In production, switch to NSPersistentCloudKitContainer for CloudKit sync
        container = NSPersistentContainer(name: "TopUpLah")

        if inMemory {
            container.persistentStoreDescriptions.first?.url = URL(fileURLWithPath: "/dev/null")
        }

        container.loadPersistentStores { _, error in
            if let error = error {
                print("Core Data failed to load: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Card CRUD

    func loadCards() async throws -> [Card] {
        let context = container.viewContext
        return try await context.perform {
            let request = NSFetchRequest<NSManagedObject>(entityName: "CardEntity")
            request.sortDescriptors = [NSSortDescriptor(key: "lastUpdated", ascending: false)]
            let entities = try context.fetch(request)
            return entities.compactMap { $0.toCard() }
        }
    }

    func saveCard(_ card: Card) async throws {
        let context = container.viewContext
        try await context.perform {
            // Find or create entity
            let request = NSFetchRequest<NSManagedObject>(entityName: "CardEntity")
            request.predicate = NSPredicate(format: "id == %@", card.id as CVarArg)
            let existing = try context.fetch(request).first

            let entity = existing ?? NSEntityDescription.insertNewObject(
                forEntityName: "CardEntity", into: context
            )
            entity.fromCard(card)
            try context.save()
        }
    }

    func deleteCard(_ card: Card) async throws {
        let context = container.viewContext
        try await context.perform {
            let request = NSFetchRequest<NSManagedObject>(entityName: "CardEntity")
            request.predicate = NSPredicate(format: "id == %@", card.id as CVarArg)
            if let entity = try context.fetch(request).first {
                context.delete(entity)
                try context.save()
            }
        }
    }

    // MARK: - History CRUD

    func loadHistory(for cardId: UUID) async throws -> [HistoryEntry] {
        let context = container.viewContext
        return try await context.perform {
            let request = NSFetchRequest<NSManagedObject>(entityName: "HistoryEntity")
            request.predicate = NSPredicate(format: "cardId == %@", cardId as CVarArg)
            request.sortDescriptors = [NSSortDescriptor(key: "date", ascending: false)]
            let entities = try context.fetch(request)
            return entities.compactMap { $0.toHistoryEntry() }
        }
    }

    func saveHistoryEntry(_ entry: HistoryEntry) async throws {
        let context = container.viewContext
        try await context.perform {
            let request = NSFetchRequest<NSManagedObject>(entityName: "HistoryEntity")
            request.predicate = NSPredicate(format: "id == %@", entry.id as CVarArg)
            let existing = try context.fetch(request).first

            let entity = existing ?? NSEntityDescription.insertNewObject(
                forEntityName: "HistoryEntity", into: context
            )
            entity.fromHistoryEntry(entry)
            try context.save()
        }
    }
}

// MARK: - Core Data entity adapters

private extension NSManagedObject {
    func fromCard(_ card: Card) {
        setValue(card.id, forKey: "id")
        setValue(card.storeName, forKey: "storeName")
        setValue(Int64(card.balance), forKey: "balance")
        setValue(Int64(card.bonusBalance), forKey: "bonusBalance")
        setValue(Int64(card.totalTopUp), forKey: "totalTopUp")
        setValue(Int64(card.totalBonus), forKey: "totalBonus")
        setValue(Int64(card.totalSpent), forKey: "totalSpent")
        setValue(card.currency, forKey: "currency")
        setValue(card.expiryDate, forKey: "expiryDate")
        setValue(card.lastUpdated, forKey: "lastUpdated")
        setValue(card.lastScreenshotURL, forKey: "lastScreenshotURL")
        setValue(card.createdAt, forKey: "createdAt")
    }

    func toCard() -> Card? {
        guard
            let id = value(forKey: "id") as? UUID,
            let storeName = value(forKey: "storeName") as? String
        else { return nil }

        return Card(
            id: id,
            storeName: storeName,
            balance: Int(value(forKey: "balance") as? Int64 ?? 0),
            bonusBalance: Int(value(forKey: "bonusBalance") as? Int64 ?? 0),
            totalTopUp: Int(value(forKey: "totalTopUp") as? Int64 ?? 0),
            totalBonus: Int(value(forKey: "totalBonus") as? Int64 ?? 0),
            totalSpent: Int(value(forKey: "totalSpent") as? Int64 ?? 0),
            currency: value(forKey: "currency") as? String ?? "SGD",
            expiryDate: value(forKey: "expiryDate") as? Date,
            lastUpdated: value(forKey: "lastUpdated") as? Date ?? Date(),
            lastScreenshotURL: value(forKey: "lastScreenshotURL") as? String,
            createdAt: value(forKey: "createdAt") as? Date ?? Date()
        )
    }

    func fromHistoryEntry(_ entry: HistoryEntry) {
        setValue(entry.id, forKey: "id")
        setValue(entry.cardId, forKey: "cardId")
        setValue(entry.type.rawValue, forKey: "type")
        setValue(Int64(entry.amount), forKey: "amount")
        setValue(Int64(entry.balanceAfter), forKey: "balanceAfter")
        setValue(entry.note, forKey: "note")
        setValue(entry.screenshotURL, forKey: "screenshotURL")
        setValue(entry.ocrRawText, forKey: "ocrRawText")
        setValue(entry.date, forKey: "date")
    }

    func toHistoryEntry() -> HistoryEntry? {
        guard
            let id = value(forKey: "id") as? UUID,
            let cardId = value(forKey: "cardId") as? UUID,
            let typeString = value(forKey: "type") as? String,
            let type = HistoryEntry.EntryType(rawValue: typeString)
        else { return nil }

        return HistoryEntry(
            id: id,
            cardId: cardId,
            type: type,
            amount: Int(value(forKey: "amount") as? Int64 ?? 0),
            balanceAfter: Int(value(forKey: "balanceAfter") as? Int64 ?? 0),
            note: value(forKey: "note") as? String ?? "",
            screenshotURL: value(forKey: "screenshotURL") as? String,
            ocrRawText: value(forKey: "ocrRawText") as? String,
            date: value(forKey: "date") as? Date ?? Date()
        )
    }
}
