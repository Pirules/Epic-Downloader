import SwiftUI
import SwiftData

struct LibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var viewModel = LibraryViewModel()
    @State private var player = PlayerViewModel.shared
    @State private var trackToDelete: BackingTrack?

    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {
        ZStack {
            Color.theme.background
                .ignoresSafeArea()

            if viewModel.tracks.isEmpty {
                emptyState
            } else {
                trackGrid
            }
        }
        .navigationTitle("Library")
        .onAppear {
            viewModel.setModelContext(modelContext)
        }
        .alert("Delete Track", isPresented: .init(
            get: { trackToDelete != nil },
            set: { if !$0 { trackToDelete = nil } }
        )) {
            Button("Delete", role: .destructive) {
                if let track = trackToDelete {
                    viewModel.deleteTrack(track)
                    trackToDelete = nil
                }
            }
            Button("Cancel", role: .cancel) {
                trackToDelete = nil
            }
        } message: {
            if let track = trackToDelete {
                Text("Remove \"\(track.title)\" from your library?")
            }
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "music.note.house")
                .font(.system(size: 48))
                .foregroundStyle(Color.theme.secondary.opacity(0.5))

            Text("Your library is empty")
                .font(.theme.title3())
                .foregroundStyle(Color.theme.primaryText)

            Text("Downloaded backing tracks will appear here")
                .font(.theme.body())
                .foregroundStyle(Color.theme.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 40)
    }

    // MARK: - Track Grid

    private var trackGrid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(viewModel.tracks) { track in
                    trackCard(track)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 100)
        }
    }

    private func trackCard(_ track: BackingTrack) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            AlbumArtView(
                url: track.albumArtURL,
                size: .infinity,
                cornerRadius: 12
            )
            .aspectRatio(1, contentMode: .fit)
            .clipped()

            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.theme.headline())
                    .foregroundStyle(Color.theme.primaryText)
                    .lineLimit(1)

                Text(track.artistName)
                    .font(.theme.caption())
                    .foregroundStyle(Color.theme.secondary)
                    .lineLimit(1)
            }

            HStack {
                Button {
                    playTrack(track)
                } label: {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(Color.theme.accent)
                }

                Spacer()

                ShareLink(item: viewModel.fileURL(for: track)) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 16))
                        .foregroundStyle(Color.theme.secondary)
                }

                Button {
                    trackToDelete = track
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 14))
                        .foregroundStyle(Color.theme.secondary)
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.theme.cardBackground)
                .shadow(color: Color.black.opacity(0.04), radius: 8, y: 2)
        )
    }

    private func playTrack(_ track: BackingTrack) {
        print("[LibraryView] ===== PLAY BUTTON PRESSED =====")
        print("[LibraryView] Track: \(track.title) by \(track.artistName)")
        
        let url = viewModel.fileURL(for: track)
        print("[LibraryView] Attempting to play track at: \(url.path)")
        print("[LibraryView] File exists: \(FileManager.default.fileExists(atPath: url.path))")
        
        do {
            try AudioEngine.shared.playFile(at: url)
            print("[LibraryView] Successfully started playback")
            player.setNowPlaying(
                title: track.title,
                artist: track.artistName,
                albumArtURL: track.albumArtURL
            )
        } catch {
            print("[LibraryView] Failed to play track: \(error.localizedDescription)")
            print("[LibraryView] Error details: \(error)")
        }
    }
}
