import Foundation
import Combine

final class CategorizationRuleStore: ObservableObject {
    @Published private(set) var rules: [CategorizationRule] = []

    private let storageKey = "ExpenseFlow.categorizationRules"
    private var cancellables = Set<AnyCancellable>()

    init() {
        load()
        $rules
            .dropFirst()
            .sink { [weak self] _ in
                self?.save()
            }
            .store(in: &cancellables)
    }

    func addRule(keyword: String, targetCategory: ExpenseCategory) {
        let clean = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard clean.count >= 2 else { return }
        guard !rules.contains(where: { $0.keyword.caseInsensitiveCompare(clean) == .orderedSame }) else { return }
        rules.insert(CategorizationRule(keyword: clean, targetCategory: targetCategory), at: 0)
    }

    func deleteRule(_ id: UUID) {
        rules.removeAll { $0.id == id }
    }

    func replaceAll(_ newRules: [CategorizationRule]) {
        rules = newRules.sorted { $0.createdAt > $1.createdAt }
    }

    func matchingCategory(for title: String) -> ExpenseCategory? {
        let lower = title.lowercased()
        return rules.first(where: { lower.contains($0.keyword.lowercased()) })?.targetCategory
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return }
        guard let decoded = try? JSONDecoder().decode([CategorizationRule].self, from: data) else { return }
        rules = decoded.sorted { $0.createdAt > $1.createdAt }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(rules) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}
