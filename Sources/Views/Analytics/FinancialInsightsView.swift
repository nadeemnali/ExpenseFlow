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
                    SectionHeader(title: "Insights", subtitle: "Your month at a glance")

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

    private var budgetUsageRatio: Double {
        guard settingsStore.monthlyBudget > 0 else { return 0 }
        return monthlySpend / settingsStore.monthlyBudget
    }

    private var budgetUsagePercent: Int {
        Int((budgetUsageRatio * 100).rounded())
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
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Cashflow", systemImage: "chart.line.uptrend.xyaxis")
                        .font(AppTheme.body(13))
                        .foregroundStyle(AppTheme.ink.opacity(0.7))
                    Spacer()
                    Text("This month")
                        .font(AppTheme.body(11))
                        .foregroundStyle(AppTheme.ink.opacity(0.5))
                }

                HStack(spacing: 10) {
                    insightMetricTile(icon: "arrow.down.circle.fill", label: "Income", value: currency(settingsStore.monthlyIncome), tint: AppTheme.teal)
                    insightMetricTile(icon: "arrow.up.circle.fill", label: "Spent", value: currency(monthlySpend), tint: AppTheme.coral)
                    insightMetricTile(icon: monthlyNet >= 0 ? "checkmark.seal.fill" : "exclamationmark.triangle.fill", label: "Net", value: currency(monthlyNet), tint: monthlyNet >= 0 ? AppTheme.ocean : AppTheme.coral)
                }
            }
        }
    }

    private var budgetPlannerCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Budget plan", systemImage: "gauge.with.dots.needle.67percent")
                        .font(AppTheme.body(13))
                        .foregroundStyle(AppTheme.ink.opacity(0.7))
                    Spacer()
                    Text("\(budgetUsagePercent)% used")
                        .font(AppTheme.body(11))
                        .foregroundStyle(AppTheme.ink.opacity(0.6))
                }

                ProgressView(value: min(max(budgetUsageRatio, 0), 1))
                    .tint(budgetUsageRatio > 1 ? AppTheme.coral : AppTheme.teal)

                HStack(spacing: 10) {
                    budgetInfoChip(title: "Safe/day", value: currency(safeToSpendPerDay), icon: "calendar", tint: AppTheme.ocean)
                    budgetInfoChip(title: "Runout", value: runoutLabel, icon: "clock", tint: AppTheme.coral)
                }

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("What-if: cut flexible spend by \(Int(discretionaryReduction))%")
                        .font(AppTheme.body(12))
                        .foregroundStyle(AppTheme.ink.opacity(0.7))

                    Slider(value: $discretionaryReduction, in: 0...40, step: 1)
                        .tint(AppTheme.ocean)

                    Label("Potential savings: \(currency(projectedSavingsWithReduction))", systemImage: "sparkles")
                        .font(AppTheme.body(12))
                        .foregroundStyle(AppTheme.ocean)
                }
            }
        }
    }

    private var subscriptionsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Label("Subscription hints", systemImage: "creditcard.and.123")
                    .font(AppTheme.body(13))
                    .foregroundStyle(AppTheme.ink.opacity(0.7))

                if subscriptionCandidates.isEmpty {
                    Text("No likely subscriptions found yet")
                        .font(AppTheme.body(11))
                        .foregroundStyle(AppTheme.ink.opacity(0.6))
                } else {
                    ForEach(subscriptionCandidates.prefix(4)) { candidate in
                        HStack(spacing: 10) {
                            Image(systemName: "repeat.circle.fill")
                                .foregroundStyle(AppTheme.ocean)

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
                            .buttonStyle(.bordered)
                            .tint(AppTheme.ocean)
                            .font(AppTheme.body(12))
                        }
                    }
                }
            }
        }
    }

    private var goalsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Label("Savings goals", systemImage: "target")
                    .font(AppTheme.body(13))
                    .foregroundStyle(AppTheme.ink.opacity(0.7))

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
                    Text("Add a goal to track progress")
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

                            Text("\(currency(goal.remainingAmount)) left")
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
                Label("Quick insights", systemImage: "lightbulb.max")
                    .font(AppTheme.body(13))
                    .foregroundStyle(AppTheme.ink.opacity(0.7))

                if weeklyInsights.isEmpty {
                    Text("No highlights yet")
                        .font(AppTheme.body(11))
                        .foregroundStyle(AppTheme.ink.opacity(0.6))
                } else {
                    ForEach(weeklyInsights.prefix(4)) { insight in
                        HStack(spacing: 8) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 12))
                                .foregroundStyle(AppTheme.ocean)
                            Text(insight.title)
                                .font(AppTheme.body(12))
                                .foregroundStyle(AppTheme.ink)
                                .lineLimit(2)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
    }

    private var runoutLabel: String {
        guard let projectedRunoutDate else { return "On track" }
        let days = Calendar.current.dateComponents([.day], from: Date(), to: projectedRunoutDate).day ?? 0
        if days <= 0 { return "Reached" }
        return "\(days)d"
    }

    private func insightMetricTile(icon: String, label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon)
                .foregroundStyle(tint)
            Text(label)
                .font(AppTheme.body(10))
                .foregroundStyle(AppTheme.ink.opacity(0.6))
            Text(value)
                .font(AppTheme.body(12))
                .fontWeight(.semibold)
                .foregroundStyle(AppTheme.ink)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(AppTheme.cloud.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func budgetInfoChip(title: String, value: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(AppTheme.body(10))
                .foregroundStyle(AppTheme.ink.opacity(0.6))
            Text(value)
                .font(AppTheme.body(12))
                .fontWeight(.semibold)
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(AppTheme.cloud.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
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
