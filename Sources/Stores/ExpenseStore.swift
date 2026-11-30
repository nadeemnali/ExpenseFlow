import Foundation
import Combine
import os.log

final class ExpenseStore: ObservableObject {
    @Published private(set) var expenses: [Expense] = []
    @Published var saveError: String?

    private let fileName = "expenses.json"
    private let lastAutoGenerateKey = "ExpenseFlow.lastAutoGenerate"
    private var cancellables = Set<AnyCancellable>()

    init() {
        load()
        $expenses
            .dropFirst()
            .sink { [weak self] _ in
                self?.save()
            }
            .store(in: &cancellables)
    }
    
    func autoGenerateRecurringExpenses(from recurringExpenseStore: RecurringExpenseStore) {
        let today = Calendar.current.startOfDay(for: Date())
        let calendar = Calendar.current
        let lastGenerate = (UserDefaults.standard.object(forKey: lastAutoGenerateKey) as? Date)
            .map { calendar.startOfDay(for: $0) }
        
        // Generate once per day maximum
        if let lastGenerate = lastGenerate,
           calendar.isDateInToday(lastGenerate) {
            return
        }

        let generationStart = lastGenerate
            .flatMap { calendar.date(byAdding: .day, value: 1, to: $0) }
            ?? today

        for recurring in recurringExpenseStore.activeRecurringExpenses {
            for dueDate in recurring.dueDates(from: generationStart, through: today) {
                let expense = Expense(
                    title: recurring.title,
                    amount: recurring.amount,
                    category: recurring.category,
                    date: dueDate,
                    notes: "From: \(recurring.frequency.label) recurring expense"
                )

                if !hasMatchingGeneratedExpense(for: expense) {
                    addExpense(expense)
                }
            }
        }
        
        UserDefaults.standard.set(today, forKey: lastAutoGenerateKey)
        UserDefaults.standard.synchronize()
        AppLogger.log("Auto-generated recurring expenses", category: .storage, level: .debug)
    }

    func addExpense(_ expense: Expense) {
        guard expense.amount > 0 else {
            AppLogger.log("Failed to add expense: amount must be positive", category: .storage, level: .default)
            return
        }
        expenses.insert(expense, at: 0)
        save()
    }

    func addExpenses(_ newExpenses: [Expense]) {
        let valid = newExpenses.filter { $0.amount > 0 }
        guard !valid.isEmpty else { return }
        expenses = (valid + expenses).sorted(by: { $0.date > $1.date })
        save()
    }

    func deleteExpense(id: UUID) {
        if let existing = expenses.first(where: { $0.id == id }),
           let receiptImageFileName = existing.receiptImageFileName {
            ImageStorageManager.shared.deleteReceiptImage(fileName: receiptImageFileName)
        }
        expenses.removeAll { $0.id == id }
        save()
    }

    func updateExpense(_ updated: Expense) {
        guard let index = expenses.firstIndex(where: { $0.id == updated.id }) else {
            AppLogger.log("Failed to update expense: not found", category: .storage, level: .default)
            return
        }

        if let oldFileName = expenses[index].receiptImageFileName,
           oldFileName != updated.receiptImageFileName {
            ImageStorageManager.shared.deleteReceiptImage(fileName: oldFileName)
        }

        expenses[index] = updated
        save()
    }

    func bulkRecategorize(expenseIDs: Set<UUID>, to category: ExpenseCategory) -> Int {
        guard !expenseIDs.isEmpty else { return 0 }
        var changed = 0
        for index in expenses.indices {
            guard expenseIDs.contains(expenses[index].id) else { continue }
            if expenses[index].category != category || expenses[index].customCategoryName != nil {
                expenses[index].category = category
                expenses[index].customCategoryName = nil
                expenses[index].customCategoryColorHex = nil
                changed += 1
            }
        }
        if changed > 0 {
            save()
        }
        return changed
    }

