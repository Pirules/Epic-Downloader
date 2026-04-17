import Foundation

nonisolated struct ExtractAudioResponse: Decodable, Sendable {
    let audioURL: String
    let title: String?
    let duration: Double?

    enum CodingKeys: String, CodingKey {
        case audioURL = "audio_url"
        case title
        case duration
    }
}

actor BackendService {
    static let shared = BackendService()

    private let session = URLSession.shared
    private let decoder = JSONDecoder()

    func extractAudio(title: String, artist: String) async throws -> URL {
        let baseURL = AppConfig.backendBaseURL
        let url = URL(string: baseURL + "/extract")!

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 120

        let body: [String: String] = [
            "title": title,
            "artist": artist
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            throw APIError.httpError(statusCode: httpResponse.statusCode)
        }

        let result = try decoder.decode(ExtractAudioResponse.self, from: data)

        guard let audioURL = URL(string: result.audioURL) else {
            throw APIError.invalidURL
        }

        return audioURL
    }
}
