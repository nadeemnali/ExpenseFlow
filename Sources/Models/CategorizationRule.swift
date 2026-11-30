import Foundation

struct CategorizationRule: Identifiable, Codable, Hashable {
    let id: UUID
    var keyword: String
    var targetCategory: ExpenseCategory
    var createdAt: Date

    init(
        id: UUID = UUID(),
        keyword: String,
        targetCategory: ExpenseCategory,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.keyword = keyword
        self.targetCategory = targetCategory
        self.createdAt = createdAt
    }
}
