import Foundation
import UniformTypeIdentifiers
import SwiftUI

struct BackupPackage: Codable {
    let schemaVersion: Int
    let createdAt: Date
    let expenses: [Expense]
    let recurringExpenses: [RecurringExpense]
    let settings: AppSettings
    let customCategories: [CustomCategory]

    init(
        schemaVersion: Int = 1,
        createdAt: Date,
        expenses: [Expense],
        recurringExpenses: [RecurringExpense],
        settings: AppSettings,
        customCategories: [CustomCategory]
    ) {
        self.schemaVersion = schemaVersion
        self.createdAt = createdAt
        self.expenses = expenses
        self.recurringExpenses = recurringExpenses
        self.settings = settings
        self.customCategories = customCategories
    }

    enum CodingKeys: String, CodingKey {
        case schemaVersion
        case createdAt
        case expenses
        case recurringExpenses
        case settings
        case customCategories
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        expenses = try container.decode([Expense].self, forKey: .expenses)
        recurringExpenses = try container.decode([RecurringExpense].self, forKey: .recurringExpenses)
        settings = try container.decode(AppSettings.self, forKey: .settings)
        customCategories = try container.decodeIfPresent([CustomCategory].self, forKey: .customCategories) ?? []
    }
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var package: BackupPackage

    init(package: BackupPackage) {
        self.package = package
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let decoded = try JSONDecoder().decode(BackupPackage.self, from: data)
        self.package = decoded
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(package)
        return .init(regularFileWithContents: data)
    }
}
