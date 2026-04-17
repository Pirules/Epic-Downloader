import Foundation

actor FileStorageService {
    static let shared = FileStorageService()

    private let fileManager = FileManager.default

    var backingTracksDirectory: URL {
        let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        let tracksDir = documentsURL.appendingPathComponent("BackingTracks", isDirectory: true)
        if !fileManager.fileExists(atPath: tracksDir.path) {
            try? fileManager.createDirectory(at: tracksDir, withIntermediateDirectories: true)
        }
        return tracksDir
    }

    /// Downloads audio from a URL and saves it to local storage.
    /// Returns the local file path relative to Documents.
    func downloadAndSave(
        from remoteURL: URL,
        trackId: String,
        title: String,
        artist: String
    ) async throws -> String {
        let (tempURL, _) = try await URLSession.shared.download(from: remoteURL)

        let sanitizedTitle = sanitizeFilename("\(artist) - \(title)")
        let fileName = "\(sanitizedTitle)_\(trackId.prefix(8)).m4a"
        let destinationURL = backingTracksDirectory.appendingPathComponent(fileName)

        if fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }

        try fileManager.moveItem(at: tempURL, to: destinationURL)

        return "BackingTracks/\(fileName)"
    }

    func deleteFile(at relativePath: String) throws {
        let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        let fullURL = documentsURL.appendingPathComponent(relativePath)
        if fileManager.fileExists(atPath: fullURL.path) {
            try fileManager.removeItem(at: fullURL)
        }
    }

    func fileURL(for relativePath: String) -> URL {
        let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        return documentsURL.appendingPathComponent(relativePath)
    }

    func fileExists(at relativePath: String) -> Bool {
        let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        return fileManager.fileExists(atPath: documentsURL.appendingPathComponent(relativePath).path)
    }

    private func sanitizeFilename(_ name: String) -> String {
        let invalidChars = CharacterSet(charactersIn: ":/\\?%*|\"<>")
        return name
            .components(separatedBy: invalidChars)
            .joined(separator: "_")
            .trimmingCharacters(in: .whitespaces)
    }
}
