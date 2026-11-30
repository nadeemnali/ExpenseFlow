import XCTest
@testable import ExpenseFlow

final class CSVImporterTests: XCTestCase {
    func testImportParsesValidRows() throws {
        let csv = "Date,Title,Category,Amount,Notes\n2026-11-01,Coffee,Food,4.5,Morning\n2026-11-02,Taxi,Transport,12.0,Airport"
        let data = try XCTUnwrap(csv.data(using: .utf8))

        let imported = try CSVImporter.parseExpenses(from: data)

        XCTAssertEqual(imported.count, 2)
        XCTAssertEqual(imported[0].category, .food)
        XCTAssertEqual(imported[1].category, .transport)
    }

    func testImportUnknownCategoryFallsBackToOther() throws {
        let csv = "Date,Title,Category,Amount\n2026-11-01,Some Charge,Random,9.5"
        let data = try XCTUnwrap(csv.data(using: .utf8))

        let imported = try CSVImporter.parseExpenses(from: data)

        XCTAssertEqual(imported.first?.category, .other)
        XCTAssertEqual(imported.first?.customCategoryName, "Random")
    }
}
