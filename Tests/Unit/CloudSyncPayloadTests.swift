import XCTest
@testable import ExpenseFlow

final class CloudSyncPayloadTests: XCTestCase {
    func testPayloadEncodeDecodeRoundTrip() throws {
        let payload = CloudSyncPayload(
            updatedAt: Date(),
            expenses: [Expense(title: "Coffee", amount: 4.2, category: .food, date: Date())],
            recurringExpenses: [
                RecurringExpense(
                    title: "Streaming",
                    amount: 12,
                    category: .entertainment,
                    frequency: .monthly,
                    startDate: Date()
                )
            ],
            settings: AppSettings(
                monthlyBudget: 1000,
                monthlyIncome: 3000,
                currencyCode: "USD",
                notificationsEnabled: true,
                budgetAlertsEnabled: true,
                cloudSyncEnabled: true,
                startOfWeek: .monday,
                colorScheme: .system
            ),
            customCategories: [CustomCategory(name: "Pets", colorHex: "#FF6F59")],
            savingsGoals: [SavingsGoal(name: "Emergency", targetAmount: 1000, targetDate: Date())],
            categorizationRules: [CategorizationRule(keyword: "uber", targetCategory: .transport)]
        )

        let data = try JSONEncoder().encode(payload)
        let decoded = try JSONDecoder().decode(CloudSyncPayload.self, from: data)

        XCTAssertEqual(decoded.expenses.count, 1)
        XCTAssertEqual(decoded.recurringExpenses.count, 1)
        XCTAssertEqual(decoded.settings.cloudSyncEnabled, true)
        XCTAssertEqual(decoded.customCategories.count, 1)
        XCTAssertEqual(decoded.savingsGoals.count, 1)
        XCTAssertEqual(decoded.categorizationRules.count, 1)
    }
}
