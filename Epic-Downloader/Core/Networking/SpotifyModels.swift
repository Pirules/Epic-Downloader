import Foundation

nonisolated struct SpotifyTrack: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let artistName: String
    let albumName: String
    let albumArtURL: URL?
    let previewURL: URL?
    let durationMs: Int
    let spotifyURI: String

    var durationFormatted: String {
        let totalSeconds = durationMs / 1000
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: SpotifyTrack, rhs: SpotifyTrack) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Spotify API Response Models

nonisolated struct SpotifySearchResponse: Decodable, Sendable {
    let tracks: SpotifyTracksContainer?
}

nonisolated struct SpotifyTracksContainer: Decodable, Sendable {
    let items: [SpotifyTrackDTO]
}

nonisolated struct SpotifyTrackDTO: Decodable, Sendable {
    let id: String
    let name: String
    let artists: [SpotifyArtistDTO]
    let album: SpotifyAlbumDTO
    let previewUrl: String?
    let durationMs: Int
    let uri: String

    enum CodingKeys: String, CodingKey {
        case id, name, artists, album, uri
        case previewUrl = "preview_url"
        case durationMs = "duration_ms"
    }

    func toDomain() -> SpotifyTrack {
        let largestImage = album.images.max(by: { $0.width ?? 0 < $1.width ?? 0 })
        return SpotifyTrack(
            id: id,
            name: name,
            artistName: artists.map(\.name).joined(separator: ", "),
            albumName: album.name,
            albumArtURL: largestImage.flatMap { URL(string: $0.url) },
            previewURL: previewUrl.flatMap { URL(string: $0) },
            durationMs: durationMs,
            spotifyURI: uri
        )
    }
}

nonisolated struct SpotifyArtistDTO: Decodable, Sendable {
    let name: String
}

nonisolated struct SpotifyAlbumDTO: Decodable, Sendable {
    let name: String
    let images: [SpotifyImageDTO]
}

nonisolated struct SpotifyImageDTO: Decodable, Sendable {
    let url: String
    let width: Int?
    let height: Int?
}

// MARK: - Auth Response

nonisolated struct SpotifyTokenResponse: Decodable, Sendable {
    let accessToken: String
    let tokenType: String
    let expiresIn: Int

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
    }
}
