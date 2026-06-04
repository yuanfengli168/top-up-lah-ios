//
//  TopUpLahApp.swift
//  TopUpLah
//
//  App entry point. Sets up the main scene and global app state.
//

import SwiftUI

@main
struct TopUpLahApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appState)
        }
    }
}
