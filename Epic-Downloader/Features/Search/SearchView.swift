import SwiftUI

struct SearchView: View {
    @State private var viewModel = SearchViewModel()
    @State private var selectedTrack: SpotifyTrack?
    @Namespace private var animationNamespace

    var body: some View {
        ZStack {
            Color.theme.background
                .ignoresSafeArea()

            VStack(spacing: 0) {
                header
                searchBar
                resultsList
            }
        }
        .navigationDestination(item: $selectedTrack) { track in
            SongDetailView(
                track: track,
                namespace: animationNamespace
            )
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 0) {
            Text("Epic")
                .font(.theme.largeTitle())
                .foregroundStyle(Color.theme.primaryText)
            Text(" Downloader")
                .font(.theme.largeTitle())
                .foregroundStyle(Color.theme.accent)
        }
        .padding(.top, 16)
        .padding(.bottom, 8)
    }

    // MARK: - Search Bar

    private var searchBar: some View {
        SearchBarView(text: $viewModel.searchText)
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
            .onChange(of: viewModel.searchText) {
                viewModel.onSearchTextChanged()
            }
    }

    // MARK: - Results

    private var resultsList: some View {
        ScrollView {
            LazyVStack(spacing: 2) {
                if viewModel.isLoading && viewModel.tracks.isEmpty {
                    loadingPlaceholders
                } else if let error = viewModel.errorMessage, viewModel.tracks.isEmpty {
                    errorView(error)
                } else if viewModel.tracks.isEmpty && !viewModel.searchText.isEmpty {
                    emptyState
                } else {
                    ForEach(viewModel.tracks) { track in
                        Button {
                            selectedTrack = track
                        } label: {
                            SongRowView(
                                title: track.name,
                                artist: track.artistName,
                                albumArtURL: track.albumArtURL,
                                duration: track.durationFormatted,
                                namespace: animationNamespace,
                                trackId: track.id
                            )
                        }
                        .buttonStyle(.plain)

                        if track.id != viewModel.tracks.last?.id {
                            Divider()
                                .foregroundStyle(Color.theme.secondary.opacity(0.3))
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var loadingPlaceholders: some View {
        ForEach(0..<6, id: \.self) { _ in
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.theme.secondary.opacity(0.2))
                    .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 6) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.theme.secondary.opacity(0.2))
                        .frame(height: 14)
                        .frame(maxWidth: 180)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.theme.secondary.opacity(0.15))
                        .frame(height: 11)
                        .frame(maxWidth: 120)
                }
                Spacer()
            }
            .padding(.vertical, 8)
            .shimmer()
        }
    }

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 36))
                .foregroundStyle(Color.theme.accent)
            Text(message)
                .font(.theme.body())
                .foregroundStyle(Color.theme.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 60)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "music.note.list")
                .font(.system(size: 36))
                .foregroundStyle(Color.theme.secondary.opacity(0.6))
            Text("No results found")
                .font(.theme.body())
                .foregroundStyle(Color.theme.secondary)
        }
        .padding(.top, 60)
    }
}
