import Foundation
import OSLog

private let logger = Logger(subsystem: "EpicDownloader", category: "Spotify")

actor SpotifyService {
    static let shared = SpotifyService()

    private var accessToken: String?
    private var tokenExpiration: Date?
    private let session = URLSession.shared
    private let decoder = JSONDecoder()

    private static let itunesFallbackConcurrency = 5

    // MARK: - Authentication (Client Credentials)

    private func authenticate() async throws {
        let url = URL(string: "https://accounts.spotify.com/api/token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"

        let clientID = AppConfig.spotifyClientID
        let clientSecret = AppConfig.spotifyClientSecret
        let credentials = "\(clientID):\(clientSecret)"

        guard let credentialsData = credentials.data(using: .utf8) else {
            throw APIError.unauthorized
        }
        let base64Credentials = credentialsData.base64EncodedString()

        request.setValue("Basic \(base64Credentials)", forHTTPHeaderField: "Authorization")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = "grant_type=client_credentials".data(using: .utf8)

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        logger.info("Auth response status: \(httpResponse.statusCode)")

        if httpResponse.statusCode != 200 {
            if let body = String(data: data, encoding: .utf8) {
                logger.error("Auth error: \(body)")
            }
            throw APIError.httpError(statusCode: httpResponse.statusCode)
        }

        let tokenResponse = try decoder.decode(SpotifyTokenResponse.self, from: data)
        accessToken = tokenResponse.accessToken
        tokenExpiration = Date().addingTimeInterval(TimeInterval(tokenResponse.expiresIn - 60))
        logger.info("Auth success, token expires in \(tokenResponse.expiresIn)s")
    }

    private func getValidToken() async throws -> String {
        if let token = accessToken, let expiration = tokenExpiration, Date() < expiration {
            return token
        }
        try await authenticate()
        guard let token = accessToken else {
            throw APIError.unauthorized
        }
        return token
    }

    // MARK: - Search

    func search(query: String, limit: Int = 10) async throws -> [SpotifyTrack] {
        let token = try await getValidToken()

        let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        let urlString = "https://api.spotify.com/v1/search?q=\(encodedQuery)&type=track&limit=\(limit)&market=US"

        guard let url = URL(string: urlString) else {
            throw APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        logger.info("Search response status: \(httpResponse.statusCode)")

        switch httpResponse.statusCode {
        case 200:
            break
        case 400:
            if let body = String(data: data, encoding: .utf8) {
                logger.error("400 error: \(body)")
            }
            throw APIError.httpError(statusCode: 400)
        case 401:
            accessToken = nil
            tokenExpiration = nil
            throw APIError.unauthorized
        case 429:
            throw APIError.rateLimited
        default:
            if let body = String(data: data, encoding: .utf8) {
                logger.error("Search error: \(body)")
            }
            throw APIError.httpError(statusCode: httpResponse.statusCode)
        }

        let searchResponse = try decoder.decode(SpotifySearchResponse.self, from: data)
        var tracks = searchResponse.tracks?.items.map { $0.toDomain() } ?? []

        let tracksNeedingPreview = tracks.enumerated().filter { $0.element.previewURL == nil }
        if !tracksNeedingPreview.isEmpty {
            logger.info("\(tracksNeedingPreview.count)/\(tracks.count) tracks missing preview_url, trying iTunes fallback...")
            await withTaskGroup(of: (Int, URL?).self) { group in
                var pendingIndex = 0
                let maxConcurrent = Self.itunesFallbackConcurrency

                // Seed the first batch
                let initialCount = min(maxConcurrent, tracksNeedingPreview.count)
                for i in 0..<initialCount {
                    let (index, track) = tracksNeedingPreview[i]
                    group.addTask {
                        let url = await ITunesPreviewService.shared.fetchPreviewURL(
                            title: track.name,
                            artist: track.artistName
                        )
                        return (index, url)
                    }
                }
                pendingIndex = initialCount

                for await (index, previewURL) in group {
                    // Add the next item as a slot opens up
                    if pendingIndex < tracksNeedingPreview.count {
                        let (idx, trk) = tracksNeedingPreview[pendingIndex]
                        group.addTask {
                            let url = await ITunesPreviewService.shared.fetchPreviewURL(
                                title: trk.name,
                                artist: trk.artistName
                            )
                            return (idx, url)
                        }
                        pendingIndex += 1
                    }

                    if let previewURL {
                        let old = tracks[index]
                        tracks[index] = SpotifyTrack(
                            id: old.id,
                            name: old.name,
                            artistName: old.artistName,
                            albumName: old.albumName,
                            albumArtURL: old.albumArtURL,
                            previewURL: previewURL,
                            durationMs: old.durationMs,
                            spotifyURI: old.spotifyURI
                        )
                    }
                }
            }
            let resolved = tracks.filter { $0.previewURL != nil }.count
            logger.info("After iTunes fallback: \(resolved)/\(tracks.count) tracks have previews")
        }

        return tracks
    }
}
