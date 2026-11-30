import Foundation

struct CloudSyncPayload: Codable {
    let schemaVersion: Int
    let updatedAt: Date
    let expenses: [Expense]
    let recurringExpenses: [RecurringExpense]
    let settings: AppSettings
    let customCategories: [CustomCategory]
    let savingsGoals: [SavingsGoal]
    let categorizationRules: [CategorizationRule]

    init(
        schemaVersion: Int = 1,
        updatedAt: Date = Date(),
        expenses: [Expense],
        recurringExpenses: [RecurringExpense],
        settings: AppSettings,
        customCategories: [CustomCategory],
        savingsGoals: [SavingsGoal],
        categorizationRules: [CategorizationRule]
    ) {
        self.schemaVersion = schemaVersion
        self.updatedAt = updatedAt
        self.expenses = expenses
        self.recurringExpenses = recurringExpenses
        self.settings = settings
        self.customCategories = customCategories
        self.savingsGoals = savingsGoals
        self.categorizationRules = categorizationRules
    }
}
