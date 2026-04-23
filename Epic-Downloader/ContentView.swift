import SwiftUI

struct ContentView: View {
    @State private var selectedTab: AppTab = .search
    @State private var player = PlayerViewModel.shared
    @State private var showMenu = false

    var body: some View {
        ZStack(alignment: .bottom) {
            NavigationStack {
                ZStack {
                    switch selectedTab {
                    case .search:
                        SearchView()
                    case .library:
                        LibraryView()
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Menu {
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    selectedTab = .search
                                }
                            } label: {
                                Label("Search", systemImage: "magnifyingglass")
                            }
                            .disabled(selectedTab == .search)

                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    selectedTab = .library
                                }
                            } label: {
                                Label("Library", systemImage: "music.note.house")
                            }
                            .disabled(selectedTab == .library)
                        } label: {
                            Image(systemName: selectedTab == .search ? "magnifyingglass" : "music.note.house")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundStyle(Color.theme.accent)
                                .frame(width: 36, height: 36)
                                .background(
                                    Circle()
                                        .fill(Color.theme.accent.opacity(0.12))
                                )
                        }
                    }
                }
            }
            .tint(Color.theme.accent)

            VStack(spacing: 0) {
                Spacer()
                MiniPlayerView()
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
