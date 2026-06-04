//
//  RootView.swift
//  TopUpLah
//
//  Top-level navigation. Decides between Dashboard, Add Card, and Card Detail.
//

import SwiftUI

struct RootView: View {
    @EnvironmentObject var appState: AppState
    @State private var view: ViewType = .dashboard
    @State private var selectedCard: Card?

    enum ViewType { case dashboard, addCard, cardDetail, modelPicker }

    var body: some View {
        NavigationStack {
            Group {
                switch view {
                case .dashboard:
                    DashboardView(
                        onAddCard: { view = .addCard },
                        onSelectCard: { card in
                            selectedCard = card
                            view = .cardDetail
                        },
                        onShowModelPicker: { view = .modelPicker }
                    )
                case .addCard:
                    AddCardView(
                        onBack: { view = .dashboard },
                        onSaved: { view = .dashboard }
                    )
                case .cardDetail:
                    if let card = selectedCard {
                        CardDetailView(
                            card: card,
                            onBack: { view = .dashboard },
                            onUpdated: { view = .dashboard }
                        )
                    } else {
                        DashboardView(
                            onAddCard: { view = .addCard },
                            onSelectCard: { card in
                                selectedCard = card
                                view = .cardDetail
                            },
                            onShowModelPicker: { view = .modelPicker }
                        )
                    }
                case .modelPicker:
                    ModelPickerView(onBack: { view = .dashboard })
                }
            }
            .task {
                await appState.loadCards()
            }
        }
    }
}
