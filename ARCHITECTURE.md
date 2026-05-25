# Epic Downloader — Architecture

A SwiftUI iOS app for singers and performers: search for any song, hear a 30-second preview, transpose it in real time, and generate a vocals-removed backing track for practice.

## System overview

```
┌────────────────────────────────────────────────────────────────────────────┐
│  iPhone (Epic-Downloader.app)                                              │
│                                                                            │
│  ┌──────────┐  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐        │
│  │  Search  │  │ SongDetail   │  │ AudioEngine  │  │   Library    │        │
│  │   View   │→ │ ViewModel    │→ │  (singleton) │← │  (SwiftData) │        │
│  └────┬─────┘  └──────┬───────┘  └──────┬───────┘  └──────────────┘        │
│       │               │                 │                                  │
└───────┼───────────────┼─────────────────┼──────────────────────────────────┘
        │               │                 │
        ▼               ▼                 ▼
  ┌──────────┐    ┌──────────┐     ┌──────────────┐
  │ Spotify  │    │ Backend  │     │ AVFoundation │
  │   API    │    │ FastAPI  │     │  + Accelerate│
  │          │    │ (Python) │     │  (on-device) │
  └────┬─────┘    └────┬─────┘     └──────────────┘
       │ (no preview?) │
       ▼               │
  ┌──────────┐         ├──────────────┐
  │  iTunes  │         │              │
  │  Search  │         ▼              ▼
  └──────────┘    ┌──────────┐  ┌──────────┐
                  │ yt-dlp   │  │ Replicate│
                  │ + ffmpeg │  │  Demucs  │
                  │ (YouTube)│  │   (AI)   │
                  └──────────┘  └──────────┘
```

## iOS app architecture

### Pattern: MVVM with `@Observable` (iOS 17+)

- **Views** are SwiftUI structs. They own ViewModels via `@State`, not `@StateObject`.
- **ViewModels** are `@Observable` classes (`Observation` framework). Properties auto-track without `@Published`.
- **Bindings** into ViewModels use `@Bindable`. Pre-iOS 17 `ObservableObject` is never used.
- **Singletons**: only `AudioEngine.shared` and `PlayerViewModel.shared` — everything else is per-view-instance.

### Navigation

Single `NavigationStack` rooted in `ContentView`. A toolbar `Menu` switches the root between **Search** and **Library**. There is no `TabView`. A `MiniPlayerView` overlays the bottom via `.safeAreaInset` whenever `PlayerViewModel.isVisible` is true (current track exists AND user is not in song-detail view).

### Module layout

```
Epic-Downloader/
├── Core/
│   ├── AppConfig.swift              # Secrets + base URLs (do not commit real values)
│   ├── Audio/
│   │   ├── AudioEngine.swift              # Playback, transpose, seek, FFT spectrum analysis
│   │   └── BackingTrackRenderer.swift     # Offline render: bakes pitch + cut into a new .m4a
│   ├── Networking/
│   │   ├── SpotifyService.swift     # Client Credentials OAuth + search
│   │   ├── ITunesPreviewService.swift # Preview-URL fallback
│   │   ├── BackendService.swift     # POST /extract to our backend
│   │   ├── ReplicateService.swift   # Demucs vocal removal
│   │   └── APIError.swift, SpotifyModels.swift
│   └── Persistence/
│       ├── BackingTrack.swift       # SwiftData @Model
│       └── FileStorageService.swift # Documents/BackingTracks/ I/O
├── Features/
│   ├── Search/                      # SearchView + SearchViewModel
│   ├── SongDetail/                  # SongDetailView + ViewModel (orchestrates the pipeline)
│   ├── Library/
│   │   ├── LibraryView.swift              # Grid of tracks; NavigationLink → edit view
│   │   ├── LibraryViewModel.swift         # SwiftData fetch/delete
│   │   ├── BackingTrackEditView.swift     # Scrub, transpose, A/B cut, save-as-new
│   │   └── BackingTrackEditViewModel.swift
│   └── Player/                      # PlayerViewModel + MiniPlayerView
└── UI/Components/                   # AlbumArtView, WaveformView, TransposeControl, SongRowView…
```

### Concurrency model

