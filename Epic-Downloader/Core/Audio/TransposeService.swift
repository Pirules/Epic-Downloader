import Foundation

/// Utility for transpose calculations, independent of the audio engine.
enum TransposeService {
    static let minSemitones = -12
    static let maxSemitones = 12
    static let centsPerSemitone: Float = 100.0

    static func pitchInCents(for semitones: Int) -> Float {
        Float(clamped(semitones)) * centsPerSemitone
    }

    static func clamped(_ semitones: Int) -> Int {
        max(minSemitones, min(maxSemitones, semitones))
    }

    static func semitoneLabel(for offset: Int) -> String {
        switch offset {
        case let n where n > 0: return "+\(n)"
        case 0: return "0"
        default: return "\(offset)"
        }
    }

    /// Returns the musical key after transposing by the given semitone offset.
    static func transposedKey(from key: String, by semitones: Int) -> String {
        let keys = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        guard let index = keys.firstIndex(of: key.uppercased()) else { return key }
        let newIndex = (index + semitones % 12 + 12) % 12
        return keys[newIndex]
    }
}
