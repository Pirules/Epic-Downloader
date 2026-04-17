import Foundation

actor SpotifyService {
    static let shared = SpotifyService()

    private var accessToken: String?
    private var tokenExpiration: Date?
    private let session = URLSession.shared
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        return d
    }()

    // MARK: - Authentication (Client Credentials)

    private func authenticate() async throws {
        let url = URL(string: "https://accounts.spotify.com/api/token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"

        let credentials = "\(AppConfig.spotifyClientID):\(AppConfig.spotifyClientSecret)"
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
        guard httpResponse.statusCode == 200 else {
            throw APIError.httpError(statusCode: httpResponse.statusCode)
        }

        let tokenResponse = try decoder.decode(SpotifyTokenResponse.self, from: data)
        accessToken = tokenResponse.accessToken
        tokenExpiration = Date().addingTimeInterval(TimeInterval(tokenResponse.expiresIn - 60))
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

    func search(query: String, limit: Int = 20) async throws -> [SpotifyTrack] {
        let token = try await getValidToken()

        guard var components = URLComponents(string: "https://api.spotify.com/v1/search") else {
            throw APIError.invalidURL
        }
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "type", value: "track"),
            URLQueryItem(name: "limit", value: "\(limit)"),
            URLQueryItem(name: "market", value: "US")
        ]

        guard let url = components.url else {
            throw APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        switch httpResponse.statusCode {
        case 200:
            break
        case 401:
            accessToken = nil
            tokenExpiration = nil
            throw APIError.unauthorized
        case 429:
            throw APIError.rateLimited
        default:
            throw APIError.httpError(statusCode: httpResponse.statusCode)
        }

        let searchResponse = try decoder.decode(SpotifySearchResponse.self, from: data)
        return searchResponse.tracks?.items.map { $0.toDomain() } ?? []
    }
}
