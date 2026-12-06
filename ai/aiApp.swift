//
//  aiApp.swift
//  ai
//
//  Created by cham on 2026/12/6.
//

import SwiftUI

@main
struct aiApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .defaultSize(width: 400, height: 600)
        .windowStyle(.hiddenTitleBar)
    }
}
