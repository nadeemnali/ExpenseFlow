import Foundation

struct InsightItem: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let detail: String
}

final class SpendingInsightsService {
    func safeToSpendPerDay(
        monthSpending: Double,
        monthlyBudget: Double,
        asOf date: Date = Date()
    ) -> Double {
        guard monthlyBudget > 0 else { return 0 }
        let calendar = Calendar.current
        let remainingBudget = max(monthlyBudget - monthSpending, 0)
        let day = calendar.component(.day, from: date)
        let daysInMonth = calendar.range(of: .day, in: .month, for: date)?.count ?? 30
        let remainingDays = max(daysInMonth - day + 1, 1)
        return remainingBudget / Double(remainingDays)
    }

    func projectedBudgetRunoutDate(
        monthSpending: Double,
        monthlyBudget: Double,
        asOf date: Date = Date()
    ) -> Date? {
        guard monthlyBudget > 0 else { return nil }
        let calendar = Calendar.current
        let monthStart = date.startOfMonth
        let elapsedDays = max((calendar.dateComponents([.day], from: monthStart, to: date).day ?? 0) + 1, 1)
        let dailyBurnRate = monthSpending / Double(elapsedDays)
        guard dailyBurnRate > 0 else { return nil }

        let remaining = monthlyBudget - monthSpending
        if remaining <= 0 {
            return date
        }

        let daysToRunout = Int(ceil(remaining / dailyBurnRate))
        return calendar.date(byAdding: .day, value: daysToRunout, to: date)
    }

    func weeklyInsights(expenses: [Expense], currencyCode: String, now: Date = Date()) -> [InsightItem] {
        let calendar = Calendar.current
        let startCurrent = calendar.date(byAdding: .day, value: -7, to: now) ?? now
        let startPrevious = calendar.date(byAdding: .day, value: -14, to: now) ?? now

        let currentWeek = expenses.filter { $0.date >= startCurrent && $0.date <= now }
        let previousWeek = expenses.filter { $0.date >= startPrevious && $0.date < startCurrent }

        let currentTotal = currentWeek.reduce(0) { $0 + $1.amount }
        let previousTotal = previousWeek.reduce(0) { $0 + $1.amount }
        let delta = currentTotal - previousTotal
        let deltaLabel = Formatters.currencyString(abs(delta), code: currencyCode)

        var insights: [InsightItem] = []
        if previousTotal > 0 {
            let direction = delta >= 0 ? "more" : "less"
            let percent = abs(delta) / previousTotal * 100
            insights.append(
                InsightItem(
                    title: "Weekly change",
                    detail: "You spent \(deltaLabel) (\(String(format: "%.0f", percent))%) \(direction) than last week."
                )
            )
        }

        let topCurrent = topCategory(from: currentWeek)
        let topPrevious = topCategory(from: previousWeek)
        if let topCurrent {
            if let topPrevious, topCurrent.category != topPrevious.category {
                insights.append(
                    InsightItem(
                        title: "Category shift",
                        detail: "\(topCurrent.category.label) became your top category this week."
                    )
                )
            } else {
                insights.append(
                    InsightItem(
                        title: "Top category",
                        detail: "\(topCurrent.category.label) leads this week at \(Formatters.currencyString(topCurrent.total, code: currencyCode))."
                    )
                )
            }
        }

        if insights.isEmpty {
            insights.append(
                InsightItem(
                    title: "No major changes",
                    detail: "Keep logging expenses to unlock smarter weekly insights."
                )
            )
        }

        return insights
    }

    private func topCategory(from expenses: [Expense]) -> (category: ExpenseCategory, total: Double)? {
        let totals = Dictionary(grouping: expenses, by: \.category)
            .mapValues { group in
                group.reduce(0) { $0 + $1.amount }
            }

        guard let best = totals.max(by: { $0.value < $1.value }) else { return nil }
        return (best.key, best.value)
    }
}
