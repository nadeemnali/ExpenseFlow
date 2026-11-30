import SwiftUI

struct CategorizationRulesView: View {
    @EnvironmentObject private var ruleStore: CategorizationRuleStore
    @EnvironmentObject private var expenseStore: ExpenseStore

    @State private var keyword: String = ""
    @State private var category: ExpenseCategory = .other
    @State private var resultMessage: String = ""
    @State private var showResultAlert = false

    var body: some View {
        BackgroundView {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    SectionHeader(title: "Rules", subtitle: "Auto-categorize with keywords")

                    GlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            TextField("Keyword (e.g. uber, starbucks)", text: $keyword)
                                .padding(12)
                                .background(AppTheme.cloud.opacity(0.9))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                            Picker("Category", selection: $category) {
                                ForEach(ExpenseCategory.allCases) { item in
                                    Text(item.label).tag(item)
                                }
                            }
                            .pickerStyle(.menu)

                            Button("Add rule") {
                                ruleStore.addRule(keyword: keyword, targetCategory: category)
                                keyword = ""
                            }
                            .buttonStyle(PrimaryButtonStyle())
                        }
                    }

                    GlassCard {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("Saved rules")
                                    .font(AppTheme.title(16))
                                Spacer()
                                Button("Apply to existing") {
                                    let changed = expenseStore.applyCategorizationRules(ruleStore.rules)
                                    resultMessage = "Updated \(changed) expense(s)."
                                    showResultAlert = true
                                }
                                .font(AppTheme.body(12))
                                .foregroundStyle(AppTheme.ocean)
                            }

                            if ruleStore.rules.isEmpty {
                                Text("No rules yet.")
                                    .font(AppTheme.body(12))
                                    .foregroundStyle(AppTheme.ink.opacity(0.6))
                            } else {
                                ForEach(ruleStore.rules) { rule in
                                    HStack {
                                        Text("If title contains \"\(rule.keyword)\"")
                                            .font(AppTheme.body(12))
                                        Spacer()
                                        Text(rule.targetCategory.label)
                                            .font(AppTheme.body(12))
                                            .foregroundStyle(AppTheme.ocean)
                                    }
                                    .swipeActions(edge: .trailing) {
                                        Button(role: .destructive) {
                                            ruleStore.deleteRule(rule.id)
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
            }
            .tabBarPadding()
        }
        .navigationTitle("Category Rules")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Rules", isPresented: $showResultAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(resultMessage)
        }
    }
}

#Preview {
    NavigationStack {
        CategorizationRulesView()
            .environmentObject(CategorizationRuleStore())
            .environmentObject(ExpenseStore())
    }
}
