import XCTest
@testable import WeChatAIAssistant

final class SceneCatalogTests: XCTestCase {
    func testCatalogHasNineScenesPlusGeneral() {
        XCTAssertEqual(SceneCatalog.all.count, 10)
    }

    func testWorkClientStyles() {
        let s = SceneCatalog.all.first { $0.id == "work.client" }
        XCTAssertEqual(s?.styles, ["正式", "委婉", "简短干练"])
    }

    func testGroupedOrderIsWorkSocialGeneral() {
        let cats = SceneCatalog.grouped().map { $0.0 }
        XCTAssertEqual(cats, [.work, .social, .general])
    }

    func testGroupedCounts() {
        let dict = Dictionary(uniqueKeysWithValues: SceneCatalog.grouped().map { ($0.0, $0.1.count) })
        XCTAssertEqual(dict[.work], 5)
        XCTAssertEqual(dict[.social], 4)
        XCTAssertEqual(dict[.general], 1)
    }
}
