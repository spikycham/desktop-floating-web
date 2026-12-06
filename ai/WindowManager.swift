//
//  WindowManager.swift
//  ai
//

import AppKit
import QuartzCore
import WebKit

final class WindowManager: NSObject, NSWindowDelegate {
    static let shared = WindowManager()

    private weak var window: NSWindow?
    private var activityToken: NSObjectProtocol?
    private var dragMonitors: [Any] = []
    private var zoomMonitor: Any?
    private var frameObserver: NSObjectProtocol?
    private var mouseDownLocation: NSPoint?
    private let dragBandHeight: CGFloat = 24
    private let zoomStep: CGFloat = 0.1
    private let zoomRange: ClosedRange<CGFloat> = 0.5...3.0
    private let minContentSize = NSSize(width: 360, height: 580)
    private let maxContentSize = NSSize(width: 780, height: 700)
    private let fadeDuration: TimeInterval = 0.10
    private var transitionToken = 0
    private var fadeTimer: Timer?
    private var isHiding = false
    private var suppressUnhideAlphaFix = false
    private var unhideObserver: NSObjectProtocol?

    private override init() {}

    func register(_ window: NSWindow?) {
        guard let window else { return }

        configureChrome(for: window)

        guard self.window !== window else { return }
        self.window = window
        window.isReleasedWhenClosed = false
        window.delegate = self

        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        installDragMonitors()
        installZoomMonitor()
        installFrameGuard(for: window)
        installUnhideGuard(for: window)
        DispatchQueue.main.async { [weak self, weak window] in
            guard let self, let window else { return }
            self.clampContentSize(of: window)
        }
    }

