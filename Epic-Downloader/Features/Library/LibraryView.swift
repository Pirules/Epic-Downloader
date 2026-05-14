import SwiftUI
import SwiftData
import OSLog

private let logger = Logger(subsystem: "EpicDownloader", category: "LibraryView")

struct LibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var viewModel = LibraryViewModel()
    @State private var player = PlayerViewModel.shared
    @State private var trackToDelete: BackingTrack?
    @State private var filter: LibraryFilter = .tracks

    enum LibraryFilter: String, CaseIterable {
        case tracks = "Tracks"
        case edits = "Edits"
    }

    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    private var filteredTracks: [BackingTrack] {
        switch filter {
        case .tracks: return viewModel.tracks.filter { !$0.isEdit }
        case .edits:  return viewModel.tracks.filter { $0.isEdit }
        }
    }

    var body: some View {
        ZStack {
            Color.theme.background
                .ignoresSafeArea()

            VStack(spacing: 0) {
                Picker("Section", selection: $filter) {
                    ForEach(LibraryFilter.allCases, id: \.self) { f in
                        Text(f.rawValue).tag(f)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 12)

                if filteredTracks.isEmpty {
                    Spacer(minLength: 0)
                    emptyState
                    Spacer(minLength: 0)
                } else {
                    trackGrid
                }
            }
        }
        .navigationTitle("Library")
        .navigationDestination(for: BackingTrack.self) { track in
            BackingTrackEditView(track: track)
        }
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
            Image(systemName: filter == .edits ? "scissors" : "music.note.house")
                .font(.system(size: 48))
                .foregroundStyle(Color.theme.secondary.opacity(0.5))

            Text(filter == .edits ? "No edits yet" : "Your library is empty")
                .font(.theme.title3())
                .foregroundStyle(Color.theme.primaryText)

            Text(filter == .edits
                 ? "Open a track and save a transposed or cut version to find it here"
                 : "Downloaded backing tracks will appear here")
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
                ForEach(filteredTracks) { track in
                    trackCard(track)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 100)
        }
    }

    private func trackCard(_ track: BackingTrack) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            NavigationLink(value: track) {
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
                }
            }
            .buttonStyle(.plain)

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
        let url = viewModel.fileURL(for: track)
        logger.info("Playing '\(track.title)' — exists: \(FileManager.default.fileExists(atPath: url.path))")

        do {
            AudioEngine.shared.setSemitoneOffset(track.semitoneOffset)
            try AudioEngine.shared.playFile(at: url)
            player.setNowPlaying(
                title: track.title,
                artist: track.artistName,
                albumArtURL: track.albumArtURL
            )
        } catch {
            logger.error("Failed to play '\(track.title)': \(error)")
        }
    }
}
