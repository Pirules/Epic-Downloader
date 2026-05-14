import Foundation
import Observation
import OSLog
import SwiftData

private let logger = Logger(subsystem: "EpicDownloader", category: "SongDetail")

@Observable
class SongDetailViewModel {
    let track: SpotifyTrack
    private let audioEngine = AudioEngine.shared

    var isLoadingPreview = false
    var isLoadingBackingTrack = false
    var backingTrackProgress: BackingTrackStage = .idle
    var errorMessage: String?
    var hasBackingTrack = false
    var savedFilePath: String?

    private var backingTrackTask: Task<Void, Never>?
    private var modelContext: ModelContext?

    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
    }

    enum BackingTrackStage: Equatable {
        case idle
        case searchingAudio
        case removingVocals
        case downloading
        case completed
        case failed(String)

        var description: String {
            switch self {
            case .idle: return ""
            case .searchingAudio: return "Finding audio source..."
            case .removingVocals: return "Removing vocals with AI..."
            case .downloading: return "Downloading backing track..."
            case .completed: return "Backing track ready!"
            case .failed(let msg): return msg
            }
        }

        var isProcessing: Bool {
            switch self {
            case .searchingAudio, .removingVocals, .downloading:
                return true
            default:
                return false
            }
        }

        var progressValue: Double {
            switch self {
            case .idle: return 0
            case .searchingAudio: return 0.2
            case .removingVocals: return 0.5
            case .downloading: return 0.8
            case .completed: return 1.0
            case .failed: return 0
            }
        }
    }

    init(track: SpotifyTrack) {
        self.track = track
    }

    var isPlaying: Bool { audioEngine.isPlaying }
    var progress: Double { audioEngine.progress }
    var currentTime: TimeInterval { audioEngine.currentTime }
    var duration: TimeInterval { audioEngine.duration }
    var semitoneOffset: Int { audioEngine.semitoneOffset }
    var spectrumLevels: [Float] { audioEngine.spectrumLevels }

    // MARK: - Preview Playback

    func playPreview() async {
        guard let previewURL = track.previewURL else {
            errorMessage = "No preview available for this track"
            return
        }

        isLoadingPreview = true
        await audioEngine.playFromURL(previewURL)
        isLoadingPreview = false
    }

    func togglePlayback() {
        audioEngine.togglePlayback()
    }

    func stopPlayback() {
        audioEngine.stop()
    }

    // MARK: - Transpose

    func incrementSemitone() {
        audioEngine.incrementSemitone()
    }

    func decrementSemitone() {
        audioEngine.decrementSemitone()
    }

    func resetTranspose() {
        audioEngine.resetTranspose()
    }

    // MARK: - Backing Track Pipeline

    func requestBackingTrack() {
        backingTrackTask?.cancel()
        backingTrackTask = Task { await runBackingTrackPipeline() }
    }

    func cancelBackingTrack() {
        backingTrackTask?.cancel()
        backingTrackTask = nil
        if backingTrackProgress.isProcessing {
            backingTrackProgress = .idle
            isLoadingBackingTrack = false
        }
    }

    private func runBackingTrackPipeline() async {
        isLoadingBackingTrack = true
        backingTrackProgress = .searchingAudio

        do {
            let audioURL = try await BackendService.shared.extractAudio(
                title: track.name,
                artist: track.artistName
            )

            guard !Task.isCancelled else { return }
            backingTrackProgress = .removingVocals

            let backingTrackURL = try await ReplicateService.shared.removeVocals(
                audioURL: audioURL
            )

            guard !Task.isCancelled else { return }
            backingTrackProgress = .downloading

            let localPath = try await FileStorageService.shared.downloadAndSave(
                from: backingTrackURL,
                trackId: track.id,
                title: track.name,
                artist: track.artistName
            )

            savedFilePath = localPath
            persistBackingTrack(filePath: localPath)
            backingTrackProgress = .completed
            hasBackingTrack = true
            logger.info("Backing track pipeline completed for: \(self.track.name)")

        } catch {
            if !Task.isCancelled {
                logger.error("Backing track pipeline failed: \(error)")
                backingTrackProgress = .failed(error.localizedDescription)
            }
        }

        isLoadingBackingTrack = false
    }

    private func persistBackingTrack(filePath: String) {
        guard let context = modelContext else {
            logger.error("Cannot persist backing track — no modelContext set")
            return
        }
        let backingTrack = BackingTrack(
            trackId: track.id,
            title: track.name,
            artistName: track.artistName,
            albumName: track.albumName,
            albumArtURLString: track.albumArtURL?.absoluteString,
            filePath: filePath,
            semitoneOffset: audioEngine.semitoneOffset,
            durationMs: track.durationMs
        )
        context.insert(backingTrack)
        do {
            try context.save()
            logger.info("Persisted backing track to library: \(self.track.name)")
        } catch {
            logger.error("Failed to save backing track: \(error)")
        }
    }

    // MARK: - Time Formatting

    func formatTime(_ time: TimeInterval) -> String {
        guard time.isFinite, time >= 0 else { return "0:00" }
        let clamped = min(time, duration > 0 ? duration : time)
        let minutes = Int(clamped) / 60
        let seconds = Int(clamped) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}
