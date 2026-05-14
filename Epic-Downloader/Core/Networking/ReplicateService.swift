import Foundation

nonisolated struct ReplicatePrediction: Decodable, Sendable {
    let id: String
    let status: String
    let output: ReplicateOutput?
    let error: String?
}

nonisolated struct ReplicateOutput: Decodable, Sendable {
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

private struct ReplicateModel: Decodable {
    let latestVersion: VersionRef
    enum CodingKeys: String, CodingKey {
        case latestVersion = "latest_version"
    }
    struct VersionRef: Decodable {
        let id: String
    }
}

actor ReplicateService {
    static let shared = ReplicateService()

    private let session = URLSession.shared
    private let decoder = JSONDecoder()
    private let baseURL = "https://api.replicate.com/v1"

    private static let maxPollAttempts = 120
    private static let pollIntervalSeconds: Double = 3

    private var cachedLatestVersion: String?

    func removeVocals(audioURL: URL) async throws -> URL {
        let token = AppConfig.replicateAPIToken
        let version = try await latestModelVersion(token: token)
        let predictionURL = URL(string: "\(baseURL)/predictions")!

        var request = URLRequest(url: predictionURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 300

        let body: [String: Any] = [
            "version": version,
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
            let respBody = String(data: data, encoding: .utf8) ?? "(no body)"
            throw APIError.serverError("Replicate \(code): \(respBody)")
        }

        let prediction = try decoder.decode(ReplicatePrediction.self, from: data)

        return try await pollForResult(predictionId: prediction.id, token: token)
    }

    private func latestModelVersion(token: String) async throws -> String {
        if let cached = cachedLatestVersion { return cached }
        let url = URL(string: "\(baseURL)/models/\(AppConfig.demucsModelVersion)")!
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await session.data(for: request)
        let model = try decoder.decode(ReplicateModel.self, from: data)
        cachedLatestVersion = model.latestVersion.id
        return model.latestVersion.id
    }

    private func pollForResult(predictionId: String, token: String) async throws -> URL {
        let pollURL = URL(string: "\(baseURL)/predictions/\(predictionId)")!

        for _ in 0..<Self.maxPollAttempts {
            try await Task.sleep(for: .seconds(Self.pollIntervalSeconds))

            var request = URLRequest(url: pollURL)
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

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

        let timeout = Int(Double(Self.maxPollAttempts) * Self.pollIntervalSeconds)
        throw APIError.serverError("Vocal removal timed out after \(timeout) seconds")
    }
}
