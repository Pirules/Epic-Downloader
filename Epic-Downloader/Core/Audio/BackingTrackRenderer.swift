import Foundation
import AVFoundation
import OSLog

private let logger = Logger(subsystem: "EpicDownloader", category: "Renderer")

/// Renders an audio segment with pitch shift baked in, written to disk as M4A AAC.
struct BackingTrackRenderer: Sendable {
    enum RendererError: Error, LocalizedError {
        case emptySegment
        case bufferAllocationFailed
        case renderFailed

        var errorDescription: String? {
            switch self {
            case .emptySegment: return "The selected range has zero length"
            case .bufferAllocationFailed: return "Failed to allocate render buffer"
            case .renderFailed: return "Audio rendering failed"
            }
        }
    }

    static func render(
        source: URL,
        semitones: Int,
        startTime: TimeInterval,
        endTime: TimeInterval,
        destination: URL
    ) async throws {
        try await Task.detached(priority: .userInitiated) {
            try renderSync(
                source: source,
                semitones: semitones,
                startTime: startTime,
                endTime: endTime,
                destination: destination
            )
        }.value
    }

    private static func renderSync(
        source: URL,
        semitones: Int,
        startTime: TimeInterval,
        endTime: TimeInterval,
        destination: URL
    ) throws {
        let sourceFile = try AVAudioFile(forReading: source)
        let sourceFormat = sourceFile.processingFormat
        let sampleRate = sourceFormat.sampleRate

        let totalFrames = sourceFile.length
        let clampedStart = max(0, min(AVAudioFramePosition(startTime * sampleRate), totalFrames))
        let clampedEnd = max(clampedStart, min(AVAudioFramePosition(endTime * sampleRate), totalFrames))
        let segmentLength = AVAudioFrameCount(clampedEnd - clampedStart)
        guard segmentLength > 0 else { throw RendererError.emptySegment }

        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let pitchUnit = AVAudioUnitTimePitch()
        pitchUnit.pitch = Float(semitones * 100)
        pitchUnit.rate = 1.0

        engine.attach(player)
        engine.attach(pitchUnit)
        engine.connect(player, to: pitchUnit, format: sourceFormat)
        engine.connect(pitchUnit, to: engine.mainMixerNode, format: sourceFormat)

        let maxFrames: AVAudioFrameCount = 4096
        try engine.enableManualRenderingMode(.offline, format: sourceFormat, maximumFrameCount: maxFrames)
        try engine.start()

        player.scheduleSegment(
            sourceFile,
            startingFrame: clampedStart,
            frameCount: segmentLength,
            at: nil,
            completionHandler: nil
        )
        player.play()

        let outputSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: sourceFormat.channelCount,
            AVEncoderBitRateKey: 192_000
        ]
        let outputFile = try AVAudioFile(forWriting: destination, settings: outputSettings)

        guard let renderBuffer = AVAudioPCMBuffer(
            pcmFormat: engine.manualRenderingFormat,
            frameCapacity: maxFrames
        ) else {
            throw RendererError.bufferAllocationFailed
        }

        let totalToRender = Int64(segmentLength)
        while engine.manualRenderingSampleTime < totalToRender {
            let remaining = totalToRender - engine.manualRenderingSampleTime
            let framesToRender = AVAudioFrameCount(min(Int64(maxFrames), remaining))
            let status = try engine.renderOffline(framesToRender, to: renderBuffer)
            switch status {
            case .success:
                try outputFile.write(from: renderBuffer)
            case .insufficientDataFromInputNode, .cannotDoInCurrentContext:
                break
            case .error:
                throw RendererError.renderFailed
            @unknown default:
                break
            }
        }

        player.stop()
        engine.stop()
        // outputFile flushes on deinit when this function returns
        logger.info("Rendered backing track → \(destination.lastPathComponent) (semitones: \(semitones), \(String(format: "%.1f", endTime - startTime))s)")
    }
}
