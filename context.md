## Epic-Downloader -- Full Development Context

### What Is This App?

**Epic-Downloader** is an iOS SwiftUI app for singers/performers. It lets them search songs via Spotify, preview 30-second clips, and download AI-generated backing tracks (vocals removed) to their library for practice with transpose support.

---

### Architecture

- **Pattern**: MVVM with `@Observable` (iOS 17+), SwiftData for persistence
- **Language**: Swift, SwiftUI-first
- **Target**: iOS only (iPhone)

### Project Structure

```
Epic-Downloader/
├── Epic_DownloaderApp.swift          # @main entry, WindowGroup + SwiftData ModelContainer
├── ContentView.swift                 # Root view: NavigationStack with toolbar Menu (Search/Library), MiniPlayer overlay
├── Core/
│   ├── AppConfig.swift               # Spotify client ID/secret, Replicate API token, backend URL
│   ├── Audio/
│   │   ├── AudioEngine.swift         # @Observable singleton: AVAudioEngine + AVAudioPlayerNode + TimePitch, handles download/play/pause/stop/transpose
│   │   └── TransposeService.swift    # Pure functions: semitone clamping, pitch-in-cents, key transposition
│   ├── Extensions/
│   │   ├── Color+Theme.swift         # Color.theme namespace (background, primaryText, accent, secondary, cardBackground)
│   │   └── Font+Theme.swift          # Font.theme namespace (serif titles, system body)
│   ├── Networking/
│   │   ├── APIError.swift            # Unified error enum
│   │   ├── SpotifyService.swift      # Actor: Client Credentials auth, /v1/search, iTunes fallback for missing previews
│   │   ├── SpotifyModels.swift       # SpotifyTrack domain model + DTO layer
│   │   ├── ITunesPreviewService.swift # Actor: fetches 30s preview URLs from iTunes Search API (fallback)
│   │   ├── BackendService.swift      # Actor: POST /extract to Python backend for YouTube audio
│   │   └── ReplicateService.swift    # Actor: Demucs AI vocal removal via Replicate API
│   └── Persistence/
│       ├── BackingTrack.swift        # SwiftData @Model: trackId, title, artist, filePath, semitoneOffset, etc.
│       └── FileStorageService.swift  # Actor: Documents/BackingTracks/ management, download/delete/resolve
├── Features/
│   ├── Search/
│   │   ├── SearchView.swift          # Search UI: header, search bar, results list (SongRowView), shimmer loading
│   │   └── SearchViewModel.swift     # @Observable: debounced search (300ms), calls SpotifyService
│   ├── Library/
│   │   ├── LibraryView.swift         # 2-column grid of saved tracks, play/share/delete, empty state
│   │   └── LibraryViewModel.swift    # @Observable: SwiftData queries, delete, save, file URL resolution
│   ├── Player/
│   │   ├── MiniPlayerView.swift      # Full-width bottom bar: progress line, album art, title, play/pause, close
│   │   └── PlayerViewModel.swift     # @Observable singleton: now-playing metadata, isDetailViewActive flag, proxies AudioEngine
│   └── SongDetail/
│       ├── SongDetailView.swift      # Full detail page: album art, info, waveform, preview player, transpose, backing track download
│       └── SongDetailViewModel.swift # @Observable: preview playback, transpose, backing track pipeline (3 stages)
├── UI/
│   ├── Components/
│   │   ├── AlbumArtView.swift        # AsyncImage wrapper with shimmer placeholder
│   │   ├── SearchBarView.swift       # Styled text field with icons
│   │   ├── SongRowView.swift         # List row: album art, title, artist, "No Preview" badge, duration
│   │   ├── TransposeControl.swift    # +/- buttons, semitone display, reset
│   │   └── WaveformView.swift        # Animated bar chart visualization
│   └── Modifiers/
│       └── ShimmerModifier.swift     # Sliding gradient shimmer effect
└── backend/                          # Python FastAPI server
    ├── main.py                       # POST /extract (yt-dlp + ffmpeg), GET /files/{name}, GET /health
    ├── requirements.txt              # fastapi, uvicorn, yt-dlp, python-multipart, boto3
    ├── Dockerfile                    # Python 3.12-slim + ffmpeg
    └── README.md                     # Setup + deployment docs
```

