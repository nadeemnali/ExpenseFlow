import Foundation
import Combine

final class SavingsGoalStore: ObservableObject {
    @Published private(set) var goals: [SavingsGoal] = []

    private let storageKey = "ExpenseFlow.savingsGoals"
    private var cancellables = Set<AnyCancellable>()

    init() {
        load()
        $goals
            .dropFirst()
            .sink { [weak self] _ in
                self?.save()
            }
            .store(in: &cancellables)
    }

    func addGoal(name: String, targetAmount: Double, targetDate: Date) {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty, targetAmount > 0 else { return }
        let goal = SavingsGoal(name: cleanName, targetAmount: targetAmount, targetDate: targetDate)
        goals.insert(goal, at: 0)
    }

    func updateSavedAmount(goalId: UUID, amount: Double) {
        guard let index = goals.firstIndex(where: { $0.id == goalId }) else { return }
        goals[index].currentAmount = max(amount, 0)
    }

    func deleteGoal(_ goalId: UUID) {
        goals.removeAll { $0.id == goalId }
    }

    func replaceAll(_ newGoals: [SavingsGoal]) {
        goals = newGoals.sorted { $0.createdAt > $1.createdAt }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return }
        guard let decoded = try? JSONDecoder().decode([SavingsGoal].self, from: data) else { return }
        goals = decoded.sorted { $0.createdAt > $1.createdAt }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(goals) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}
