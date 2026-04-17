import Foundation
import AVFoundation
import Observation

@Observable
class AudioEngine {
    static let shared = AudioEngine()

    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()

    private(set) var isPlaying = false
    private(set) var currentTime: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var semitoneOffset: Int = 0

    private var audioFile: AVAudioFile?
    private var displayLink: CADisplayLink?
    private var isEngineSetup = false

    private init() {
        setupEngine()
    }

    // MARK: - Engine Setup

    private func setupEngine() {
        guard !isEngineSetup else { return }

        engine.attach(playerNode)
        engine.attach(timePitch)

        timePitch.pitch = 0
        timePitch.rate = 1.0

        engine.connect(playerNode, to: timePitch, format: nil)
        engine.connect(timePitch, to: engine.mainMixerNode, format: nil)

        configureAudioSession()
        isEngineSetup = true
    }

    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            print("Audio session configuration failed: \(error)")
        }
    }

    // MARK: - Playback

    func playFromURL(_ url: URL) async {
        stop()

        do {
            let (localURL, _) = try await URLSession.shared.download(from: url)
            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension("mp3")
            try FileManager.default.moveItem(at: localURL, to: tempURL)
            try playFile(at: tempURL)
        } catch {
            print("Failed to play from URL: \(error)")
        }
    }

    func playFile(at url: URL) throws {
        stop()

        let file = try AVAudioFile(forReading: url)
        audioFile = file
        duration = Double(file.length) / file.processingFormat.sampleRate

        if !engine.isRunning {
            try engine.start()
        }

        playerNode.scheduleFile(file, at: nil) { [weak self] in
            DispatchQueue.main.async {
                self?.handlePlaybackFinished()
            }
        }

        playerNode.play()
        isPlaying = true
        startProgressTimer()
    }

    func pause() {
        playerNode.pause()
        isPlaying = false
        stopProgressTimer()
    }

    func resume() {
        playerNode.play()
        isPlaying = true
        startProgressTimer()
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
        isPlaying = false
        currentTime = 0
        stopProgressTimer()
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
        let link = CADisplayLink(target: DisplayLinkProxy(block: { [weak self] in
            self?.updateProgress()
        }), selector: #selector(DisplayLinkProxy.tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30)
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func stopProgressTimer() {
        displayLink?.invalidate()
        displayLink = nil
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
        currentTime = 0
        stopProgressTimer()
    }

    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(currentTime / duration, 1.0)
    }
}

private class DisplayLinkProxy {
    let block: () -> Void
    init(block: @escaping () -> Void) { self.block = block }
    @objc func tick() { block() }
}
