//
//  ContentView.swift
//  ai
//
//  Created by cham on 2026/12/6.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        Group {
            if let url = Env.webURL {
                WebView(url: url)
            } else {
                VStack(spacing: 8) {
                    Text("WEB_URL is missing")
                        .font(.headline)
                    Text("Add WEB_URL=https://… to .env next to the project or the app.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
        }
        .frame(minWidth: 360, maxWidth: 780, minHeight: 580, maxHeight: 700)
        .ignoresSafeArea()
        .background {
            WindowAccessor { window in
                window?.standardWindowButton(.closeButton)?.isHidden = true
                window?.standardWindowButton(.miniaturizeButton)?.isHidden = true
                window?.standardWindowButton(.zoomButton)?.isHidden = true
                WindowManager.shared.register(window)
            }
        }
    }
}

struct WindowAccessor: NSViewRepresentable {
    let onWindowChange: (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            onWindowChange(view.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            onWindowChange(nsView.window)
        }
    }
}
