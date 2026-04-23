## Learned User Preferences

- Prefers building iOS-only (iPhone target); encountered macOS-unavailable APIs when building for Mac — always target iOS
- Wants mini player to appear as a small floating circle on the bottom-left corner, not a bar above the tab switcher
- Prefers the mini player to only show after leaving the song detail view and returning to the list
- Tests on a physical iPhone during development, not just the simulator
- Wants detailed console logging (e.g. `[AudioEngine]`, `[Spotify]`, `[LibraryView]` prefixes) to diagnose issues
- Prefers commit-and-push as a single action when explicitly requested
- Uses the `swiftui-development` project skill for SwiftUI guidance; prefers iOS 17+ patterns with `@Observable`
- GitHub remote is `Pirules/Epic-Downloader`; SSH key mismatch may block pushes — verify push access before committing

## Learned Workspace Facts

- Epic-Downloader is a SwiftUI MVVM app for singers/performers to search, preview, and download backing tracks
- Spotify Client Credentials flow is used for search; `preview_url` is almost always null — `ITunesPreviewService` provides fallback 30-second previews
- iTunes preview URLs serve AAC/M4A files; `AudioEngine.resolveAudioExtension` detects format from Content-Type header and URL to save with correct extension
- `AudioEngine` uses `AVAudioEngine` + `AVAudioPlayerNode`; must rebuild engine per playback to avoid format mismatch crashes
- `PlayerViewModel.shared` is the singleton managing now-playing state; `MiniPlayerView` reads from it
- `matchedGeometryEffect` was removed from song detail navigation because it conflicts with `NavigationStack` push transitions — replaced with spring scale-in animation
- App has two tabs: Search and Library; `ContentView` holds the `TabView`
- Secrets (`SPOTIFY_CLIENT_ID`, `SPOTIFY_CLIENT_SECRET`, `REPLICATE_API_TOKEN`) are stored in `AppConfig.swift` — do not commit real values
- `BackingTrack` is a SwiftData `@Model` persisted locally; `FileStorageService` manages on-disk audio files
- A Python backend (separate from the iOS app) handles YouTube audio extraction for backing track downloads
- Spotify API `limit` parameter caused 400 errors — must be between 1 and 50 with `market` set to `US`
- `SongRowView` shows a "No Preview" badge when `hasPreview` is false; play button in `SongDetailView` is disabled when `previewURL` is nil