- `URLSession.data(for:)` and `download(from:)` — all networking is async/await
- Services that hold mutable state (`SpotifyService`, `ReplicateService`, `FileStorageService`, `ITunesPreviewService`) are `actor`-isolated
- `AudioEngine` and `PlayerViewModel` are `@MainActor` singletons (so UI bindings are safe)
- The iTunes preview-URL fallback uses a `TaskGroup` with a seed/drain pattern capped at 5 concurrent requests

## User flows in detail

### 1. Search → preview

```
User types "Bohemian Rhapsody"
  → SearchView debounces 300ms
  → SearchViewModel.search()
  → SpotifyService.search(query:)
     ├─ Authenticate (Client Credentials): POST accounts.spotify.com/api/token
     ├─ GET api.spotify.com/v1/search?q=…&type=track&limit=10&market=US
     └─ For each track without preview_url:
        └─ ITunesPreviewService.fetchPreviewURL(title:artist:)
           GET itunes.apple.com/search?term=…&media=music&entity=song&limit=5
  → tracks: [SpotifyTrack] with preview_url filled where possible
  → SearchView renders SongRowView grid
```

Spotify almost never returns `preview_url` anymore (rolled back in 2024), so iTunes is the practical source for 30-second previews. The fallback runs concurrently for visible tracks.

### 2. Preview playback + transpose

```
User taps a row
  → push SongDetailView
  → SongDetailViewModel.playPreview()
  → AudioEngine.playFromURL(previewURL)
     ├─ URLSession.download(from: previewURL)
     ├─ resolveAudioExtension() inspects Content-Type / URL  (AAC/M4A vs MP3)
     ├─ move to /tmp/<uuid>.<ext>
     └─ playFile(at: tempURL)
        ├─ configureAudioSession()  (lazy, first playback only)
        ├─ AVAudioFile(forReading:) + AVAudioEngine setup
        ├─ playerNode → AVAudioUnitTimePitch → mainMixerNode
        └─ installTap on mainMixerNode (FFT)
```

**Transpose** is a real-time effect via `AVAudioUnitTimePitch.pitch`. ±12 semitones. The underlying audio file is never modified — pitch shifting happens on the way to the speaker.

**Waveform visualization** is driven by an FFT tap on `mainMixerNode`:
1. Each buffer (1024 samples) → mix to mono → Hann window
2. `vDSP_fft_zrip` real FFT (Accelerate framework)
3. Magnitudes → 50 log-spaced frequency bands (40 Hz – 16 kHz)
4. Running-max normalization + asymmetric smoothing (attack α=0.8, decay α=0.15)
5. Published as `spectrumLevels: [Float]` to `WaveformView` at ~30 fps

### 3. Backing-track pipeline (3 stages)

```
User taps "Get Backing Track" in SongDetail
  → SongDetailViewModel.runBackingTrackPipeline()  (Task<Void, Never>)
  │
  ├─ Stage 1: BackendService.extractAudio(title:artist:)
  │  → POST {{backendBaseURL}}/extract  {"title": ..., "artist": ...}
  │  → Returns {"audio_url": "https://.../files/<id>.mp3", "duration": 354}
  │
  ├─ Stage 2: ReplicateService.removeVocals(audioURL:)
  │  ├─ GET /v1/models/ryan5453/demucs  (fetch latest_version.id once, cached)
  │  ├─ POST /v1/predictions  {"version": "...", "input": {"audio": url, "stem": "vocals"}}
  │  ├─ Poll /v1/predictions/{id} every 3s, up to 6 min
  │  └─ On success: returns output.no_vocals URL
  │
  └─ Stage 3: FileStorageService.downloadAndSave(from:trackId:title:artist:)
     ├─ URLSession.download → Documents/BackingTracks/<artist> - <title>_<id>.m4a
     ├─ Returns relative path "BackingTracks/<filename>"
     └─ SongDetailViewModel.persistBackingTrack(filePath:)
        ├─ Create BackingTrack(@Model)
        ├─ Store: trackId, title, artist, album, albumArtURL, filePath, semitoneOffset, durationMs
        ├─ modelContext.insert(...)
        └─ modelContext.save()
```

