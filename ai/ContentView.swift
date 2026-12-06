//
//  ContentView.swift
//  ai
//
//  Created by cham on 2026/12/6.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack {
            Image(systemName: "globe")
                .imageScale(.large)
                .foregroundStyle(.tint)
            Text("Hello, world!")
        }
        .padding()
        .background {
            WindowAccessor { window in
                // window?.standardWindowButton(.closeButton)?.isHidden = true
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
