import SwiftUI

struct ContentView: View {
    @State private var selectedTab: AppTab = .search
    @State private var player = PlayerViewModel.shared

    /Users/luisangelalbaalfaro/Desktop/XCODE TEST/Epic-Downloader/Epic-Downloader/UI/Components/SearchBarView.swift:20:47 Cannot infer contextual base in reference to member 'never'
    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                NavigationStack {
                    SearchView()
                }
                .tag(AppTab.search)
                .tabItem {
                    Label("Search", systemImage: "magnifyingglass")
                }

                NavigationStack {
                    LibraryView()
                }
                .tag(AppTab.library)
                .tabItem {
                    Label("Library", systemImage: "music.note.house")
                }
            }
            .tint(Color.theme.accent)

            VStack(spacing: 0) {
                Spacer()
                MiniPlayerView()
                    .padding(.bottom, 49)
            }
            .ignoresSafeArea(.keyboard)
        }
    }
}

enum AppTab: Hashable {
    case search
    case library
}

#Preview {
    ContentView()
}
