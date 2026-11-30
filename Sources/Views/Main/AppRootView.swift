import SwiftUI

struct AppRootView: View {
    @EnvironmentObject private var onboardingStore: OnboardingStore
    @EnvironmentObject private var expenseStore: ExpenseStore
    @EnvironmentObject private var recurringExpenseStore: RecurringExpenseStore
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var customCategoryStore: CustomCategoryStore
    @EnvironmentObject private var savingsGoalStore: SavingsGoalStore
    @EnvironmentObject private var categorizationRuleStore: CategorizationRuleStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSplash = true
    @State private var isApplyingCloudState = false

    private let cloudSyncService = CloudSyncService.shared
    private let localMutationKey = "ExpenseFlow.localMutationAt"

    var body: some View {
        Group {
            if showSplash {
                SplashView()
                    .transition(.opacity)
            } else if onboardingStore.hasSeenOnboarding {
                AuthRootView()
                    .transition(.opacity)
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: onboardingStore.hasSeenOnboarding)
        .animation(.easeInOut(duration: 0.35), value: showSplash)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                withAnimation {
                    showSplash = false
                }
            }

            synchronizeRecurringFeatures()
            synchronizeBudgetAlerts()
            synchronizeCloudIfNeeded()
        }
        .onChange(of: recurringExpenseStore.recurringExpenses) { _ in
            synchronizeRecurringFeatures()
        }
        .onChange(of: settingsStore.notificationsEnabled) { _ in
            synchronizeReminderSchedule()
        }
        .onChange(of: settingsStore.budgetAlertsEnabled) { newValue in
            if newValue {
                synchronizeBudgetAlerts()
            } else {
                BudgetAlertService.shared.clearBudgetAlerts()
            }
        }
        .onChange(of: scenePhase) { newPhase in
            guard newPhase == .active else { return }
            synchronizeRecurringFeatures()
            synchronizeBudgetAlerts()
            synchronizeCloudIfNeeded()
        }
        .onChange(of: settingsStore.cloudSyncEnabled) { enabled in
            guard enabled else { return }
            synchronizeCloudIfNeeded()
        }
        .onChange(of: expenseStore.expenses) { _ in
            registerLocalMutationAndPushIfNeeded()
        }
        .onChange(of: recurringExpenseStore.recurringExpenses) { _ in
            registerLocalMutationAndPushIfNeeded()
        }
        .onChange(of: customCategoryStore.categories) { _ in
            registerLocalMutationAndPushIfNeeded()
        }
        .onChange(of: savingsGoalStore.goals) { _ in
            registerLocalMutationAndPushIfNeeded()
        }
        .onChange(of: categorizationRuleStore.rules) { _ in
            registerLocalMutationAndPushIfNeeded()
        }
        .onChange(of: settingsStore.snapshot) { _ in
            registerLocalMutationAndPushIfNeeded()
        }
    }

    private func synchronizeRecurringFeatures() {
        expenseStore.autoGenerateRecurringExpenses(from: recurringExpenseStore)
        synchronizeReminderSchedule()
    }

    private func synchronizeReminderSchedule() {
        BillReminderService.shared.syncReminders(
            isEnabled: settingsStore.notificationsEnabled,
            from: recurringExpenseStore,
            currencyCode: settingsStore.currencyCode
        )
    }
    
    private func synchronizeBudgetAlerts() {
        guard settingsStore.budgetAlertsEnabled else {
            BudgetAlertService.shared.clearBudgetAlerts()
            return
        }
        
        let currentMonthlySpending = expenseStore.monthlyTotal(for: Date())
        let projectedDaysToExceed = projectedDaysToBudgetExceed(
            currentMonthlySpending: currentMonthlySpending,
            monthlyBudget: settingsStore.monthlyBudget,
            asOf: Date()
        )
        BudgetAlertService.shared.checkAndScheduleBudgetAlert(
            currentMonthlySpending: currentMonthlySpending,
            monthlyBudget: settingsStore.monthlyBudget,
            currencyCode: settingsStore.currencyCode,
            projectedDaysToExceed: projectedDaysToExceed
        )
    }

    private func projectedDaysToBudgetExceed(
        currentMonthlySpending: Double,
        monthlyBudget: Double,
        asOf date: Date
    ) -> Int? {
        guard monthlyBudget > 0, currentMonthlySpending > 0 else { return nil }
        let calendar = Calendar.current
        let monthStart = date.startOfMonth
        let elapsedDays = max((calendar.dateComponents([.day], from: monthStart, to: date).day ?? 0) + 1, 1)
        let dailyBurnRate = currentMonthlySpending / Double(elapsedDays)
        guard dailyBurnRate > 0 else { return nil }

        let remaining = monthlyBudget - currentMonthlySpending
        if remaining <= 0 { return 0 }
        return Int(ceil(remaining / dailyBurnRate))
    }

    private func registerLocalMutationAndPushIfNeeded() {
        guard settingsStore.cloudSyncEnabled, !isApplyingCloudState else { return }
        UserDefaults.standard.set(Date(), forKey: localMutationKey)
        Task {
            await pushCloudState()
        }
    }

    private func synchronizeCloudIfNeeded() {
        guard settingsStore.cloudSyncEnabled, cloudSyncService.isConfigured else { return }

        Task {
            await pullCloudStateIfNewer()
            await pushCloudState()
        }
    }

    @MainActor
    private func applyCloudState(_ payload: CloudSyncPayload) {
        isApplyingCloudState = true
        expenseStore.replaceAll(payload.expenses)
        recurringExpenseStore.replaceAll(payload.recurringExpenses)
        customCategoryStore.replaceAll(payload.customCategories)
        savingsGoalStore.replaceAll(payload.savingsGoals)
        categorizationRuleStore.replaceAll(payload.categorizationRules)
        settingsStore.apply(payload.settings)
        UserDefaults.standard.set(payload.updatedAt, forKey: localMutationKey)
        isApplyingCloudState = false
    }

    private func pullCloudStateIfNewer() async {
        do {
            guard let remote = try await cloudSyncService.pullLatestState() else { return }
            let localMutationDate = UserDefaults.standard.object(forKey: localMutationKey) as? Date ?? .distantPast
            guard remote.updatedAt > localMutationDate else { return }
            applyCloudState(remote)
        } catch {
            AppLogger.error("Cloud pull failed", error: error, category: .storage)
        }
    }

    private func pushCloudState() async {
        guard settingsStore.cloudSyncEnabled, cloudSyncService.isConfigured else { return }

        let payload = CloudSyncPayload(
            updatedAt: Date(),
            expenses: expenseStore.expenses,
            recurringExpenses: recurringExpenseStore.recurringExpenses,
            settings: settingsStore.snapshot,
            customCategories: customCategoryStore.categories,
            savingsGoals: savingsGoalStore.goals,
            categorizationRules: categorizationRuleStore.rules
        )

        do {
            try await cloudSyncService.pushState(payload)
            UserDefaults.standard.set(payload.updatedAt, forKey: localMutationKey)
        } catch {
            AppLogger.error("Cloud push failed", error: error, category: .storage)
        }
    }
}