    func applyCategorizationRules(_ rules: [CategorizationRule]) -> Int {
        guard !rules.isEmpty else { return 0 }

        var changed = 0
        for index in expenses.indices {
            let lowerTitle = expenses[index].title.lowercased()
            guard let matchedRule = rules.first(where: { lowerTitle.contains($0.keyword.lowercased()) }) else {
                continue
            }
            if expenses[index].category != matchedRule.targetCategory || expenses[index].customCategoryName != nil {
                expenses[index].category = matchedRule.targetCategory
                expenses[index].customCategoryName = nil
                expenses[index].customCategoryColorHex = nil
                changed += 1
            }
        }

        if changed > 0 {
            save()
        }
        return changed
    }

    func dailyTotal(for date: Date) -> Double {
        let start = Calendar.current.startOfDay(for: date)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start) ?? date
        return expenses
            .filter { $0.date >= start && $0.date < end }
            .reduce(0) { $0 + $1.amount }
    }

    func monthlyTotal(for date: Date) -> Double {
        let start = date.startOfMonth
        let end = Calendar.current.date(byAdding: .month, value: 1, to: start) ?? date
        return expenses
            .filter { $0.date >= start && $0.date < end }
            .reduce(0) { $0 + $1.amount }
    }

    func totalsByMonth(last count: Int) -> [(month: Date, total: Double)] {
        let calendar = Calendar.current
        let current = Date().startOfMonth
        return (0..<count).reversed().map { offset in
            let month = calendar.date(byAdding: .month, value: -offset, to: current) ?? current
            let total = monthlyTotal(for: month)
            return (month, total)
        }
    }

    func totalsByCategory(forMonth date: Date) -> [(category: ExpenseCategory, total: Double)] {
        let start = date.startOfMonth
        let end = Calendar.current.date(byAdding: .month, value: 1, to: start) ?? date
        let filtered = expenses.filter { $0.date >= start && $0.date < end }
        return ExpenseCategory.allCases.map { category in
            let total = filtered
                .filter { $0.category == category }
                .reduce(0) { $0 + $1.amount }
            return (category, total)
        }.filter { $0.total > 0 }
    }

    func recentExpenses(limit: Int = 6) -> [Expense] {
        Array(expenses.prefix(limit))
    }

    // MARK: - Search & Filter API
    
    func searchExpenses(query: String) -> [Expense] {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else {
            return expenses
        }
        
        let lowercaseQuery = query.lowercased()
        return expenses.filter { expense in
            expense.title.lowercased().contains(lowercaseQuery) ||
            expense.notes.lowercased().contains(lowercaseQuery) ||
            (expense.customCategoryName?.lowercased().contains(lowercaseQuery) ?? false)
        }
    }
    
    func filterByCategory(_ category: ExpenseCategory) -> [Expense] {
        expenses.filter { $0.category == category }
    }
    
    func filterByDateRange(_ start: Date, through end: Date) -> [Expense] {
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: start)
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: end)) ?? end
        
        return expenses.filter { expense in
            expense.date >= startOfDay && expense.date < endOfDay
        }
    }
    
    func filterByAmount(min: Double? = nil, max: Double? = nil) -> [Expense] {
        expenses.filter { expense in
            (min == nil || expense.amount >= min!) &&
            (max == nil || expense.amount <= max!)
        }
    }
    
    func combineFilters(
        query: String? = nil,
        category: ExpenseCategory? = nil,
        startDate: Date? = nil,
        endDate: Date? = nil,
        minAmount: Double? = nil,
        maxAmount: Double? = nil
    ) -> [Expense] {
        var results = expenses
        
        if let query = query, !query.trimmingCharacters(in: .whitespaces).isEmpty {
            results = results.filter { expense in
                let lowercaseQuery = query.lowercased()
                return expense.title.lowercased().contains(lowercaseQuery) ||
                       expense.notes.lowercased().contains(lowercaseQuery)
            }
        }
        
        if let category = category {
            results = results.filter { $0.category == category }
        }
        
        if let startDate = startDate, let endDate = endDate {
            let calendar = Calendar.current
            let startOfDay = calendar.startOfDay(for: startDate)
            let endOfDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: endDate)) ?? endDate
            results = results.filter { $0.date >= startOfDay && $0.date < endOfDay }
        }
        
        if let minAmount = minAmount {
            results = results.filter { $0.amount >= minAmount }
        }
        
        if let maxAmount = maxAmount {
            results = results.filter { $0.amount <= maxAmount }
        }
        
        return results
    }

    func resetToSample() {
        deleteReceiptImages(for: expenses)
        expenses = ExpenseStore.sample
        save()
        AppLogger.log("Reset expenses to sample data", category: .storage, level: .info)
    }

    func clearAll() {
        deleteReceiptImages(for: expenses)
        expenses = []
        save()
        AppLogger.log("Cleared all expenses", category: .storage, level: .info)
    }

    func replaceAll(_ expenses: [Expense]) {
        let oldFileNames = Set(self.expenses.compactMap(\.receiptImageFileName))
        let newFileNames = Set(expenses.compactMap(\.receiptImageFileName))
        let removedFileNames = oldFileNames.subtracting(newFileNames)
        for fileName in removedFileNames {
            ImageStorageManager.shared.deleteReceiptImage(fileName: fileName)
        }

        self.expenses = expenses.sorted(by: { $0.date > $1.date })
        save()
        AppLogger.log("Replaced expenses from backup", category: .storage, level: .info)
    }

    private func load() {
        let url = fileURL
        
        // If file doesn't exist yet, use sample data
        if !FileManager.default.fileExists(atPath: url.path) {
            AppLogger.log("Expenses file not found, using sample data", category: .storage, level: .info)
            expenses = ExpenseStore.sample
            return
        }
        
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode([Expense].self, from: data)
            expenses = decoded.sorted(by: { $0.date > $1.date })
            AppLogger.log("Successfully loaded \(expenses.count) expenses from storage", category: .storage, level: .info)
        } catch {
            AppLogger.error("Failed to load expenses", error: error, category: .storage)
            saveError = "Could not load expenses. Using sample data."
            expenses = ExpenseStore.sample
        }
    }

    func save() {
        let url = fileURL
        
        do {
            let data = try JSONEncoder().encode(expenses)
            try data.write(to: url, options: .atomic)
            saveError = nil
            AppLogger.debug("Expenses saved successfully", category: .storage)
        } catch {
            AppLogger.error("Failed to save expenses", error: error, category: .storage)
            saveError = "Could not save expenses. Changes may be lost."
        }
    }

    private var fileURL: URL {
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        return (directory ?? URL(fileURLWithPath: NSTemporaryDirectory())).appendingPathComponent(fileName)
    }

    private func hasMatchingGeneratedExpense(for expense: Expense) -> Bool {
        let calendar = Calendar.current

        return expenses.contains { existing in
            existing.title == expense.title &&
            existing.amount == expense.amount &&
            existing.category == expense.category &&
            existing.notes == expense.notes &&
            calendar.isDate(existing.date, inSameDayAs: expense.date)
        }
    }

    private func deleteReceiptImages(for expenses: [Expense]) {
        for fileName in expenses.compactMap(\ .receiptImageFileName) {
            ImageStorageManager.shared.deleteReceiptImage(fileName: fileName)
        }
    }

    static let sample: [Expense] = [
        Expense(title: "Matcha latte", amount: 6.5, category: .food, date: Date().addingTimeInterval(-3600 * 5)),
        Expense(title: "Metro pass", amount: 22, category: .transport, date: Date().addingTimeInterval(-3600 * 20)),
        Expense(title: "Yoga class", amount: 18, category: .health, date: Date().addingTimeInterval(-3600 * 26)),
        Expense(title: "Streaming", amount: 12, category: .entertainment, date: Date().addingTimeInterval(-3600 * 48)),
        Expense(title: "Groceries", amount: 54, category: .food, date: Date().addingTimeInterval(-3600 * 72)),
        Expense(title: "Sneakers", amount: 88, category: .shopping, date: Date().addingTimeInterval(-3600 * 96)),
        Expense(title: "Electric bill", amount: 64, category: .utilities, date: Date().addingTimeInterval(-3600 * 120)),
        Expense(title: "Weekend trip", amount: 190, category: .travel, date: Date().addingTimeInterval(-3600 * 240))
    ]
}
