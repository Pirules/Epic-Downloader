import Foundation
import AVFoundation
import Observation
import OSLog
import Accelerate

private let logger = Logger(subsystem: "EpicDownloader", category: "AudioEngine")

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
    private(set) var spectrumLevels: [Float] = Array(repeating: 0, count: numSpectrumBars)

    private var audioFile: AVAudioFile?
    private var progressTimer: Timer?
    // Offset added to playerNode.playerTime so currentTime stays in sync after seek
    private var playbackStartTimeOffset: TimeInterval = 0
    // Bumped on every schedule/stop so stale AVAudioPlayerNode completion handlers no-op
    private var scheduleGeneration: UInt64 = 0

    private static let semitoneMin = -12
    private static let semitoneMax = 12
    private static let progressTimerInterval: TimeInterval = 0.1

    // MARK: - FFT Constants

    private static let fftSize = 1024
    private static let numSpectrumBars = 50
    private static let log2N = vDSP_Length(10) // log2(1024)
    private static let minFrequency: Float = 40
    private static let maxFrequency: Float = 16000
    // Asymmetric smoothing: fast attack, slow decay
    private static let attackAlpha: Float = 0.8
    private static let decayAlpha: Float = 0.15

    // MARK: - FFT State

    private var fftSetup: FFTSetup?
    private var hannWindow: [Float] = Array(repeating: 0, count: fftSize)
    private var smoothedSpectrum: [Float] = Array(repeating: 0, count: numSpectrumBars)
    private var runningMax: Float = 1e-4
    private var lastSpectrumUpdate: Date = .distantPast

    private init() {
        setupSpectrumAnalysis()
    }

    deinit {
        if let setup = fftSetup {
            vDSP_destroy_fftsetup(setup)
        }
    }

    // MARK: - Audio Session

    private func configureAudioSession() {
        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            logger.error("Session config failed: \(error)")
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
        installSpectrumTap()
        logger.info("Engine started with format: \(format)")
    }

    // MARK: - Playback

    func playFromURL(_ url: URL) async {
        stop()

        do {
            logger.info("Downloading from: \(url)")
            let (localURL, response) = try await URLSession.shared.download(from: url)

            let fileExtension = Self.resolveAudioExtension(from: url, response: response)
            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(fileExtension)
            try FileManager.default.moveItem(at: localURL, to: tempURL)
            logger.info("File saved to temp (detected format: \(fileExtension))")
            try playFile(at: tempURL)
        } catch {
            logger.error("Failed to play from URL: \(error)")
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
        logger.info("playFile called — path: \(url.lastPathComponent), exists: \(FileManager.default.fileExists(atPath: url.path))")

        stop()

        configureAudioSession()

        let file = try AVAudioFile(forReading: url)
        audioFile = file
        duration = Double(file.length) / file.processingFormat.sampleRate
        logger.info("File loaded — duration: \(self.duration)s")

        try setupAndStartEngine(format: file.processingFormat)
        playbackStartTimeOffset = 0

        scheduleGeneration &+= 1
        let gen = scheduleGeneration
        playerNode.scheduleFile(file, at: nil) { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, gen == self.scheduleGeneration else { return }
                self.handlePlaybackFinished()
            }
        }

        playerNode.play()
        isPlaying = true
        startProgressTimer()
        logger.info("Playback started")
    }

    func pause() {
        guard isPlaying else { return }
        playerNode.pause()
        isPlaying = false
        stopProgressTimer()
        logger.info("Paused")
    }

    func resume() {
        guard !isPlaying else { return }
        guard engine.isRunning else {
            logger.warning("Cannot resume — engine not running")
            return
        }
        guard audioFile != nil else {
            logger.warning("Cannot resume — no file loaded")
            return
        }

        playerNode.play()
        isPlaying = true
        startProgressTimer()
        logger.info("Resumed")
    }

    func togglePlayback() {
        if isPlaying {
            pause()
        } else {
            resume()
        }
    }

    func stop() {
        scheduleGeneration &+= 1   // invalidate any in-flight completion handlers
        removeSpectrumTap()
        playerNode.stop()
        engine.stop()
        isPlaying = false
        currentTime = 0
        spectrumLevels = Array(repeating: 0, count: Self.numSpectrumBars)
        smoothedSpectrum = Array(repeating: 0, count: Self.numSpectrumBars)
        runningMax = 1e-4
        stopProgressTimer()
        logger.info("Stopped")
    }

    // MARK: - Transpose

    func setSemitoneOffset(_ semitones: Int) {
        let clamped = max(Self.semitoneMin, min(Self.semitoneMax, semitones))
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
        progressTimer = Timer.scheduledTimer(withTimeInterval: Self.progressTimerInterval, repeats: true) { [weak self] _ in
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
        currentTime = playbackStartTimeOffset + Double(playerTime.sampleTime) / playerTime.sampleRate
        if currentTime >= duration {
            handlePlaybackFinished()
        }
    }

    func seek(to time: TimeInterval) {
        guard let file = audioFile else { return }
        let sampleRate = file.processingFormat.sampleRate
        let clampedTime = max(0, min(time, duration))
        let newFrame = AVAudioFramePosition(clampedTime * sampleRate)
        let remainingFrames = AVAudioFrameCount(max(0, file.length - newFrame))

        let wasPlaying = isPlaying
        scheduleGeneration &+= 1   // invalidate the previously-scheduled file's completion handler
        playerNode.stop()
        isPlaying = false

        guard remainingFrames > 0 else {
            currentTime = duration
            playbackStartTimeOffset = duration
            return
        }

        scheduleGeneration &+= 1
        let gen = scheduleGeneration
        playerNode.scheduleSegment(
            file,
            startingFrame: newFrame,
            frameCount: remainingFrames,
            at: nil
        ) { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, gen == self.scheduleGeneration else { return }
                self.handlePlaybackFinished()
            }
        }

        playbackStartTimeOffset = clampedTime
        currentTime = clampedTime

        if wasPlaying {
            playerNode.play()
            isPlaying = true
        }
    }

    private func handlePlaybackFinished() {
        isPlaying = false
        currentTime = duration
        spectrumLevels = Array(repeating: 0, count: Self.numSpectrumBars)
        stopProgressTimer()
        logger.info("Playback finished")
    }

    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(currentTime / duration, 1.0)
    }

    // MARK: - Spectrum Analysis

    private func setupSpectrumAnalysis() {
        fftSetup = vDSP_create_fftsetup(Self.log2N, FFTRadix(FFT_RADIX2))
        vDSP_hann_window(&hannWindow, vDSP_Length(Self.fftSize), Int32(vDSP_HANN_NORM))
    }

    private func installSpectrumTap() {
        let mixerNode = engine.mainMixerNode
        let tapFormat = mixerNode.outputFormat(forBus: 0)
        mixerNode.installTap(onBus: 0, bufferSize: AVAudioFrameCount(Self.fftSize), format: tapFormat) { [weak self] buffer, _ in
            self?.processBuffer(buffer)
        }
    }

    private func removeSpectrumTap() {
        engine.mainMixerNode.removeTap(onBus: 0)
    }

    private func processBuffer(_ buffer: AVAudioPCMBuffer) {
        // Throttle updates to ~30fps
        let now = Date()
        guard now.timeIntervalSince(lastSpectrumUpdate) >= 1.0 / 30.0 else { return }
        lastSpectrumUpdate = now

        guard let channelData = buffer.floatChannelData else { return }
        let frameLength = Int(buffer.frameLength)
        guard frameLength >= Self.fftSize else { return }

        // Mix to mono
        var samples = Array(UnsafeBufferPointer(start: channelData[0], count: Self.fftSize))
        if buffer.format.channelCount > 1 {
            let ch1 = Array(UnsafeBufferPointer(start: channelData[1], count: Self.fftSize))
            vDSP_vadd(samples, 1, ch1, 1, &samples, 1, vDSP_Length(Self.fftSize))
            var half: Float = 0.5
            vDSP_vsmul(samples, 1, &half, &samples, 1, vDSP_Length(Self.fftSize))
        }

        // Apply Hann window
        vDSP_vmul(samples, 1, hannWindow, 1, &samples, 1, vDSP_Length(Self.fftSize))

        // Pack real input into split complex (even indices → real, odd → imag)
        var real = stride(from: 0, to: Self.fftSize, by: 2).map { samples[$0] }
        var imag = stride(from: 1, to: Self.fftSize, by: 2).map { samples[$0] }

        // Forward FFT and magnitude calculation — pointers must remain valid for the full scope
        guard let setup = fftSetup else { return }
        var magnitudes = [Float](repeating: 0, count: Self.fftSize / 2)
        real.withUnsafeMutableBufferPointer { realPtr in
            imag.withUnsafeMutableBufferPointer { imagPtr in
                var splitComplex = DSPSplitComplex(realp: realPtr.baseAddress!, imagp: imagPtr.baseAddress!)
                vDSP_fft_zrip(setup, &splitComplex, 1, Self.log2N, FFTDirection(FFT_FORWARD))
                vDSP_zvabs(&splitComplex, 1, &magnitudes, 1, vDSP_Length(Self.fftSize / 2))
            }
        }
        var normFactor: Float = 1.0 / Float(Self.fftSize)
        vDSP_vsmul(magnitudes, 1, &normFactor, &magnitudes, 1, vDSP_Length(Self.fftSize / 2))

        let sampleRate = Float(buffer.format.sampleRate)
        var bands = computeFrequencyBands(magnitudes: magnitudes, sampleRate: sampleRate)

        // Running normalization keeps the display scale stable across different volumes
        var bandMax: Float = 0
        vDSP_maxv(bands, 1, &bandMax, vDSP_Length(Self.numSpectrumBars))
        runningMax = max(runningMax * 0.995, bandMax)
        if runningMax > 1e-4 {
            var invMax = 1.0 / runningMax
            vDSP_vsmul(bands, 1, &invMax, &bands, 1, vDSP_Length(Self.numSpectrumBars))
        }

        // Asymmetric smoothing: fast attack (α=0.8), slow decay (α=0.15)
        for i in 0..<Self.numSpectrumBars {
            let alpha = bands[i] > smoothedSpectrum[i] ? Self.attackAlpha : Self.decayAlpha
            smoothedSpectrum[i] = alpha * bands[i] + (1.0 - alpha) * smoothedSpectrum[i]
        }

        let result = smoothedSpectrum
        DispatchQueue.main.async { [weak self] in
            self?.spectrumLevels = result
        }
    }

    private func computeFrequencyBands(magnitudes: [Float], sampleRate: Float) -> [Float] {
        let binWidth = sampleRate / Float(Self.fftSize)
        let logMin = log10(Self.minFrequency)
        let logMax = log10(Self.maxFrequency)
        var bands = [Float](repeating: 0, count: Self.numSpectrumBars)

        for i in 0..<Self.numSpectrumBars {
            let lowFreq = pow(10, logMin + (logMax - logMin) * Float(i) / Float(Self.numSpectrumBars))
            let highFreq = pow(10, logMin + (logMax - logMin) * Float(i + 1) / Float(Self.numSpectrumBars))

            let lowBin = max(0, Int(lowFreq / binWidth))
            let highBin = min(magnitudes.count - 1, Int(highFreq / binWidth))

            if lowBin <= highBin {
                var mean: Float = 0
                let slice = Array(magnitudes[lowBin...highBin])
                vDSP_meanv(slice, 1, &mean, vDSP_Length(slice.count))
                bands[i] = mean
            }
        }

        return bands
    }
}
