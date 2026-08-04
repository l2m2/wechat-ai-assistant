import AppKit

// Entry point. Menu-bar-only app: no dock icon, no main window.
@main
enum App {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
