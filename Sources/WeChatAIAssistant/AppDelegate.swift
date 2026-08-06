import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        configureStatusButtonImage()
        statusItem.button?.action = #selector(togglePopover)
        statusItem.button?.target = self

        // Let the popover size to the SwiftUI content's ideal height (the view fixes
        // its own width to 380 and its height to content via fixedSize).
        let hosting = NSHostingController(rootView: SuggestionView())
        hosting.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hosting
        popover.behavior = .transient
    }

    /// Use the bundled monochrome logo (bubble + AI spark) as a template image so
    /// it auto-tints for light/dark menu bars. Falls back to an emoji when the
    /// asset is missing (e.g. running unbundled via `swift run`).
    private func configureStatusButtonImage() {
        guard let button = statusItem.button else { return }
        if let url = Bundle.main.url(forResource: "StatusBarIcon", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            image.isTemplate = true
            image.size = NSSize(width: 18, height: 18)
            button.image = image
        } else {
            button.title = "💬"
        }
    }

    @objc private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
