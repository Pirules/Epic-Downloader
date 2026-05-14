import Foundation
import OSLog

private let logger = Logger(subsystem: "EpicDownloader", category: "iTunes")

actor ITunesPreviewService {
    static let shared = ITunesPreviewService()

    private let session = URLSession.shared
    private let decoder = JSONDecoder()

    func fetchPreviewURL(title: String, artist: String) async -> URL? {
        let searchTerm = "\(title) \(artist)"
        guard let encoded = searchTerm.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://itunes.apple.com/search?term=\(encoded)&media=music&entity=song&limit=5") else {
            return nil
        }

        do {
            let (data, response) = try await session.data(for: URLRequest(url: url))

            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return nil
            }

            let result = try decoder.decode(ITunesSearchResponse.self, from: data)

            let normalizedTitle = title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            let normalizedArtist = artist.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)

            let bestMatch = result.results.first { item in
                let matchTitle = item.trackName.lowercased()
                let matchArtist = item.artistName.lowercased()
                return matchTitle.contains(normalizedTitle) || normalizedTitle.contains(matchTitle)
                    && (matchArtist.contains(normalizedArtist) || normalizedArtist.contains(matchArtist))
            } ?? result.results.first

            guard let match = bestMatch, let previewString = match.previewUrl else {
                return nil
            }

            return URL(string: previewString)

        } catch {
            logger.error("Preview lookup failed: \(error.localizedDescription)")
            return nil
        }
    }
}

// MARK: - iTunes API Response

private struct ITunesSearchResponse: Decodable {
    let resultCount: Int
    let results: [ITunesTrack]
}

private struct ITunesTrack: Decodable {
    let trackName: String
    let artistName: String
    let previewUrl: String?
}
