import XCTest
import CoreGraphics
@testable import WeChatAIAssistant

final class CropRectTests: XCTestCase {
    func testChatPaneDropsLeftSidebar() {
        // 1000 wide, sidebar 30% -> chat pane starts at x=300, width=700
        let r = ImageNormalizer.chatPaneRect(imageWidth: 1000, imageHeight: 800, sidebarRatio: 0.3)
        XCTAssertEqual(r, CGRect(x: 300, y: 0, width: 700, height: 800))
    }
}
