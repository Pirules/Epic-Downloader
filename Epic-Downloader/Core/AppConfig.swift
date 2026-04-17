import Foundation

enum AppConfig {
    // MARK: - Spotify
    // Replace with your actual Spotify credentials from https://developer.spotify.com/dashboard
    static let spotifyClientID = "YOUR_SPOTIFY_CLIENT_ID"
    static let spotifyClientSecret = "YOUR_SPOTIFY_CLIENT_SECRET"

    // MARK: - Replicate
    // Get your token from https://replicate.com/account/api-tokens
    static let replicateAPIToken = "YOUR_REPLICATE_API_TOKEN"

    // MARK: - Backend
    // Your yt-dlp backend URL (e.g., deployed on Railway/Render/Fly.io)
    static let backendBaseURL = "https://your-backend.example.com"

    // MARK: - Replicate Model
    static let demucsModelVersion = "ryan5453/demucs"
}
