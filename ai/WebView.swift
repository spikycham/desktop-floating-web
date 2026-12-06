//
//  WebView.swift
//  ai
//

import SwiftUI
import WebKit

struct WebView: NSViewRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator {
        Coordinator(allowedHost: url.host)
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = true
        webView.uiDelegate = context.coordinator
        #if DEBUG
        // Safari > Develop > <Mac> > AI: inspect the page, see media/JS errors.
        webView.isInspectable = true
        #endif
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        // Fixed URL: only (re)load if something else ended up loaded.
        if webView.url != url, !webView.isLoading {
            webView.load(URLRequest(url: url))
        }
    }

    /// Answers WebKit's per-page media-capture questions. `.prompt` lets macOS
    /// show the real TCC dialog (and records the choice in Privacy settings).
    ///
    /// Every origin is allowed to *ask*, because sites often serve voice UI
    /// from a sibling host/iframe, and a host check breaks them silently. The
    /// actual gate is macOS TCC: the user decides once per app.
    final class Coordinator: NSObject, WKUIDelegate {
        init(allowedHost: String?) {
            _ = allowedHost
        }

        func webView(
            _ webView: WKWebView,
            requestMediaCapturePermissionFor origin: WKSecurityOrigin,
            initiatedByFrame frame: WKFrameInfo,
            type: WKMediaCaptureType,
            decisionHandler: @escaping (WKPermissionDecision) -> Void
        ) {
            decisionHandler(.prompt)
        }
    }
}
