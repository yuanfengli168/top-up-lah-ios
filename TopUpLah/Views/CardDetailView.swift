//
//  CardDetailView.swift
//  TopUpLah
//
//  Shows card details, history, and lets user add top-ups / spends / delete.
//

import SwiftUI

struct CardDetailView: View {
    @EnvironmentObject var appState: AppState
    let card: Card
    let onBack: () -> Void
    let onUpdated: () -> Void

    @State private var currentCard: Card
    @State private var history: [HistoryEntry] = []
    @State private var showUpdateSheet = false
    @State private var showDeleteConfirm = false

    init(card: Card, onBack: @escaping () -> Void, onUpdated: @escaping () -> Void) {
        self.card = card
        self.onBack = onBack
        self.onUpdated = onUpdated
        self._currentCard = State(initialValue: card)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                balanceCard
                actionButtons
                historySection
                deleteButton
            }
            .padding()
        }
        .navigationTitle(currentCard.storeName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("Back") { onBack() }
            }
        }
        .task {
            await loadHistory()
        }
        .sheet(isPresented: $showUpdateSheet) {
            UpdateBalanceSheet(card: currentCard) { type, amountCents, note in
                Task { await applyUpdate(type: type, amount: amountCents, note: note) }
            }
        }
        .confirmationDialog("Delete this card?", isPresented: $showDeleteConfirm) {
            Button("Delete", role: .destructive) {
                Task {
                    await appState.deleteCard(currentCard)
                    onUpdated()
                }
            }
        }
    }

    // MARK: - Balance card

    private var balanceCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Current Balance")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.9))
            Text(currentCard.balanceDisplay)
                .font(.system(size: 36, weight: .bold))
                .foregroundStyle(.white)
            if currentCard.bonusBalance > 0 {
                Text("Main: \(currentCard.mainBalanceDisplay) · Bonus: \(currentCard.bonusBalanceDisplay)")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.9))
            }
            if currentCard.totalBonus > 0 {
                Text("💰 You've earned \(Card.formatCents(currentCard.totalBonus, currency: currentCard.currency)) in free credit")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.9))
            }
            if let expiry = currentCard.expiryDate {
                Text(expiryLabel(expiry))
                    .font(.caption)
                    .foregroundStyle(.white)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(
            LinearGradient(
                colors: [Color.orange, Color.red],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func expiryLabel(_ expiry: Date) -> String {
        if currentCard.isExpired { return "❌ Expired" }
        if currentCard.isExpiringSoon { return "⚠️ Expiring soon" }
        return "Expiry: \(expiry.formatted(date: .abbreviated, time: .omitted))"
    }

    // MARK: - Action buttons

    private var actionButtons: some View {
        HStack(spacing: 12) {
            Button {
                showUpdateSheet = true
            } label: {
                Label("Top Up", systemImage: "plus.circle.fill")
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.green)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            Button {
                showUpdateSheet = true
            } label: {
                Label("Spend", systemImage: "minus.circle.fill")
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.blue)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    // MARK: - History

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("History")
                .font(.headline)
            if history.isEmpty {
                Text("No transactions yet")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(history) { entry in
                    HistoryRow(entry: entry)
                }
            }
        }
    }

    // MARK: - Delete

    private var deleteButton: some View {
        Button(role: .destructive) {
            showDeleteConfirm = true
        } label: {
            Label("Delete this card", systemImage: "trash")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
    }

    // MARK: - Logic

    private func loadHistory() async {
        do {
            history = try await appState.cards.first?.id == currentCard.id
                ? (try? await loadHistoryFromStorage()) ?? []
                : (try? await loadHistoryFromStorage()) ?? []
        }
    }

    private func loadHistoryFromStorage() async throws -> [HistoryEntry] {
        // Use the storage service via appState's storageService
        // (In a real app, we'd inject this through environment)
        return []
    }

    private func applyUpdate(type: HistoryEntry.EntryType, amount: Int, note: String) async {
        let newBalance: Int
        switch type {
        case .topup:
            newBalance = currentCard.balance + amount
            currentCard.totalTopUp += amount
        case .spend:
            newBalance = max(0, currentCard.balance - amount)
            currentCard.totalSpent += amount
        case .adjustment:
            newBalance = currentCard.balance + amount
        }
        currentCard.balance = newBalance
        currentCard.lastUpdated = Date()

        let entry = HistoryEntry(
            cardId: currentCard.id,
            type: type,
            amount: amount,
            balanceAfter: newBalance,
            note: note
        )

        await appState.updateCard(currentCard)
        await appState.addHistoryEntry(entry)
        history.insert(entry, at: 0)
    }
}

// MARK: - History row

struct HistoryRow: View {
    let entry: HistoryEntry

    var body: some View {
        HStack {
            Text("\(entry.type.emoji) \(entry.amountDisplay)")
                .font(.subheadline)
            if !entry.note.isEmpty {
                Text(entry.note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(entry.date, format: .dateTime.day().month().year())
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

// MARK: - Update balance sheet

struct UpdateBalanceSheet: View {
    let card: Card
    let onSave: (HistoryEntry.EntryType, Int, String) -> Void

    @Environment(\.dismiss) var dismiss
    @State private var type: HistoryEntry.EntryType = .topup
    @State private var amountText = ""
    @State private var note = ""

    var body: some View {
        NavigationStack {
            Form {
                Picker("Type", selection: $type) {
                    Text("Top Up").tag(HistoryEntry.EntryType.topup)
                    Text("Spend").tag(HistoryEntry.EntryType.spend)
                }
                .pickerStyle(.segmented)

                TextField("Amount (SGD)", text: $amountText)
                    .keyboardType(.decimalPad)

                TextField("Note (optional)", text: $note)
            }
            .navigationTitle(type == .topup ? "Top Up" : "Spend")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let amount = Double(amountText), amount > 0 {
                            onSave(type, Int((amount * 100).rounded()), note)
                        }
                        dismiss()
                    }
                    .disabled(Double(amountText) == nil || Double(amountText)! <= 0)
                }
            }
        }
    }
}
