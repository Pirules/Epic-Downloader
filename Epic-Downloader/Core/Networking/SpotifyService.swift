import Foundation

actor SpotifyService {
    static let shared = SpotifyService()

    private var accessToken: String?
    private var tokenExpiration: Date?
    private let session = URLSession.shared
    private let decoder = JSONDecoder()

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

        print("[Spotify] Auth request to: \(url)")
        print("[Spotify] Client ID length: \(clientID.count), Secret length: \(clientSecret.count)")

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        print("[Spotify] Auth response status: \(httpResponse.statusCode)")

        if httpResponse.statusCode != 200 {
            if let body = String(data: data, encoding: .utf8) {
                print("[Spotify] Auth error body: \(body)")
            }
            throw APIError.httpError(statusCode: httpResponse.statusCode)
        }

        let tokenResponse = try decoder.decode(SpotifyTokenResponse.self, from: data)
        accessToken = tokenResponse.accessToken
        tokenExpiration = Date().addingTimeInterval(TimeInterval(tokenResponse.expiresIn - 60))
        print("[Spotify] Auth success, token expires in \(tokenResponse.expiresIn)s")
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

        let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        let urlString = "https://api.spotify.com/v1/search?q=\(encodedQuery)&type=track&limit=\(limit)&market=US"

        guard let url = URL(string: urlString) else {
            throw APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        print("[Spotify] Search request: \(url)")

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        print("[Spotify] Search response status: \(httpResponse.statusCode)")

        switch httpResponse.statusCode {
        case 200:
            break
        case 400:
            if let body = String(data: data, encoding: .utf8) {
                print("[Spotify] 400 error body: \(body)")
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
                print("[Spotify] Error body: \(body)")
            }
            throw APIError.httpError(statusCode: httpResponse.statusCode)
        }

        let searchResponse = try decoder.decode(SpotifySearchResponse.self, from: data)
        return searchResponse.tracks?.items.map { $0.toDomain() } ?? []
    }
}
