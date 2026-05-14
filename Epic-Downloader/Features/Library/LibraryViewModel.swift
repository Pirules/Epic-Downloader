import Foundation
import Observation
import SwiftData
import OSLog

private let logger = Logger(subsystem: "EpicDownloader", category: "Library")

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
            logger.error("Failed to fetch tracks: \(error)")
        }
    }

    func deleteTrack(_ track: BackingTrack) {
        guard let context = modelContext else { return }

        Task {
            do {
                try await FileStorageService.shared.deleteFile(at: track.filePath)
            } catch {
                logger.error("Failed to delete file for '\(track.title)': \(error)")
            }
        }

        context.delete(track)
        do {
            try context.save()
        } catch {
            logger.error("Failed to save context after delete: \(error)")
        }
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
        do {
            try context.save()
        } catch {
            logger.error("Failed to save backing track '\(spotifyTrack.name)': \(error)")
        }
        fetchTracks()
    }

    func fileURL(for track: BackingTrack) -> URL {
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return documentsURL.appendingPathComponent(track.filePath)
    }
}
