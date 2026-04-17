import Foundation
import SwiftData

@Model
class BackingTrack {
    var trackId: String
    var title: String
    var artistName: String
    var albumName: String
    var albumArtURLString: String?
    var filePath: String
    var semitoneOffset: Int
    var createdAt: Date
    var durationMs: Int

    init(
        trackId: String,
        title: String,
        artistName: String,
        albumName: String,
        albumArtURLString: String? = nil,
        filePath: String,
        semitoneOffset: Int = 0,
        durationMs: Int = 0
    ) {
        self.trackId = trackId
        self.title = title
        self.artistName = artistName
        self.albumName = albumName
        self.albumArtURLString = albumArtURLString
        self.filePath = filePath
        self.semitoneOffset = semitoneOffset
        self.createdAt = Date()
        self.durationMs = durationMs
    }

    var albumArtURL: URL? {
        albumArtURLString.flatMap { URL(string: $0) }
    }

    var durationFormatted: String {
        let totalSeconds = durationMs / 1000
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}
