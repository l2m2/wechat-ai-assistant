import ScreenCaptureKit
import CoreGraphics

enum WindowCapturer {
    enum CaptureError: Error { case windowNotFound }

    // Capture a specific window by id (works across Spaces / occlusion).
    // Requires Screen Recording permission. 1x scale keeps token cost/legibility balanced.
    static func capture(windowID: CGWindowID) async throws -> CGImage {
        let content = try await SCShareableContent.current
        guard let win = content.windows.first(where: { $0.windowID == windowID }) else {
            throw CaptureError.windowNotFound
        }
        let filter = SCContentFilter(desktopIndependentWindow: win)
        let cfg = SCStreamConfiguration()
        cfg.width = Int(win.frame.width)
        cfg.height = Int(win.frame.height)
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
    }
}
