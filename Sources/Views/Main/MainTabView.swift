import SwiftUI

struct MainTabView: View {
    var body: some View {
        TabView {
            NavigationStack {
                DashboardView()
            }
            .tabItem {
                Label("Home", systemImage: "sparkles")
            }

            NavigationStack {
                AddExpenseView()
            }
            .tabItem {
                Label("Add", systemImage: "plus.circle.fill")
            }

            NavigationStack {
                HistoryView()
            }
            .tabItem {
                Label("History", systemImage: "chart.bar.xaxis")
            }

            NavigationStack {
                FinancialInsightsView()
            }
            .tabItem {
                Label("Insights", systemImage: "lightbulb.max")
            }
            
            NavigationStack {
                RecurringExpensesView()
            }
            .tabItem {
                Label("Recurring", systemImage: "repeat")
            }

            NavigationStack {
                SettingsView()
            }
            .tabItem {
                Label("Settings", systemImage: "gearshape.fill")
            }
        }
        .tint(AppTheme.ocean)
    }
}
