import SwiftUI
import PhotosUI

struct AddExpenseView: View {
    private enum Field: Hashable {
        case title
        case amount
        case notes
    }

    @EnvironmentObject private var expenseStore: ExpenseStore
    @EnvironmentObject private var premiumStore: PremiumFeatureStore
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var customCategoryStore: CustomCategoryStore
    @EnvironmentObject private var categorizationRuleStore: CategorizationRuleStore

    @State private var title: String = ""
    @State private var amountText: String = ""
    @State private var selectedCategory: ExpenseCategory = .food
    @State private var selectedCustomCategory: CustomCategory?
    @State private var date: Date = Date()
    @State private var notes: String = ""
    @State private var errorMessage: String = ""
    @State private var showSavedAlert: Bool = false
    @State private var savedMessage: String = ""
    @State private var showBillScanner: Bool = false
    @State private var receiptPickerItem: PhotosPickerItem?
    @State private var selectedReceiptImage: UIImage?
    @FocusState private var focusedField: Field?

    var body: some View {
        BackgroundView {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    scanCard
                    SectionHeader(title: "Log expense", subtitle: "Capture your daily spending")

                    GlassCard {
                        VStack(spacing: 16) {
                            TextField("Title", text: $title)
                                .focused($focusedField, equals: .title)
                                .padding(12)
                                .background(AppTheme.cloud.opacity(0.9))
                                .foregroundStyle(AppTheme.ink)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                            TextField("Amount", text: $amountText)
                                .keyboardType(.decimalPad)
                                .focused($focusedField, equals: .amount)
                                .padding(12)
                                .background(AppTheme.cloud.opacity(0.9))
                                .foregroundStyle(AppTheme.ink)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                            VStack(alignment: .leading, spacing: 10) {
                                Text("Category")
                                    .font(AppTheme.body(12))
                                    .foregroundStyle(AppTheme.ink.opacity(0.6))

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 10) {
                                        ForEach(ExpenseCategory.allCases) { category in
                                            Button {
                                                selectedCategory = category
                                                selectedCustomCategory = nil
                                            } label: {
                                                CategoryPill(category: category)
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                                                            .stroke(category == selectedCategory ? category.color : .clear, lineWidth: 1)
                                                    )
                                            }
                                        }
                                    }
                                }
                            }

                            if !customCategoryStore.categories.isEmpty {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Custom categories")
                                        .font(AppTheme.body(12))
                                        .foregroundStyle(AppTheme.ink.opacity(0.6))

                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 10) {
                                            ForEach(customCategoryStore.categories) { category in
                                                let color = Color(hex: category.colorHex)
                                                Button {
                                                    selectedCustomCategory = category
                                                    selectedCategory = .other
                                                } label: {
                                                    CategoryPill(label: category.name, systemImage: "tag.fill", color: color)
                                                        .overlay(
                                                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                                                .stroke(selectedCustomCategory?.id == category.id ? color : .clear, lineWidth: 1)
                                                        )
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            DatePicker("Date", selection: $date, displayedComponents: .date)
                                .datePickerStyle(.compact)

                            TextField("Notes (optional)", text: $notes, axis: .vertical)
                                .lineLimit(2...4)
                                .focused($focusedField, equals: .notes)
                                .padding(12)
                                .background(AppTheme.cloud.opacity(0.9))
                                .foregroundStyle(AppTheme.ink)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                            receiptSection
                        }
                    }

                    if !errorMessage.isEmpty {
                        Text(errorMessage)
                            .font(AppTheme.body(12))
                            .foregroundStyle(AppTheme.coral)
                    }

                    Button("Save expense") {
                        saveExpense()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture {
                focusedField = nil
            }
            .scrollDismissesKeyboard(.interactively)
            .tabBarPadding()
        }
        .navigationTitle("Add Expense")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Expense saved", isPresented: $showSavedAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(savedMessage.isEmpty ? "Your expense has been logged." : savedMessage)
        }
        .sheet(isPresented: $showBillScanner) {
            if premiumStore.isPremium {
                BillScannerView(premiumStore: premiumStore) { result in
                    applyOCR(result)
                }
            } else {
                PremiumLockedView(
                    premiumStore: premiumStore,
                    action: {},
                    featureName: "Bill Scanner"
                )
            }
        }
        .onChange(of: receiptPickerItem) { newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    await MainActor.run {
                        selectedReceiptImage = image
                    }
                }
            }
        }
    }

    private func saveExpense() {
        errorMessage = ""
        let cleanAmount = amountText.replacingOccurrences(of: ",", with: ".")
        guard let amount = Double(cleanAmount), amount > 0 else {
            errorMessage = "Enter a valid amount."
            return
        }
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorMessage = "Add a title for this expense."
            return
        }

        let expenseID = UUID()
        let receiptImageFileName: String?
        if let selectedReceiptImage {
            receiptImageFileName = ImageStorageManager.shared.saveReceiptImage(selectedReceiptImage, for: expenseID)
        } else {
            receiptImageFileName = nil
        }

        let autoCategory = autoSuggestedCategoryIfApplicable()
        let finalCategory = autoCategory ?? selectedCategory

        let expense = Expense(
            id: expenseID,
            title: title,
            amount: amount,
            category: finalCategory,
            customCategoryName: selectedCustomCategory?.name,
            customCategoryColorHex: selectedCustomCategory?.colorHex,
            date: date,
            notes: notes,
            receiptImageFileName: receiptImageFileName
        )
        expenseStore.addExpense(expense)
        
        // Trigger budget alert notification if enabled
        if settingsStore.budgetAlertsEnabled {
            let currentMonthlySpending = expenseStore.monthlyTotal(for: expense.date)
            let projectedDaysToExceed = projectedDaysToBudgetExceed(
                currentMonthlySpending: currentMonthlySpending,
                monthlyBudget: settingsStore.monthlyBudget,
                asOf: expense.date
            )
            BudgetAlertService.shared.checkAndScheduleBudgetAlert(
                currentMonthlySpending: currentMonthlySpending,
                monthlyBudget: settingsStore.monthlyBudget,
                currencyCode: settingsStore.currencyCode,
                projectedDaysToExceed: projectedDaysToExceed
            )
        }

        savedMessage = saveMessage(for: expense)
        showSavedAlert = true
        title = ""
        amountText = ""
        notes = ""
        date = Date()
        selectedCategory = .food
        selectedCustomCategory = nil
        selectedReceiptImage = nil
        receiptPickerItem = nil
    }

    private var receiptSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Receipt")
                .font(AppTheme.body(12))
                .foregroundStyle(AppTheme.ink.opacity(0.6))

            if let selectedReceiptImage {
                Image(uiImage: selectedReceiptImage)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 140)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            HStack(spacing: 10) {
                PhotosPicker(selection: $receiptPickerItem, matching: .images) {
                    Label(selectedReceiptImage == nil ? "Attach receipt" : "Replace receipt", systemImage: "photo")
                        .font(AppTheme.body(13))
                        .foregroundStyle(AppTheme.ocean)
                }

                if selectedReceiptImage != nil {
                    Button(role: .destructive) {
                        selectedReceiptImage = nil
                        receiptPickerItem = nil
                    } label: {
                        Label("Remove", systemImage: "trash")
                            .font(AppTheme.body(13))
                    }
                }
            }
        }
    }

    private var scanCard: some View {
        GlassCard {
            HStack(spacing: 12) {
                Image(systemName: "doc.text.viewfinder")
                    .font(.system(size: 20))
                    .foregroundStyle(AppTheme.ocean)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Scan bill")
                        .font(AppTheme.title(16))
                        .foregroundStyle(AppTheme.ink)
                    Text("Auto-fill vendor, amount, and date")
                        .font(AppTheme.body(12))
                        .foregroundStyle(AppTheme.ink.opacity(0.6))
                }

                Spacer()

                Button(premiumStore.isPremium ? "Open" : "Unlock") {
                    showBillScanner = true
                }
                .font(AppTheme.body(13))
                .foregroundStyle(AppTheme.ocean)
                .accessibilityLabel("Scan bill")
            }
        }
    }

    private func applyOCR(_ result: OCRResult) {
        title = result.vendor
        amountText = NSDecimalNumber(decimal: result.amount).stringValue
        date = result.date
        notes = result.description ?? ""
    }

    private func saveMessage(for expense: Expense) -> String {
        let total = expenseStore.monthlyTotal(for: expense.date)
        let remaining = settingsStore.monthlyBudget - total
        if settingsStore.budgetAlertsEnabled && remaining < 0 {
            let over = Formatters.currency(code: settingsStore.currencyCode).string(from: NSNumber(value: abs(remaining))) ?? ""
            return "\"\(expense.title)\" added. You are \(over) over budget this month."
        }
        return "\"\(expense.title)\" was added."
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

    private func autoSuggestedCategoryIfApplicable() -> ExpenseCategory? {
        guard selectedCustomCategory == nil, selectedCategory == .food else { return nil }
        return categorizationRuleStore.matchingCategory(for: title)
    }
}