Stage 3 captures the **current `semitoneOffset`** from `AudioEngine`. When `LibraryView.playTrack()` later plays the file, it calls `AudioEngine.setSemitoneOffset(track.semitoneOffset)` before `playFile(...)` — so the saved transpose is restored automatically.

The stored `BackingTrack` shows up in `LibraryView` immediately because the view uses `LibraryViewModel.fetchTracks()` on appear.

### 4. Library editor (scrub, transpose, A/B cut, save-as-new)

`LibraryView` has a segmented "Tracks" / "Edits" picker at the top. Downloaded backing tracks live under **Tracks**; transposed/cut renders live under **Edits**. The filter uses `BackingTrack.isEdit` which checks for `_edit_` in `trackId`.

Tapping a track's artwork or title (either tab) pushes `BackingTrackEditView`. It reuses `AudioEngine.shared` for live playback while exposing edit controls.

```
User taps card → NavigationLink → BackingTrackEditView
  ├─ onAppear: viewModel.loadTrack()
  │   └─ AudioEngine.playFile(at: track) (auto-plays, sets duration, pointB = duration)
  │
  ├─ Scrubber Slider — drag releases → audioEngine.seek(to: position)
  │   └─ AVAudioPlayerNode.scheduleSegment(file, startingFrame: …)
  │      AudioEngine tracks `playbackStartTimeOffset` so currentTime stays accurate
  │
  ├─ TransposeControl — applied in real time via audioEngine.setSemitoneOffset
  │
  ├─ Two A/B sliders — pointA and pointB, clamped so B > A by at least 0.5s
  │   "New duration" label shows pointB − pointA
  │
  └─ Save as New Track → viewModel.saveAsNew()
     ├─ BackingTrackRenderer.render(source:, semitones:, startTime:, endTime:, destination:)
     │   ├─ AVAudioEngine in offline manualRenderingMode
     │   ├─ Source → AVAudioUnitTimePitch (semitones × 100 cents, rate 1.0) → mainMixer
     │   ├─ scheduleSegment from frame A to frame B
     │   ├─ Render in 4096-frame chunks until manualRenderingSampleTime >= segmentLength
     │   └─ Write AAC 192 kbps .m4a to Documents/BackingTracks/
     ├─ Insert new BackingTrack record (semitoneOffset = 0 — pitch is baked in)
     │   title gets " (Edit)" appended; trackId gets _edit_<8char> suffix to keep it unique
     └─ View dismisses via `viewModel.didSave` → onChange → dismiss
```

The original track is untouched; the edit is always a new record. Editing again creates yet another record (no in-place updates).

## Backend service

Located in `backend/`. A small FastAPI app that exists for one reason: Replicate needs a **public URL** to pull audio from, and the audio comes from YouTube.

### Endpoints

| Method | Path                | Purpose                                                         |
| ------ | ------------------- | --------------------------------------------------------------- |
| POST   | `/extract`          | `{title, artist}` → searches YouTube via yt-dlp, returns MP3 URL |
| GET    | `/files/{filename}` | Serves the extracted MP3 (path-traversal protected)             |
| GET    | `/health`           | Liveness probe                                                  |
| POST   | `/cleanup`          | Removes files older than `CLEANUP_AGE_SECONDS`                  |

### Why each dependency

| Component                        | Role                                                                                          |
| -------------------------------- | --------------------------------------------------------------------------------------------- |
| **FastAPI** + **uvicorn**        | HTTP server, JSON validation, async                                                           |
| **yt-dlp** (`[default]` extras)  | Searches YouTube + downloads best audio. The `[default]` extras pull in `yt-dlp-ejs`          |
| **yt-dlp-ejs**                   | Hosts the JavaScript scripts that decode YouTube's signature challenges                       |
| **Deno**                         | JS runtime used by `yt-dlp-ejs`. yt-dlp-ejs explicitly does **not** detect nvm-installed Node |
| **bgutil-ytdlp-pot-provider**    | Supplies PO tokens needed by accounts in YouTube's SSAP experiment                            |
| **Chrome cookies via Keychain** | Bypasses YouTube's bot detection. Triggered by `cookiesfrombrowser=("chrome",)` in `main.py` |
| **ffmpeg**                       | Re-encodes whatever yt-dlp downloaded into 192 kbps MP3                                       |

