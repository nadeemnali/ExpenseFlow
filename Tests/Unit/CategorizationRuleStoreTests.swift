import XCTest
@testable import ExpenseFlow

final class CategorizationRuleStoreTests: XCTestCase {
    private var sut: CategorizationRuleStore!

    override func setUp() {
        super.setUp()
        UserDefaults.standard.removeObject(forKey: "ExpenseFlow.categorizationRules")
        sut = CategorizationRuleStore()
    }

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: "ExpenseFlow.categorizationRules")
        sut = nil
        super.tearDown()
    }

    func testAddRuleAndMatch() {
        sut.addRule(keyword: "uber", targetCategory: .transport)

        let match = sut.matchingCategory(for: "Uber ride home")

        XCTAssertEqual(match, .transport)
    }

    func testDuplicateRuleIsIgnored() {
        sut.addRule(keyword: "netflix", targetCategory: .entertainment)
        sut.addRule(keyword: "Netflix", targetCategory: .other)

        XCTAssertEqual(sut.rules.count, 1)
    }
}
