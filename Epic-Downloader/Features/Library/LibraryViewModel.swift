import Foundation
import Observation
import SwiftData

@Observable
class LibraryViewModel {
    var tracks: [BackingTrack] = []
    var errorMessage: String?

    private var modelContext: ModelContext?

    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
        fetchTracks()
    }

    func fetchTracks() {
        guard let context = modelContext else { return }
        do {
            let descriptor = FetchDescriptor<BackingTrack>(
                sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
            )
            tracks = try context.fetch(descriptor)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteTrack(_ track: BackingTrack) {
        guard let context = modelContext else { return }

        Task {
            try? await FileStorageService.shared.deleteFile(at: track.filePath)
        }

        context.delete(track)
        try? context.save()
        fetchTracks()
    }

    func saveBackingTrack(
        from spotifyTrack: SpotifyTrack,
        filePath: String,
        semitoneOffset: Int = 0
    ) {
        guard let context = modelContext else { return }

        let backingTrack = BackingTrack(
            trackId: spotifyTrack.id,
            title: spotifyTrack.name,
            artistName: spotifyTrack.artistName,
            albumName: spotifyTrack.albumName,
            albumArtURLString: spotifyTrack.albumArtURL?.absoluteString,
            filePath: filePath,
            semitoneOffset: semitoneOffset,
            durationMs: spotifyTrack.durationMs
        )

        context.insert(backingTrack)
        try? context.save()
        fetchTracks()
    }

    func fileURL(for track: BackingTrack) -> URL {
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return documentsURL.appendingPathComponent(track.filePath)
    }
}
