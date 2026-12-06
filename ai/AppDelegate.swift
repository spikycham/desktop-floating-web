//
//  AppDelegate.swift
//  ai
//

import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Hot key toggles the panel: focus it, or hide it when already focused.
        HotKeyManager.shared.onTrigger = {
            WindowManager.shared.toggle()
        }

        // Option+Space shortcut.
        HotKeyManager.shared.register()



        // ‘⌥Space’ is the only window shortcut: drop Close (⌘W) and Minimize
        // (⌘M) from the menus once AppKit has built them.
        DispatchQueue.main.async {
            if let mainMenu = NSApp.mainMenu {
                Self.removeWindowShortcuts(in: mainMenu)
            }
        }
    }

    private static func removeWindowShortcuts(in menu: NSMenu) {
        for item in menu.items {
            if let submenu = item.submenu {
                removeWindowShortcuts(in: submenu)
            }
            guard let action = item.action else { continue }
            if action == #selector(NSWindow.performClose(_:)) ||
                action == #selector(NSWindow.performMiniaturize(_:)) {
                menu.removeItem(item)
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
