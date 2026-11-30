import XCTest
@testable import ExpenseFlow

final class SubscriptionDetectionServiceTests: XCTestCase {
    func testDetectMonthlyCandidate() {
        let calendar = Calendar.current
        let base = Date()
        let expenses = [
            Expense(title: "Netflix", amount: 15.99, category: .entertainment, date: calendar.date(byAdding: .day, value: -90, to: base) ?? base),
            Expense(title: "Netflix", amount: 15.99, category: .entertainment, date: calendar.date(byAdding: .day, value: -60, to: base) ?? base),
            Expense(title: "Netflix", amount: 15.99, category: .entertainment, date: calendar.date(byAdding: .day, value: -30, to: base) ?? base)
        ]

        let result = SubscriptionDetectionService().detectCandidates(from: expenses, asOf: base)

        XCTAssertEqual(result.first?.title, "Netflix")
        XCTAssertEqual(result.first?.frequency, .monthly)
    }
}