    /// State restoration and SwiftUI layout can set a frame bigger than
    /// `contentMaxSize` (it only constrains interactive resizing), so re-clamp
    /// on every resize.
    private func installFrameGuard(for window: NSWindow) {
        guard frameObserver == nil else { return }

        frameObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification,
            object: window,
            queue: .main
        ) { [weak self, weak window] _ in
            guard let self, let window else { return }
            self.clampContentSize(of: window)
        }
    }

    /// Removes every trace of the title bar: no bar, no separator line, content
    /// extends into the full window height.
    private func configureChrome(for window: NSWindow) {
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.styleMask.insert(.fullSizeContentView)
        window.isMovableByWindowBackground = true
        window.backgroundColor = .windowBackgroundColor

        // SwiftUI's .frame(max…) only constrains layout, not the NSWindow, so
        // hard-clamp the window's resizable range here.
        window.contentMinSize = minContentSize
        window.contentMaxSize = maxContentSize
        clampContentSize(of: window)

        // Float above every other app, keep floating when the app is inactive,
        // and stay visible over full-screen spaces too.
        window.animationBehavior = .none   // we animate alpha ourselves
        window.level = .floating
        window.hidesOnDeactivate = false
    }

    /// `contentMaxSize` only limits interactive resizing; a restored or
    /// programmatic frame can still be bigger, so squeeze the live frame too.
    /// Uses independent constants because SwiftUI may reset the window's own
    /// min/max size properties after we set them.
    private func clampContentSize(of window: NSWindow) {
        window.contentMinSize = minContentSize
        window.contentMaxSize = maxContentSize

        let current = window.contentRect(forFrameRect: window.frame).size
        let clamped = NSSize(
            width: min(max(current.width, minContentSize.width), maxContentSize.width),
            height: min(max(current.height, minContentSize.height), maxContentSize.height)
        )

        guard clamped != current else { return }
        window.setContentSize(clamped)
    }

    /// Dock-icon reopen (`NSApp.unhide`) shows the window while its alpha is
    /// still near 0 from the last fade-out. Restore opacity so it is not a
    /// invisible panel, but never fight an in-flight fade.
    private func installUnhideGuard(for window: NSWindow) {
        guard unhideObserver == nil else { return }

        unhideObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didUnhideNotification,
            object: nil,
            queue: .main
        ) { [weak self, weak window] _ in
            guard let self, let window, !self.suppressUnhideAlphaFix,
                  self.fadeTimer == nil, self.transitionToken >= 0,
                  window.isVisible, window.alphaValue <= 0.99 else { return }
            window.alphaValue = 1
        }
    }

    func windowDidResize(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        clampContentSize(of: window)
    }

    func show() {
        transitionToken += 1
        isHiding = false

        if let window {
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
            // Only jump to transparent when the window is really off screen.
            // Resetting alpha mid-fade is what caused the flash on rapid taps.
            if !window.isVisible || window.alphaValue <= 0.01 {
                window.alphaValue = 0
            }
            // Unhide without the observer below stomping our fade-in start.
            suppressUnhideAlphaFix = true
            NSApp.unhide(nil)
            suppressUnhideAlphaFix = false
            window.makeKeyAndOrderFront(nil)
            clampContentSize(of: window)
            fade(window, to: 1)
        }
        NSApp.activate(ignoringOtherApps: true)
        beginActivity()
    }

    /// Hot key behavior: bring the panel to the front and focus it; if it is
    /// already frontmost and focused, hide it back into the background.
    func toggle() {
        guard let window else { return }

        let isFocused = NSApp.isActive
            && window.isKeyWindow
            && window.isVisible
            && window.alphaValue > 0.01
        if isFocused && !isHiding {
            hide()
        } else {
            show()
        }
    }

    /// There is no title bar, and WKWebView swallows background drags, so window
    /// movement is handled with local event monitors:
    /// - drag from the top 24 pt band (page-header area), or
    /// - ⌘-drag anywhere.
    /// Normal clicks are untouched, so web content stays fully interactive.
    private func installDragMonitors() {
        guard dragMonitors.isEmpty else { return }

        let down = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            self?.mouseDownLocation = event.locationInWindow
            return event
        }

        let dragged = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDragged) { [weak self] event in
            guard let self,
                  let window = self.window,
                  event.window === window,
                  let start = self.mouseDownLocation else { return event }

            let startedInTopBand = start.y >= window.frame.height - self.dragBandHeight
            let commandDrag = event.modifierFlags.contains(.command)
            guard startedInTopBand || commandDrag else { return event }

            self.mouseDownLocation = nil
            window.performDrag(with: event)
            return nil
        }

        dragMonitors = [down, dragged].compactMap { $0 }
    }

    /// ⌘+ / ⌘= zoom in, ⌘- zoom out, ⌘0 reset — applied to `WKWebView.pageZoom`
    /// (same mechanism as Safari: scales the whole page, not just fonts).
    /// Works without building custom menu items and consumes only those keys.
    private func installZoomMonitor() {
        guard zoomMonitor == nil else { return }

        zoomMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.modifierFlags.contains(.command),
                  let webView = Self.focusedWebView() else { return event }

            switch event.charactersIgnoringModifiers ?? "" {
            case "+", "=":
                webView.pageZoom = Self.clamped(webView.pageZoom + self.zoomStep, to: self.zoomRange)
                return nil
            case "-", "_":
                webView.pageZoom = Self.clamped(webView.pageZoom - self.zoomStep, to: self.zoomRange)
                return nil
            case "0":
                webView.pageZoom = 1.0
                return nil
            default:
                return event
            }
        }
    }

    private static func clamped(_ value: CGFloat, to range: ClosedRange<CGFloat>) -> CGFloat {
        min(max(value, range.lowerBound), range.upperBound)
    }

    private static func focusedWebView() -> WKWebView? {
        guard let contentView = NSApp.keyWindow?.contentView else { return nil }
        return findWebView(in: contentView)
    }

    private static func findWebView(in view: NSView) -> WKWebView? {
        if let webView = view as? WKWebView { return webView }
        for subview in view.subviews {
            if let webView = findWebView(in: subview) { return webView }
        }
        return nil
    }

    /// Put the panel to "sleep": window + view state stay alive, but the app is
    /// hidden so macOS App Nap throttles timers, coalesces work and stops
    /// drawing. Focus returns to the previously active app.
    /// Fades out, then hides the app. A newer transition (quick ⌥Space re-show)
    /// cancels the pending hide through `transitionToken`.
    private func hide() {
        transitionToken += 1
        let token = transitionToken
        isHiding = true

        guard let window else {
            endActivity()
            NSApp.hide(nil)
            return
        }

        fade(window, to: 0, duration: fadeDuration * 0.8) { [weak self, weak window] in
            guard let self, self.transitionToken == token, let window else { return }
            self.isHiding = false
            self.endActivity()
            NSApp.hide(nil)
            // Do NOT reset alphaValue here: it runs while the window is still
            // on screen for one frame and flashes the opaque background.
            // show() re-arms alpha when the window is really invisible.
        }
    }

    /// Frame-stepped alpha fade.
    /// `window.animator().alphaValue` is unreliable here: SwiftUI's hosting view
    /// runs its transactions with implicit animations disabled, so the animator
    /// proxy snaps instead of animating. Driving alphaValue from a timer always
    /// works and costs ~11 frames for 180 ms.
    private func fade(_ window: NSWindow,
                      to target: CGFloat,
                      duration: TimeInterval? = nil,
                      completion: (() -> Void)? = nil) {
        let duration = duration ?? fadeDuration
        let start = window.alphaValue

        fadeTimer?.invalidate()
        fadeTimer = nil

        guard duration > 0, start != target else {
            window.alphaValue = target
            completion?()
            return
        }

        let startTime = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self, weak window] timer in
            guard let self, let window else {
                timer.invalidate()
                return
            }

            let progress = min((CACurrentMediaTime() - startTime) / duration, 1)
            // easeOutCubic when appearing, easeInCubic when disappearing
            let eased = target > start ? 1 - pow(1 - progress, 3) : pow(progress, 3)
            window.alphaValue = start + (target - start) * CGFloat(eased)

            if progress >= 1 {
                timer.invalidate()
                self.fadeTimer = nil
                completion?()
            }
        }

        RunLoop.main.add(timer, forMode: .common)
        fadeTimer = timer
    }

    /// While the panel is on screen, opt out of App Nap so the UI stays snappy.
    private func beginActivity() {
        guard activityToken == nil else { return }
        activityToken = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep,
            reason: "Panel visible"
        )
    }

    /// Releasing the token lets App Nap suspend the app while it is hidden.
    private func endActivity() {
        if let activityToken {
            ProcessInfo.processInfo.endActivity(activityToken)
            self.activityToken = nil
        }
    }

    // Close button (and any programmatic close) puts the panel to sleep instead
    // of destroying it, so `⌥Space` revives the exact same state.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        hide()
        return false
    }
}