---

### Key Data Flow: Backing Track Pipeline

1. User searches via **Spotify API** (Client Credentials flow)
2. Missing `preview_url` fields are filled from **iTunes Search API** (concurrent TaskGroup)
3. User previews a 30s clip via `AudioEngine` (AVAudioEngine + AVAudioPlayerNode)
4. "Get Backing Track" triggers 3-stage pipeline:
  - **Stage 1**: `BackendService.extractAudio()` -- Python backend uses yt-dlp to find YouTube audio
  - **Stage 2**: `ReplicateService.removeVocals()` -- Demucs AI model on Replicate removes vocals
  - **Stage 3**: `FileStorageService.downloadAndSave()` -- downloads the instrumental to local storage
5. Saved tracks appear in the **Library** grid with transpose support (-12 to +12 semitones)

---

### Key Technical Decisions & Bugs Fixed

1. **Spotify preview_url is almost always null** (since late 2024 with Client Credentials flow). Fixed by adding `ITunesPreviewService` as fallback.
2. **iTunes previews are AAC/M4A, not MP3**. `AudioEngine.resolveAudioExtension()` detects format from Content-Type header and URL to save with correct extension. Was causing `error 1685348671` when saved as `.mp3`.
3. **"Cannot resume, engine not running"** error. Fixed by adding guards, detailed logging, and proper state management in `AudioEngine` (pause/resume/stop).
4. **Mini player only shows after leaving song detail**. `PlayerViewModel.isDetailViewActive` flag is set `true` on detail appear, `false` on disappear. `isVisible` requires both a current track AND `!isDetailViewActive`.
5. **Audio continues playing when leaving detail view**. `onDisappear` no longer calls `stopPlayback()` so the mini player can continue playback.
6. **Tab bar replaced with toolbar menu**. `ContentView` uses a single `NavigationStack` with a `Menu` in `topBarLeading` placement instead of a `TabView`.
7. **matchedGeometryEffect removed** from song detail navigation because it conflicts with `NavigationStack` push transitions -- replaced with spring scale-in animation.

---

### Current State of Modified Files (Uncommitted Changes)

The following files have uncommitted changes per `git status`:

- `ContentView.swift` -- TabView replaced with NavigationStack + toolbar Menu
- `MiniPlayerView.swift` -- Reverted to full-width bottom bar design
- `PlayerViewModel.swift` -- Added `isDetailViewActive` flag
- `SongDetailView.swift` -- Sets `isDetailViewActive` on appear/disappear, no longer stops playback on disappear

---

### User Preferences

- iOS-only target (iPhone); avoid macOS APIs
- Mini player should only show after leaving the song detail view
- Tests on a physical iPhone
- Wants detailed console logging with `[AudioEngine]`, `[Spotify]`, `[LibraryView]` prefixes
- Prefers commit-and-push as a single action
- Uses iOS 17+ patterns with `@Observable`
- GitHub remote is `Pirules/Epic-Downloader`; SSH key mismatch may block pushes
- Secrets in `AppConfig.swift` should not be committed with real values

---

### Previous Chat Sessions

1. **iPhone testing & AudioEngine fixes** -- How to test on iPhone, fixed "Cannot resume" audio error, added debug logging, connected LibraryView play button to PlayerViewModel
2. **iTunes preview fallback & format fix** -- Added ITunesPreviewService for missing Spotify previews, fixed AAC/M4A format detection in AudioEngine
3. **Mini player UI redesign & menu navigation** -- Redesigned mini player (circle then reverted to bar), replaced TabView with toolbar Menu, added isDetailViewActive behavior

