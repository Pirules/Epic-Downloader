import Foundation
import AVFoundation
import Observation

@Observable
class AudioEngine {
    static let shared = AudioEngine()

    private var engine = AVAudioEngine()
    private var playerNode = AVAudioPlayerNode()
    private var timePitch = AVAudioUnitTimePitch()

    private(set) var isPlaying = false
    private(set) var currentTime: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var semitoneOffset: Int = 0

    private var audioFile: AVAudioFile?
    private var progressTimer: Timer?

    private init() {
        configureAudioSession()
    }

    // MARK: - Audio Session

    private func configureAudioSession() {
        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            print("[AudioEngine] Session config failed: \(error)")
        }
        #endif
    }

    private func setupAndStartEngine(format: AVAudioFormat) throws {
        engine.stop()
        engine.reset()

        engine = AVAudioEngine()
        playerNode = AVAudioPlayerNode()
        timePitch = AVAudioUnitTimePitch()

        timePitch.pitch = Float(semitoneOffset * 100)
        timePitch.rate = 1.0

        engine.attach(playerNode)
        engine.attach(timePitch)
        engine.connect(playerNode, to: timePitch, format: format)
        engine.connect(timePitch, to: engine.mainMixerNode, format: format)

        try engine.start()
        print("[AudioEngine] Engine started with format: \(format)")
    }

    // MARK: - Playback

    func playFromURL(_ url: URL) async {
        stop()

        do {
            print("[AudioEngine] Downloading from: \(url)")
            let (localURL, response) = try await URLSession.shared.download(from: url)

            let fileExtension = Self.resolveAudioExtension(from: url, response: response)
            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(fileExtension)
            try FileManager.default.moveItem(at: localURL, to: tempURL)
            print("[AudioEngine] File saved to: \(tempURL) (detected format: \(fileExtension))")
            try playFile(at: tempURL)
        } catch {
            print("[AudioEngine] Failed to play from URL: \(error)")
        }
    }

    private static func resolveAudioExtension(from url: URL, response: URLResponse) -> String {
        let mimeType = (response as? HTTPURLResponse)?
            .value(forHTTPHeaderField: "Content-Type")?
            .lowercased() ?? ""

        if mimeType.contains("mp4") || mimeType.contains("m4a") || mimeType.contains("aac") {
            return "m4a"
        }
        if mimeType.contains("mpeg") || mimeType.contains("mp3") {
            return "mp3"
        }
        if mimeType.contains("wav") {
            return "wav"
        }

        let urlPath = url.absoluteString.lowercased()
        if urlPath.contains(".m4a") || urlPath.contains(".aac") || urlPath.contains("aac.p") {
            return "m4a"
        }
        if urlPath.contains(".wav") {
            return "wav"
        }

        return "mp3"
    }

    func playFile(at url: URL) throws {
        print("[AudioEngine] ===== playFile called =====")
        print("[AudioEngine] URL: \(url.path)")
        print("[AudioEngine] File exists: \(FileManager.default.fileExists(atPath: url.path))")
        
        stop()

        configureAudioSession()

        let file = try AVAudioFile(forReading: url)
        audioFile = file
        duration = Double(file.length) / file.processingFormat.sampleRate
        print("[AudioEngine] File loaded - duration: \(duration)s, format: \(file.processingFormat)")

        try setupAndStartEngine(format: file.processingFormat)
        print("[AudioEngine] Engine setup complete, scheduling file...")

        playerNode.scheduleFile(file, at: nil) { [weak self] in
            Task { @MainActor [weak self] in
                self?.handlePlaybackFinished()
            }
        }

        playerNode.play()
        isPlaying = true
        startProgressTimer()
        print("[AudioEngine] Playback started successfully")
    }

    func pause() {
        guard isPlaying else { return }
        playerNode.pause()
        isPlaying = false
        stopProgressTimer()
        print("[AudioEngine] Paused")
    }

    func resume() {
        print("[AudioEngine] ===== resume called =====")
        print("[AudioEngine] isPlaying: \(isPlaying)")
        print("[AudioEngine] engine.isRunning: \(engine.isRunning)")
        print("[AudioEngine] audioFile: \(audioFile != nil ? "loaded" : "nil")")
        
        guard !isPlaying else {
            print("[AudioEngine] Already playing, ignoring resume")
            return
        }
        guard engine.isRunning else {
            print("[AudioEngine] Cannot resume, engine not running")
            return
        }
        guard audioFile != nil else {
            print("[AudioEngine] Cannot resume, no file loaded")
            return
        }
        
        playerNode.play()
        isPlaying = true
        startProgressTimer()
        print("[AudioEngine] Resumed")
    }

    func togglePlayback() {
        if isPlaying {
            pause()
        } else {
            resume()
        }
    }

    func stop() {
        playerNode.stop()
        engine.stop()
        isPlaying = false
        currentTime = 0
        stopProgressTimer()
        print("[AudioEngine] Stopped")
    }

    // MARK: - Transpose

    func setSemitoneOffset(_ semitones: Int) {
        let clamped = max(-12, min(12, semitones))
        semitoneOffset = clamped
        timePitch.pitch = Float(clamped * 100)
    }

    func incrementSemitone() {
        setSemitoneOffset(semitoneOffset + 1)
    }

    func decrementSemitone() {
        setSemitoneOffset(semitoneOffset - 1)
    }

    func resetTranspose() {
        setSemitoneOffset(0)
    }

    // MARK: - Progress Tracking

    private func startProgressTimer() {
        stopProgressTimer()
        progressTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.updateProgress()
        }
    }

    private func stopProgressTimer() {
        progressTimer?.invalidate()
        progressTimer = nil
    }

    private func updateProgress() {
        guard isPlaying,
              let nodeTime = playerNode.lastRenderTime,
              let playerTime = playerNode.playerTime(forNodeTime: nodeTime) else {
            return
        }
        currentTime = Double(playerTime.sampleTime) / playerTime.sampleRate
        if currentTime >= duration {
            handlePlaybackFinished()
        }
    }

    private func handlePlaybackFinished() {
        isPlaying = false
        currentTime = duration
        stopProgressTimer()
        print("[AudioEngine] Playback finished")
    }

    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(currentTime / duration, 1.0)
    }
}
