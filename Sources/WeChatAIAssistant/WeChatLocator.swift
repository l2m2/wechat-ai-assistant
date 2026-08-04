import CoreGraphics
import Foundation

struct WeChatWindow {
    let id: CGWindowID
    let bounds: CGRect
}

enum WeChatLocator {
    // Pick the WeChat window with layer==0 and the largest area (the main chat window).
    static func mainWindow() -> WeChatWindow? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        var best: WeChatWindow?
        var bestArea: CGFloat = -1
        for window in list {
            let owner = (window[kCGWindowOwnerName as String] as? String) ?? ""
            guard owner.contains("WeChat") || owner.contains("微信") else { continue }
            guard (window[kCGWindowLayer as String] as? Int) == 0 else { continue }
            guard let bounds = window[kCGWindowBounds as String] as? [String: CGFloat],
                  let id = window[kCGWindowNumber as String] as? Int else { continue }
            let rect = CGRect(
                x: bounds["X"] ?? 0, y: bounds["Y"] ?? 0,
                width: bounds["Width"] ?? 0, height: bounds["Height"] ?? 0
            )
            let area = rect.width * rect.height
            if area > bestArea {
                bestArea = area
                best = WeChatWindow(id: CGWindowID(id), bounds: rect)
            }
        }
        return best
    }
}
