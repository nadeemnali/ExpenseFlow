import Foundation

struct SubscriptionCandidate: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let category: ExpenseCategory
    let averageAmount: Double
    let frequency: RecurrenceFrequency
    let confidence: Double
    let nextExpectedDate: Date

    func asRecurringExpense() -> RecurringExpense {
        RecurringExpense(
            title: title,
            amount: averageAmount,
            category: category,
            frequency: frequency,
            startDate: nextExpectedDate
        )
    }
}

final class SubscriptionDetectionService {
    func detectCandidates(from expenses: [Expense], asOf date: Date = Date()) -> [SubscriptionCandidate] {
        let minimumDate = Calendar.current.date(byAdding: .month, value: -6, to: date) ?? date
        let recent = expenses.filter { $0.date >= minimumDate }

        let groups = Dictionary(grouping: recent) { normalizedTitle(for: $0.title) }

        let candidates = groups.compactMap { (_, items) -> SubscriptionCandidate? in
            guard items.count >= 3 else { return nil }
            let sorted = items.sorted { $0.date < $1.date }
            let intervals = zip(sorted.dropFirst(), sorted).map { newer, older in
                Double(Calendar.current.dateComponents([.day], from: older.date, to: newer.date).day ?? 0)
            }
            guard !intervals.isEmpty else { return nil }

            let avgInterval = intervals.reduce(0, +) / Double(intervals.count)
            guard let frequency = frequency(forAverageInterval: avgInterval) else { return nil }

            let amounts = sorted.map(\.amount)
            let avgAmount = amounts.reduce(0, +) / Double(amounts.count)
            let variance = amounts.reduce(0) { partial, amount in
                partial + pow(amount - avgAmount, 2)
            } / Double(amounts.count)
            let stdDev = sqrt(variance)
            let coefficient = avgAmount > 0 ? stdDev / avgAmount : 1
            guard coefficient <= 0.2 else { return nil }

            let confidence = max(0.1, min(0.99, 1.0 - coefficient))
            let latest = sorted.last?.date ?? date
            let nextExpected = Calendar.current.date(byAdding: .day, value: frequency.daysInterval, to: latest) ?? latest
            let representative = sorted.last!

            return SubscriptionCandidate(
                title: representative.title,
                category: representative.category,
                averageAmount: avgAmount,
                frequency: frequency,
                confidence: confidence,
                nextExpectedDate: nextExpected
            )
        }

        return candidates
            .sorted { $0.confidence > $1.confidence }
    }

    private func normalizedTitle(for title: String) -> String {
        title
            .lowercased()
            .replacingOccurrences(of: "[^a-z ]", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func frequency(forAverageInterval days: Double) -> RecurrenceFrequency? {
        switch days {
        case 6...8:
            return .weekly
        case 13...16:
            return .biweekly
        case 25...35:
            return .monthly
        case 80...100:
            return .quarterly
        case 330...395:
            return .yearly
        default:
            return nil
        }
    }
}