### Backend environment variables

| Variable               | Default                   | Purpose                                              |
| ---------------------- | ------------------------- | ---------------------------------------------------- |
| `BASE_URL`             | `http://localhost:8000`   | Prefix for the `audio_url` in `/extract` responses   |
| `MAX_DURATION_SECONDS` | `600`                     | Rejects videos longer than 10 min                    |
| `CLEANUP_AGE_SECONDS`  | `900`                     | Auto-delete temp files older than 15 min             |
| `COOKIES_FROM_BROWSER` | `chrome`                  | Pass through to yt-dlp `cookiesfrombrowser`          |
| `COOKIES_FILE`         | `backend/cookies.txt`     | Fallback for cookies if browser cookies are disabled |

Set `BASE_URL` to your ngrok URL when running locally — otherwise Replicate gets `localhost:8000` and can't reach the audio.

## External services

### Spotify Web API (search)

- **Auth**: Client Credentials Flow (server-to-server, no user login)
- **POST** `accounts.spotify.com/api/token` with HTTP Basic auth `clientID:clientSecret`
- Token cached in `SpotifyService` actor; refreshed 60s before expiry
- **GET** `api.spotify.com/v1/search` — `limit` must be 1–50, `market` is required
- Returns track ID, name, artists, album, album art, duration, `preview_url` (almost always null)

### iTunes Search API (preview fallback)

- No auth needed
- **GET** `itunes.apple.com/search?term=<title artist>&media=music&entity=song&limit=5`
- Returns `previewUrl` (a 30-second AAC clip in `.m4a`)
- `AudioEngine.resolveAudioExtension()` inspects `Content-Type` and URL to save with the correct extension (saving AAC as `.mp3` causes playback error 1685348671)

### YouTube via yt-dlp (audio source)

- Search prefix: `ytsearch1:<artist> - <title> official audio`
- Affected by YouTube's **SSAP (Server-Side Ads) experiment** — without the bgutil PO token provider, format URLs are withheld and only storyboard images are returned
- See `SESSION_NOTES.md` for the full troubleshooting history

### Replicate (vocal removal)

