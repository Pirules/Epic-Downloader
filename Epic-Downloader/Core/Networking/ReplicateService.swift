import Foundation

actor ReplicateService {
    static let shared = ReplicateService()

    private let session = URLSession.shared
    private let decoder = JSONDecoder()
    private let baseURL = "https://api.replicate.com/v1"

    /// Sends audio to Replicate's Demucs model for vocal removal.
    /// Returns a URL to the backing track (no vocals) stem.
    func removeVocals(audioURL: URL) async throws -> URL {
        let predictionURL = URL(string: "\(baseURL)/predictions")!

        var request = URLRequest(url: predictionURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(AppConfig.replicateAPIToken)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 300

        let body: [String: Any] = [
            "version": "25a173108cff36ef9f80f854c162d01df9e6528be175794b81571f6c6b7ce080",
            "input": [
                "audio": audioURL.absoluteString,
                "stem": "vocals"
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw APIError.httpError(statusCode: code)
        }

        let prediction = try decoder.decode(ReplicatePrediction.self, from: data)

        return try await pollForResult(predictionId: prediction.id)
    }

    // MARK: - Polling

    private func pollForResult(predictionId: String) async throws -> URL {
        let pollURL = URL(string: "\(baseURL)/predictions/\(predictionId)")!
        let maxAttempts = 120
        let pollInterval: UInt64 = 3_000_000_000 // 3 seconds

        for _ in 0..<maxAttempts {
            try await Task.sleep(nanoseconds: pollInterval)

            var request = URLRequest(url: pollURL)
            request.setValue("Bearer \(AppConfig.replicateAPIToken)", forHTTPHeaderField: "Authorization")

            let (data, _) = try await session.data(for: request)
            let prediction = try decoder.decode(ReplicatePrediction.self, from: data)

            switch prediction.status {
            case "succeeded":
                guard let outputURLString = prediction.output?.noVocals ?? prediction.output?.other,
                      let outputURL = URL(string: outputURLString) else {
                    throw APIError.noData
                }
                return outputURL

            case "failed", "canceled":
                let errorMsg = prediction.error ?? "Vocal removal failed"
                throw APIError.serverError(errorMsg)

            default:
                continue
            }
        }

        throw APIError.serverError("Vocal removal timed out after \(maxAttempts * 3) seconds")
    }
}

// MARK: - Response Models

struct ReplicatePrediction: Decodable {
    let id: String
    let status: String
    let output: ReplicateOutput?
    let error: String?
}

struct ReplicateOutput: Decodable {
    let vocals: String?
    let noVocals: String?
    let drums: String?
    let bass: String?
    let other: String?

    enum CodingKeys: String, CodingKey {
        case vocals
        case noVocals = "no_vocals"
        case drums
        case bass
        case other
    }

    init(from decoder: Decoder) throws {
        // Demucs output can vary by model version.
        // Try dictionary format first, then handle other formats.
        if let container = try? decoder.container(keyedBy: CodingKeys.self) {
            vocals = try container.decodeIfPresent(String.self, forKey: .vocals)
            noVocals = try container.decodeIfPresent(String.self, forKey: .noVocals)
            drums = try container.decodeIfPresent(String.self, forKey: .drums)
            bass = try container.decodeIfPresent(String.self, forKey: .bass)
            other = try container.decodeIfPresent(String.self, forKey: .other)
        } else {
            vocals = nil
            noVocals = nil
            drums = nil
            bass = nil
            other = nil
        }
    }
}
