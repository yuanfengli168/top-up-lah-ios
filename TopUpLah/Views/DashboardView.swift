//
//  DashboardView.swift
//  TopUpLah
//
//  Main screen — shows summary (total balance, total saved) and list of cards.
//

import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var appState: AppState
    let onAddCard: () -> Void
    let onSelectCard: (Card) -> Void
    let onShowModelPicker: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                summaryCard
                addCardButton
                cardsList
            }
            .padding()
        }
        .navigationTitle("Top Up Lah 🇸🇬")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onShowModelPicker) {
                    Image(systemName: "brain")
                }
            }
        }
        .refreshable {
            await appState.loadCards()
        }
        .overlay {
            if appState.isLoadingCards && appState.cards.isEmpty {
                ProgressView("Loading cards...")
            } else if appState.cards.isEmpty {
                emptyState
            }
        }
    }

    // MARK: - Summary card

    private var summaryCard: some View {
        let totalBalance = appState.cards.reduce(0) { $0 + $1.totalBalance }
        let totalSaved = appState.cards.reduce(0) { $0 + $1.totalBonus }

        return VStack(alignment: .leading, spacing: 8) {
            Text("Total Balance")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.9))
            Text(Card.formatCents(totalBalance, currency: "SGD"))
                .font(.system(size: 36, weight: .bold))
                .foregroundStyle(.white)
            if totalSaved > 0 {
                Text("💰 You've earned \(Card.formatCents(totalSaved, currency: "SGD")) in free credit!")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.9))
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

    // MARK: - Add card button

    private var addCardButton: some View {
        Button(action: onAddCard) {
            HStack {
                Image(systemName: "plus.circle.fill")
                Text("Add a card")
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(Color(.systemBackground))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [5]))
                    .foregroundStyle(Color.gray.opacity(0.3))
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Cards list

    private var cardsList: some View {
        LazyVStack(spacing: 12) {
            ForEach(appState.cards) { card in
                CardRow(card: card)
                    .onTapGesture { onSelectCard(card) }
            }
        }
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 12) {
            Text("💳")
                .font(.system(size: 64))
            Text("No cards yet")
                .font(.headline)
            Text("Tap the \"Add a card\" button to get started.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }
}

// MARK: - Card row

struct CardRow: View {
    let card: Card

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(card.storeName)
                    .font(.headline)
                Spacer()
                Text(card.balanceDisplay)
                    .font(.title3.bold())
            }

            if card.bonusBalance > 0 {
                Text("💰 Includes \(card.bonusBalanceDisplay) bonus")
                    .font(.caption)
                    .foregroundStyle(.green)
            }

            if let expiry = card.expiryDate {
                Text(expiryLabel(expiry))
                    .font(.caption2)
                    .foregroundStyle(expiryColor(expiry))
            }

            Text("Updated \(card.lastUpdated, format: .dateTime.day().month().year())")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.05), radius: 2, y: 1)
    }

    private func expiryLabel(_ expiry: Date) -> String {
        if card.isExpired { return "❌ Expired" }
        if card.isExpiringSoon { return "⚠️ Expiring soon" }
        return "Expiry: \(expiry.formatted(date: .abbreviated, time: .omitted))"
    }

    private func expiryColor(_ expiry: Date) -> Color {
        if card.isExpired { return .red }
        if card.isExpiringSoon { return .orange }
        return .secondary
    }
}

#Preview {
    NavigationStack {
        DashboardView(
            onAddCard: {},
            onSelectCard: { _ in },
            onShowModelPicker: {}
        )
        .environmentObject(AppState())
    }
}
