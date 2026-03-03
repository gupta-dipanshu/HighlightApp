import SwiftUI
import SwiftData

struct MainTabView: View {
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            ReviewView()
                .tabItem {
                    Label("Review", systemImage: "rectangle.stack")
                }
                .tag(0)

            HighlightListView()
                .tabItem {
                    Label("Library", systemImage: "books.vertical")
                }
                .tag(1)

            AddHighlightView()
                .tabItem {
                    Label("Add", systemImage: "plus.circle")
                }
                .tag(2)

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gear")
                }
                .tag(3)
        }
        .tint(AppTheme.accent)
    }
}

#Preview {
    MainTabView()
        .modelContainer(for: Highlight.self, inMemory: true)
}