- **Model**: `ryan5453/demucs` (Facebook Research's Demucs hybrid transformer source separator)
- **Auth**: `Authorization: Bearer r8_…`
- Workflow: create prediction → poll until `status: succeeded` or `failed`
- **Version resolution**: `ReplicateService` fetches `latest_version.id` from `/v1/models/{owner}/{name}` and caches it — avoids hardcoding a hash that rots
- **Input**: `{"audio": url, "stem": "vocals"}` — `stem: "vocals"` causes Demucs to output both `vocals` and `no_vocals` URLs in its response
- We use `output.no_vocals`; fall back to `output.other`
- Cost: ~$0.005 per 3-minute song on Replicate's pricing

## Persistence

### SwiftData model

`BackingTrack` (`Core/Persistence/BackingTrack.swift`):

| Field               | Type    | Notes                                                       |
| ------------------- | ------- | ----------------------------------------------------------- |
| `trackId`           | String  | Original Spotify track ID                                   |
| `title`             | String  |                                                             |
| `artistName`        | String  |                                                             |
| `albumName`         | String  |                                                             |
| `albumArtURLString` | String? | Spotify CDN URL                                             |
| `filePath`          | String  | Path relative to Documents (e.g. `BackingTracks/foo.m4a`)   |
| `semitoneOffset`    | Int     | Restored on playback from library                           |
| `createdAt`         | Date    | For sorting                                                 |
| `durationMs`        | Int     | From Spotify metadata                                       |

### Container

Configured in `Epic_DownloaderApp.swift`:
```swift
WindowGroup { ContentView() }
    .modelContainer(for: BackingTrack.self)
```

### File storage

Audio files live in `Documents/BackingTracks/<sanitized name>_<trackId8>.m4a`. The `BackingTrack.filePath` is relative — joined with `Documents/` at read time. This keeps the database portable when iOS sandbox paths change between launches.

## Configuration

`Epic-Downloader/Core/AppConfig.swift` — single source of truth:

```swift
nonisolated enum AppConfig {
    static let spotifyClientID = "…"        // Spotify dashboard
    static let spotifyClientSecret = "…"    // Spotify dashboard
    static let replicateAPIToken = "r8_…"   // replicate.com/account/api-tokens
    static let backendBaseURL = "https://….ngrok-free.dev"  // your ngrok URL
    static let demucsModelVersion = "ryan5453/demucs"        // model identifier (latest version fetched at runtime)
}
```

**Do not commit real secrets.** A future improvement: load these from environment / Info.plist instead of hardcoding.

## Local dev topology

```
   ┌────────────────────┐         ┌────────────────────┐
   │  iPhone (LAN/cell) │         │  Replicate (cloud) │
   └─────────┬──────────┘         └─────────┬──────────┘
             │                              │
             │  HTTPS to ngrok              │  HTTPS pulls /files/...
             │                              │
             ▼                              ▼
        ┌────────────────────────────────────────┐
        │  ngrok ─→ http://localhost:8000        │
        └──────────────────┬─────────────────────┘
                           │
                           ▼
        ┌──────────────────────────────────────────┐
        │  uvicorn (FastAPI) on Mac, port 8000     │
        │  - yt-dlp + Deno + bgutil + ffmpeg       │
        │  - reads cookies from Chrome via Keychain │
        └──────────────────────────────────────────┘
```

**Three terminals needed to bring everything up** — see `RUNNING.md` for the step-by-step commands and `SESSION_NOTES.md` for the bring-up history.

The iPhone uses ngrok's HTTPS URL for two reasons:
1. iOS App Transport Security blocks plain HTTP — HTTPS is free with ngrok
2. The same URL is what Replicate uses to fetch the audio, so we don't need a separate "public-vs-local" branching in `AppConfig`

For production, the backend would be deployed (Fly.io, Render, Railway, Cloud Run) and ngrok would be replaced with that domain.

## Key gotchas (for future maintenance)

These are non-obvious decisions or footguns. See `SESSION_NOTES.md` for the troubleshooting history.

- **`AVAudioEngine` is rebuilt per playback**, not reused — format changes between files would otherwise crash
- **`AVAudioSession` is configured lazily** on first playback (not at app launch) to avoid a blocking main-thread call during boot
- **iTunes previews are AAC in `.m4a`**, not MP3 — file extension must match the actual codec
- **`matchedGeometryEffect` is intentionally absent** between SongRow and SongDetail — conflicts with `NavigationStack` push transitions
- **`AudioEngine.playFile(at:)` reads `semitoneOffset` before starting the engine** — so callers set the offset *before* calling play, not after
- **Replicate version hashes rot**; the code now fetches `latest_version.id` dynamically and caches it for the session
- **YouTube SSAP experiment** blocks format URLs at the account level — without `bgutil-ytdlp-pot-provider` and Deno, downloads return only storyboards
- **Edited tracks have `semitoneOffset = 0` even when transposed** — the pitch is baked into the rendered file. Library playback would otherwise apply the offset *on top of* an already-pitched file
- **`AudioEngine.seek(to:)` uses `scheduleSegment`** (not `scheduleFile`) — after seeking, `playerNode.playerTime.sampleTime` resets to 0, so `updateProgress` adds `playbackStartTimeOffset` to get the true file position
- **`NavigationLink` wraps only artwork + title** on library cards, not the whole card — wrapping the full card would intercept taps on the play/share/delete buttons
- **`AVAudioPlayerNode` completion handlers fire on `stop()`, not just on natural end.** Without an invalidation mechanism, calling `playerNode.stop()` to seek would trigger the original `scheduleFile`'s completion handler — running `handlePlaybackFinished` and corrupting the UI (button flips to paused, currentTime jumps to duration) while audio actually keeps playing from the new segment. Fixed via `scheduleGeneration: UInt64` bumped on every schedule/seek/stop. Completion handlers capture the generation at scheduling time and no-op when it no longer matches
- **Edits live in their own library tab.** `LibraryView` has a segmented `Picker` ("Tracks" / "Edits") that filters on `BackingTrack.isEdit` — a computed property that checks for `_edit_` in `trackId`. No schema migration was needed because the renderer already encoded edits with that suffix
