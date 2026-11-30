import XCTest
@testable import ExpenseFlow

final class SpendingInsightsServiceTests: XCTestCase {
    private let sut = SpendingInsightsService()

    func testSafeToSpendPerDayReturnsPositiveValue() {
        let value = sut.safeToSpendPerDay(monthSpending: 400, monthlyBudget: 1000, asOf: Date())
        XCTAssertGreaterThan(value, 0)
    }

    func testProjectedBudgetRunoutDateWhenOverBudgetReturnsDate() {
        let runout = sut.projectedBudgetRunoutDate(monthSpending: 1200, monthlyBudget: 1000, asOf: Date())
        XCTAssertNotNil(runout)
    }

    func testWeeklyInsightsReturnsFallbackWhenNoExpenses() {
        let insights = sut.weeklyInsights(expenses: [], currencyCode: "USD", now: Date())
        XCTAssertFalse(insights.isEmpty)
    }
}
