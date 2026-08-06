import XCTest
@testable import WeChatAIAssistant

final class SuggestionParserTests: XCTestCase {
    func testSplitsOnDelimiter() {
        let out = SuggestionParser.parse("你好呀|||最近怎么样|||改天约饭")
        XCTAssertEqual(out, ["你好呀", "最近怎么样", "改天约饭"])
    }

    func testTrimsAndDropsEmpty() {
        let out = SuggestionParser.parse("  你好呀 ||| ||| 改天约饭\n")
        XCTAssertEqual(out, ["你好呀", "改天约饭"])
    }

    func testStripsLeadingNumbering() {
        let out = SuggestionParser.parse("1. 你好呀|||2、改天约饭")
        XCTAssertEqual(out, ["你好呀", "改天约饭"])
    }

    func testEmptyInputYieldsEmpty() {
        XCTAssertEqual(SuggestionParser.parse("   "), [])
    }
}
