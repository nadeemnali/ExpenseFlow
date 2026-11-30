import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct EditExpenseView: View {
    @EnvironmentObject private var expenseStore: ExpenseStore
    @EnvironmentObject private var customCategoryStore: CustomCategoryStore
    @EnvironmentObject private var settingsStore: SettingsStore
    @Environment(\.dismiss) private var dismiss

    let expense: Expense

    @State private var title: String = ""
    @State private var amountText: String = ""
    @State private var selectedCategory: ExpenseCategory = .food
    @State private var selectedCustomCategory: CustomCategory?
    @State private var date: Date = Date()
    @State private var notes: String = ""
    @State private var errorMessage: String = ""
    @State private var receiptPickerItem: PhotosPickerItem?
    @State private var selectedReceiptImage: UIImage?
    @State private var removeExistingReceipt = false
    @State private var showReceiptViewer = false
    @State private var pdfDocument = PDFDocument(data: Data())
    @State private var isExportingPDF = false
    @State private var pdfFilename = "Expense"

    var body: some View {
        BackgroundView {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    SectionHeader(title: "Edit expense", subtitle: "Update your entry")

                    GlassCard {
                        VStack(spacing: 16) {
                            TextField("Title", text: $title)
                                .padding(12)
                                .background(AppTheme.cloud.opacity(0.9))
                                .foregroundStyle(AppTheme.ink)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                            TextField("Amount", text: $amountText)
                                .keyboardType(.decimalPad)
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

                    Button("Save changes") {
                        updateExpense()
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button("Delete expense") {
                        expenseStore.deleteExpense(id: expense.id)
                        dismiss()
                    }
                    .font(AppTheme.body(13))
                    .foregroundStyle(AppTheme.coral)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .tabBarPadding()
        }
        .navigationTitle("Edit Expense")
        .navigationBarTitleDisplayMode(.inline)
        .fileExporter(
            isPresented: $isExportingPDF,
            document: pdfDocument,
            contentType: .pdf,
            defaultFilename: pdfFilename
        ) { _ in }
        .onAppear(perform: loadExpense)
        .onChange(of: receiptPickerItem) { newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    await MainActor.run {
                        selectedReceiptImage = image
                        removeExistingReceipt = false
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $showReceiptViewer) {
            receiptViewer
        }
    }

    private func loadExpense() {
        title = expense.title
        amountText = String(format: "%.2f", expense.amount)
        selectedCategory = expense.category
        date = expense.date
        notes = expense.notes
        if let customName = expense.customCategoryName,
           let match = customCategoryStore.category(named: customName) {
            selectedCustomCategory = match
        } else {
            selectedCustomCategory = nil
        }

        if let fileName = expense.receiptImageFileName {
            selectedReceiptImage = ImageStorageManager.shared.retrieveReceiptImage(fileName: fileName)
        } else {
            selectedReceiptImage = nil
        }
        receiptPickerItem = nil
        removeExistingReceipt = false
    }

    private func updateExpense() {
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

        var receiptImageFileName = expense.receiptImageFileName
        if removeExistingReceipt, let existingFileName = expense.receiptImageFileName {
            ImageStorageManager.shared.deleteReceiptImage(fileName: existingFileName)
            receiptImageFileName = nil
        }

        if let selectedReceiptImage,
           let savedName = ImageStorageManager.shared.saveReceiptImage(selectedReceiptImage, for: expense.id) {
            receiptImageFileName = savedName
        }

        let updated = Expense(
            id: expense.id,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            amount: amount,
            category: selectedCategory,
            customCategoryName: selectedCustomCategory?.name,
            customCategoryColorHex: selectedCustomCategory?.colorHex,
            date: date,
            notes: notes,
            receiptImageFileName: receiptImageFileName
        )
        expenseStore.updateExpense(updated)
        dismiss()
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
                    .onTapGesture {
                        showReceiptViewer = true
                    }
            }

            HStack(spacing: 10) {
                PhotosPicker(selection: $receiptPickerItem, matching: .images) {
                    Label(selectedReceiptImage == nil ? "Attach receipt" : "Replace receipt", systemImage: "photo")
                        .font(AppTheme.body(13))
                        .foregroundStyle(AppTheme.ocean)
                }

                if selectedReceiptImage != nil || expense.receiptImageFileName != nil {
                    Button {
                        exportExpenseAsPDF()
                    } label: {
                        Label("Export PDF", systemImage: "doc.richtext")
                            .font(AppTheme.body(13))
                            .foregroundStyle(AppTheme.ocean)
                    }

                    Button(role: .destructive) {
                        selectedReceiptImage = nil
                        receiptPickerItem = nil
                        removeExistingReceipt = true
                    } label: {
                        Label("Remove", systemImage: "trash")
                            .font(AppTheme.body(13))
                    }
                }
            }
        }
    }

    private var receiptViewer: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()

            if let selectedReceiptImage {
                Image(uiImage: selectedReceiptImage)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding()
            }

            Button {
                showReceiptViewer = false
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(20)
            }
        }
    }

    private func exportExpenseAsPDF() {
        let currentExpense = Expense(
            id: expense.id,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            amount: Double(amountText.replacingOccurrences(of: ",", with: ".")) ?? expense.amount,
            category: selectedCategory,
            customCategoryName: selectedCustomCategory?.name,
            customCategoryColorHex: selectedCustomCategory?.colorHex,
            date: date,
            notes: notes
        )

        let data = ExpensePDFExporter.makePDF(
            expense: currentExpense,
            currencyCode: settingsStore.currencyCode,
            receiptImage: selectedReceiptImage
        )

        pdfDocument = PDFDocument(data: data)
        let safeTitle = currentExpense.title.replacingOccurrences(of: " ", with: "-")
        let dateStamp = DateFormatter.localizedString(from: currentExpense.date, dateStyle: .short, timeStyle: .none)
            .replacingOccurrences(of: "/", with: "-")
        pdfFilename = "Expense-\(safeTitle)-\(dateStamp)"
        isExportingPDF = true
    }
}

#Preview {
    EditExpenseView(expense: Expense(title: "Coffee", amount: 5, category: .food, date: Date()))
        .environmentObject(ExpenseStore())
        .environmentObject(CustomCategoryStore())
        .environmentObject(SettingsStore())
}
