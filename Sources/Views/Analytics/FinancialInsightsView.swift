import SwiftUI

struct FinancialInsightsView: View {
    @EnvironmentObject private var expenseStore: ExpenseStore
    @EnvironmentObject private var recurringExpenseStore: RecurringExpenseStore
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var savingsGoalStore: SavingsGoalStore

    @State private var discretionaryReduction: Double = 10
    @State private var goalName: String = ""
    @State private var goalAmount: String = ""
    @State private var goalDate: Date = Calendar.current.date(byAdding: .month, value: 3, to: Date()) ?? Date()

    private let insightsService = SpendingInsightsService()
    private let subscriptionService = SubscriptionDetectionService()

    var body: some View {
        BackgroundView {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    SectionHeader(title: "Insights", subtitle: "Forecasts, goals, and automation")

                    cashflowCard
                    budgetPlannerCard
                    subscriptionsCard
                    goalsCard
                    weeklyInsightsCard
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
            }
            .tabBarPadding()
        }
        .navigationTitle("Insights")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var monthlySpend: Double {
        expenseStore.monthlyTotal(for: Date())
    }

    private var monthlyNet: Double {
        settingsStore.monthlyIncome - monthlySpend
    }

    private var projectedRunoutDate: Date? {
        insightsService.projectedBudgetRunoutDate(
            monthSpending: monthlySpend,
            monthlyBudget: settingsStore.monthlyBudget
        )
    }

    private var safeToSpendPerDay: Double {
        insightsService.safeToSpendPerDay(
            monthSpending: monthlySpend,
            monthlyBudget: settingsStore.monthlyBudget
        )
    }

    private var monthlyDiscretionarySpend: Double {
        let discretionary: Set<ExpenseCategory> = [.food, .entertainment, .shopping, .travel]
        let monthStart = Date().startOfMonth
        let monthEnd = Calendar.current.date(byAdding: .month, value: 1, to: monthStart) ?? Date()
        return expenseStore.expenses
            .filter { $0.date >= monthStart && $0.date < monthEnd && discretionary.contains($0.category) }
            .reduce(0) { $0 + $1.amount }
    }

    private var projectedSavingsWithReduction: Double {
        monthlyDiscretionarySpend * (discretionaryReduction / 100)
    }

    private var subscriptionCandidates: [SubscriptionCandidate] {
        subscriptionService.detectCandidates(from: expenseStore.expenses)
            .filter { candidate in
                !recurringExpenseStore.recurringExpenses.contains(where: {
                    $0.title.caseInsensitiveCompare(candidate.title) == .orderedSame
                })
            }
    }

    private var weeklyInsights: [InsightItem] {
        insightsService.weeklyInsights(expenses: expenseStore.expenses, currencyCode: settingsStore.currencyCode)
    }

    private var cashflowCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Cashflow", subtitle: "Income vs spending this month")

