import Foundation
import Observation
import SwiftData
import OSLog

private let logger = Logger(subsystem: "EpicDownloader", category: "BackingTrackEdit")

@Observable
class BackingTrackEditViewModel {
    let track: BackingTrack
    private let audioEngine = AudioEngine.shared
    private var modelContext: ModelContext?

    var semitones: Int
    var pointA: TimeInterval = 0
    var pointB: TimeInterval = 0

    var isSaving = false
    var saveError: String?
    var didSave = false

    private var didLoad = false

    init(track: BackingTrack) {
        self.track = track
        self.semitones = track.semitoneOffset
    }

    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
    }

    // MARK: - Live audio state proxies

    var isPlaying: Bool { audioEngine.isPlaying }
    var currentTime: TimeInterval { audioEngine.currentTime }
    var duration: TimeInterval { audioEngine.duration }
    var spectrumLevels: [Float] { audioEngine.spectrumLevels }
    var progress: Double { audioEngine.progress }

    // MARK: - Derived state

    var newDuration: TimeInterval { max(0, pointB - pointA) }

    var hasChanges: Bool {
        let pitchChanged = semitones != track.semitoneOffset
        let cutChanged = pointA > 0.05 || (duration > 0 && pointB < duration - 0.05)
        return pitchChanged || cutChanged
    }

    // MARK: - Actions

    func loadTrack() {
        guard !didLoad else { return }
        didLoad = true

        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            .appendingPathComponent(track.filePath)

        audioEngine.setSemitoneOffset(semitones)
        do {
            try audioEngine.playFile(at: url)
            // Now that duration is loaded, set point B to the full length
            pointB = audioEngine.duration
        } catch {
            saveError = error.localizedDescription
            logger.error("Failed to load backing track for edit: \(error)")
        }
    }

    func stopPlayback() {
        audioEngine.stop()
    }

    func togglePlayback() {
        audioEngine.togglePlayback()
    }

    func seek(to time: TimeInterval) {
        audioEngine.seek(to: time)
    }

    func setSemitones(_ value: Int) {
        let clamped = max(-12, min(12, value))
        semitones = clamped
        audioEngine.setSemitoneOffset(clamped)
    }

    func incrementSemitone() { setSemitones(semitones + 1) }
    func decrementSemitone() { setSemitones(semitones - 1) }
    func resetSemitone() { setSemitones(0) }

    func setPointA(_ value: TimeInterval) {
        pointA = max(0, min(value, max(0, pointB - 0.5)))
    }

    func setPointB(_ value: TimeInterval) {
        pointB = min(duration, max(value, pointA + 0.5))
    }

    func formatTime(_ time: TimeInterval) -> String {
        guard time.isFinite, time >= 0 else { return "0:00" }
        let total = Int(time)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    // MARK: - Save

    func saveAsNew() async {
        guard let context = modelContext else {
            saveError = "No model context available"
            return
        }
        guard duration > 0 else {
            saveError = "Track not loaded yet"
            return
        }

        isSaving = true
        saveError = nil
        defer { isSaving = false }

        let sourceURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            .appendingPathComponent(track.filePath)
        let outputDir = await FileStorageService.shared.backingTracksDirectory

        let editID = String(UUID().uuidString.prefix(8))
        let invalidChars = CharacterSet(charactersIn: ":/\\?%*|\"<>")
        let sanitized = "\(track.artistName) - \(track.title) (Edit)"
            .components(separatedBy: invalidChars)
            .joined(separator: "_")
            .trimmingCharacters(in: .whitespaces)
        let filename = "\(sanitized)_\(editID).m4a"
        let destinationURL = outputDir.appendingPathComponent(filename)

        let effectiveStart = pointA
        let effectiveEnd = pointB > 0 ? pointB : duration

        do {
            try await BackingTrackRenderer.render(
                source: sourceURL,
                semitones: semitones,
                startTime: effectiveStart,
                endTime: effectiveEnd,
                destination: destinationURL
            )

            let newTrack = BackingTrack(
                trackId: "\(track.trackId)_edit_\(editID)",
                title: "\(track.title) (Edit)",
                artistName: track.artistName,
                albumName: track.albumName,
                albumArtURLString: track.albumArtURLString,
                filePath: "BackingTracks/\(filename)",
                semitoneOffset: 0,   // pitch is baked into the file
                durationMs: Int((effectiveEnd - effectiveStart) * 1000)
            )
            context.insert(newTrack)
            try context.save()
            didSave = true
            logger.info("Saved edited backing track: \(self.track.title) (Edit)")
        } catch {
            saveError = error.localizedDescription
            logger.error("Failed to save edited track: \(error)")
        }
    }
}
