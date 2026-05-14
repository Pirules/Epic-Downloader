import Foundation
import Observation

@MainActor
@Observable
class PlayerViewModel {
    static let shared = PlayerViewModel()

    private let audioEngine = AudioEngine.shared

    var currentTrackTitle: String?
    var currentTrackArtist: String?
    var currentAlbumArtURL: URL?
    var isDetailViewActive = false
    var isVisible: Bool { currentTrackTitle != nil && !isDetailViewActive }

    var isPlaying: Bool { audioEngine.isPlaying }
    var progress: Double { audioEngine.progress }
    var semitoneOffset: Int { audioEngine.semitoneOffset }

    func setNowPlaying(title: String, artist: String, albumArtURL: URL?) {
        currentTrackTitle = title
        currentTrackArtist = artist
        currentAlbumArtURL = albumArtURL
    }

    func clearNowPlaying() {
        currentTrackTitle = nil
        currentTrackArtist = nil
        currentAlbumArtURL = nil
        audioEngine.stop()
    }

    func togglePlayback() {
        audioEngine.togglePlayback()
    }

    func stop() {
        audioEngine.stop()
        clearNowPlaying()
    }
}
