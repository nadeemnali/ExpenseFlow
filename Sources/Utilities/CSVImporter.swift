import Foundation

enum CSVImporter {
    enum ImportError: LocalizedError {
        case invalidData
        case missingRows

        var errorDescription: String? {
            switch self {
            case .invalidData:
                return "Unable to read CSV data."
            case .missingRows:
                return "CSV has no importable rows."
            }
        }
    }

    static func parseExpenses(from data: Data) throws -> [Expense] {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .unicode) else {
            throw ImportError.invalidData
        }

        let rows = parseCSVRows(text)
        guard !rows.isEmpty else { throw ImportError.missingRows }

        let headers = rows[0].map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        let valuesRows = rows.dropFirst().filter { !$0.allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }

        let parsed = valuesRows.compactMap { row -> Expense? in
            let dateString = value(for: ["date", "expense date"], in: row, headers: headers)
            let title = value(for: ["title", "name", "merchant"], in: row, headers: headers)
            let categoryString = value(for: ["category"], in: row, headers: headers)
            let amountString = value(for: ["amount", "total"], in: row, headers: headers)
            let notes = value(for: ["notes", "note", "description"], in: row, headers: headers)

            guard let title, !title.isEmpty,
                  let amountString,
                  let amount = parseAmount(amountString),
                  amount > 0 else {
                return nil
            }

            let date = parseDate(dateString) ?? Date()
            let mappedCategory = mapCategory(categoryString)
            let customCategoryName: String?
            if mappedCategory == .other,
               let categoryString,
               !categoryString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               categoryString.caseInsensitiveCompare("other") != .orderedSame {
                customCategoryName = categoryString
            } else {
                customCategoryName = nil
            }

            return Expense(
                title: title,
                amount: amount,
                category: mappedCategory,
                customCategoryName: customCategoryName,
                date: date,
                notes: notes ?? ""
            )
        }

        if parsed.isEmpty {
            throw ImportError.missingRows
        }
        return parsed
    }

    private static func parseDate(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        let formatters = ["yyyy-MM-dd", "MM/dd/yyyy", "dd/MM/yyyy", "yyyy/MM/dd"]
        for format in formatters {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = format
            if let date = formatter.date(from: value) {
                return date
            }
        }

        let iso = ISO8601DateFormatter()
        return iso.date(from: value)
    }

    private static func parseAmount(_ value: String) -> Double? {
        let clean = value
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: "[^0-9.\\-]", with: "", options: .regularExpression)
        return Double(clean)
    }

    private static func mapCategory(_ value: String?) -> ExpenseCategory {
        guard let value else { return .other }
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if clean.contains("food") || clean.contains("grocery") || clean.contains("restaurant") { return .food }
        if clean.contains("transport") || clean.contains("taxi") || clean.contains("uber") { return .transport }
        if clean.contains("utilit") || clean.contains("electric") || clean.contains("water") { return .utilities }
        if clean.contains("entertain") || clean.contains("fun") || clean.contains("movie") { return .entertainment }
        if clean.contains("health") || clean.contains("medical") || clean.contains("pharmacy") { return .health }
        if clean.contains("shop") || clean.contains("retail") { return .shopping }
        if clean.contains("travel") || clean.contains("flight") || clean.contains("hotel") { return .travel }
        if clean.contains("education") || clean.contains("course") || clean.contains("book") { return .education }
        if clean == "other" { return .other }

        return .other
    }

    private static func value(for aliases: [String], in row: [String], headers: [String]) -> String? {
        for alias in aliases {
            if let index = headers.firstIndex(of: alias), index < row.count {
                return row[index].trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return nil
    }

    private static func parseCSVRows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
        var insideQuotes = false
        var iterator = text.makeIterator()

        while let char = iterator.next() {
            if char == "\"" {
                if insideQuotes {
                    if let peek = iterator.next() {
                        if peek == "\"" {
                            currentField.append("\"")
                        } else {
                            insideQuotes = false
                            processNonQuote(peek, currentField: &currentField, currentRow: &currentRow, rows: &rows)
                        }
                    } else {
                        insideQuotes = false
                    }
                } else {
                    insideQuotes = true
                }
                continue
            }

            if insideQuotes {
                currentField.append(char)
                continue
            }

            switch char {
            case ",":
                currentRow.append(currentField)
                currentField = ""
            case "\n":
                currentRow.append(currentField)
                rows.append(currentRow)
                currentRow = []
                currentField = ""
            case "\r":
                continue
            default:
                currentField.append(char)
            }
        }

        if !currentField.isEmpty || !currentRow.isEmpty {
            currentRow.append(currentField)
            rows.append(currentRow)
        }

        return rows
    }

    private static func processNonQuote(
        _ char: Character,
        currentField: inout String,
        currentRow: inout [String],
        rows: inout [[String]]
    ) {
        switch char {
        case ",":
            currentRow.append(currentField)
            currentField = ""
        case "\n":
            currentRow.append(currentField)
            rows.append(currentRow)
            currentRow = []
            currentField = ""
        case "\r":
            break
        default:
            currentField.append(char)
        }
    }
}