                HStack {
                    metricColumn(label: "Income", value: currency(settingsStore.monthlyIncome), color: AppTheme.teal)
                    Spacer()
                    metricColumn(label: "Spent", value: currency(monthlySpend), color: AppTheme.coral)
                    Spacer()
                    metricColumn(label: "Net", value: currency(monthlyNet), color: monthlyNet >= 0 ? AppTheme.ocean : AppTheme.coral)
                }
            }
        }
    }

    private var budgetPlannerCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Budget planner", subtitle: "Safe-to-spend + what-if")

                Text("Safe to spend daily: \(currency(safeToSpendPerDay))")
                    .font(AppTheme.body(13))
                    .foregroundStyle(AppTheme.ink)

                if let projectedRunoutDate {
                    Text("Projected budget runout: \(projectedRunoutDate.dayLabel)")
                        .font(AppTheme.body(12))
                        .foregroundStyle(AppTheme.ink.opacity(0.65))
                } else {
                    Text("Not enough data to estimate budget runout yet.")
                        .font(AppTheme.body(12))
                        .foregroundStyle(AppTheme.ink.opacity(0.65))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Reduce discretionary spend by \(Int(discretionaryReduction))%")
                        .font(AppTheme.body(12))
                        .foregroundStyle(AppTheme.ink.opacity(0.7))

                    Slider(value: $discretionaryReduction, in: 0...40, step: 1)
                        .tint(AppTheme.ocean)

                    Text("Estimated monthly savings: \(currency(projectedSavingsWithReduction))")
                        .font(AppTheme.body(12))
                        .foregroundStyle(AppTheme.ocean)
                }
            }
        }
    }

    private var subscriptionsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Subscription detection", subtitle: "Potential recurring charges")

                if subscriptionCandidates.isEmpty {
                    Text("No recurring candidates detected yet.")
                        .font(AppTheme.body(12))
                        .foregroundStyle(AppTheme.ink.opacity(0.6))
                } else {
                    ForEach(subscriptionCandidates.prefix(4)) { candidate in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(candidate.title)
                                    .font(AppTheme.body(13))
                                    .foregroundStyle(AppTheme.ink)
                                Text("\(candidate.frequency.label) • \(currency(candidate.averageAmount))")
                                    .font(AppTheme.body(11))
                                    .foregroundStyle(AppTheme.ink.opacity(0.6))
                            }

                            Spacer()

                            Button("Track") {
                                recurringExpenseStore.add(candidate.asRecurringExpense())
                            }
                            .font(AppTheme.body(12))
                            .foregroundStyle(AppTheme.ocean)
                        }
                    }
                }
            }
        }
    }

    private var goalsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Savings goals", subtitle: "Goal-based planning")

                HStack(spacing: 8) {
                    TextField("Goal name", text: $goalName)
                        .padding(10)
                        .background(AppTheme.cloud.opacity(0.9))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    TextField("Amount", text: $goalAmount)
                        .keyboardType(.decimalPad)
                        .padding(10)
                        .frame(width: 96)
                        .background(AppTheme.cloud.opacity(0.9))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                DatePicker("Target", selection: $goalDate, displayedComponents: .date)
                    .font(AppTheme.body(12))

                Button("Add goal") {
                    let amount = Double(goalAmount.replacingOccurrences(of: ",", with: ".")) ?? 0
                    savingsGoalStore.addGoal(name: goalName, targetAmount: amount, targetDate: goalDate)
                    goalName = ""
                    goalAmount = ""
                    goalDate = Calendar.current.date(byAdding: .month, value: 3, to: Date()) ?? Date()
                }
                .buttonStyle(PrimaryButtonStyle())

                if savingsGoalStore.goals.isEmpty {
                    Text("No goals yet.")
                        .font(AppTheme.body(12))
                        .foregroundStyle(AppTheme.ink.opacity(0.6))
                } else {
                    ForEach(savingsGoalStore.goals.prefix(3)) { goal in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(goal.name)
                                    .font(AppTheme.body(13))
                                Spacer()
                                Text("\(Int(goal.progress * 100))%")
                                    .font(AppTheme.body(11))
                                    .foregroundStyle(AppTheme.ink.opacity(0.6))
                            }

                            ProgressView(value: goal.progress)
                                .tint(AppTheme.teal)

                            Text("Remaining: \(currency(goal.remainingAmount))")
                                .font(AppTheme.body(11))
                                .foregroundStyle(AppTheme.ink.opacity(0.6))
                        }
                    }
                }
            }
        }
    }

    private var weeklyInsightsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "Insights feed", subtitle: "Weekly highlights")

                ForEach(weeklyInsights) { insight in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(insight.title)
                            .font(AppTheme.body(13))
                            .foregroundStyle(AppTheme.ink)
                        Text(insight.detail)
                            .font(AppTheme.body(11))
                            .foregroundStyle(AppTheme.ink.opacity(0.65))
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func metricColumn(label: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(AppTheme.body(11))
                .foregroundStyle(AppTheme.ink.opacity(0.6))
            Text(value)
                .font(AppTheme.title(16))
                .foregroundStyle(color)
        }
    }

    private func currency(_ value: Double) -> String {
        Formatters.currencyString(value, code: settingsStore.currencyCode)
    }
}

#Preview {
    NavigationStack {
        FinancialInsightsView()
            .environmentObject(ExpenseStore())
            .environmentObject(RecurringExpenseStore())
            .environmentObject(SettingsStore())
            .environmentObject(SavingsGoalStore())
    }
}
