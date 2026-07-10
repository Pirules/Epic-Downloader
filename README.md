# Epic Downloader

An iOS app for singers and performers: search for any song, hear a 30-second preview, transpose it in real time, and generate a vocals-removed **backing track** for practice — all from your iPhone.

Built with **SwiftUI + MVVM (iOS 17+ `@Observable`)** on the front end and a lightweight **FastAPI** backend that bridges YouTube audio extraction with an AI vocal-removal model on Replicate.

> **Note:** This is a portfolio project. It integrates several third-party services (Spotify, iTunes, YouTube via yt-dlp, Replicate) and requires your own API credentials to run end-to-end. See [Configuration](#configuration).

---

## Table of contents

- [What it does](#what-it-does)
- [Screens & features](#screens--features)
- [How it works](#how-it-works)
- [Tech stack](#tech-stack)
- [Project structure](#project-structure)
- [Getting started](#getting-started)
- [Configuration](#configuration)
- [Running the full pipeline](#running-the-full-pipeline)
- [Key technical decisions](#key-technical-decisions)
- [Documentation](#documentation)
- [License](#license)

---

## What it does

1. **Search** any song using the Spotify catalog.
2. **Preview** a 30-second clip (sourced from iTunes, since Spotify preview URLs are almost always `null`).
3. **Transpose** the preview up or down ±12 semitones in real time, with a live FFT waveform visualization.
4. **Generate a backing track** — the app extracts the full song's audio from YouTube (via the backend), then runs it through Facebook's Demucs AI model on Replicate to strip the vocals.
5. **Save to a library** backed by SwiftData, with the transpose offset preserved.
6. **Edit saved tracks** in a dedicated editor: scrub, transpose, set A/B cut points, and render a brand-new file with the pitch baked in.

---

## Screens & features

| Feature | Description |
| --- | --- |
| **Search** | Debounced (300ms) Spotify search with concurrent iTunes preview-URL fallback. Shows a "No Preview" badge when unavailable. |
| **Song Detail** | 30s preview playback, real-time transpose slider, live FFT spectrum waveform, and the 3-stage backing-track pipeline with progress. |
| **Library** | SwiftData-backed grid of downloaded tracks, split into "Tracks" and "Edits" tabs. Restores saved transpose on playback. |
| **Track Editor** | Scrubber, transpose control, A/B cut sliders, and offline "Save as New" render (AAC m4a). Originals are never modified. |
| **Mini Player** | A floating player that appears when a track is playing and you're not in the detail view. Playback continues across navigation. |

---

## How it works

```mermaid
flowchart TD
    subgraph iPhone [iPhone - Epic-Downloader.app]
        Search[Search View]
        Detail[SongDetail ViewModel]
        Audio[AudioEngine - singleton]
        Library[Library - SwiftData]
        Search --> Detail
        Detail --> Audio
        Library --> Audio
    end

    Spotify[Spotify API]
    iTunes[iTunes Search API]
    Backend[Backend - FastAPI]
    ytdlp[yt-dlp plus ffmpeg - YouTube]
    Replicate[Replicate - Demucs AI]
    AV[AVFoundation plus Accelerate - on-device]

    Search --> Spotify
    Spotify -->|no preview| iTunes
    Detail --> Backend
    Backend --> ytdlp
    Detail --> Replicate
    Audio --> AV
```

### The backing-track pipeline (3 stages)

```mermaid
sequenceDiagram
    participant App as iOS App
    participant BE as Backend (FastAPI)
    participant YT as YouTube (yt-dlp)
    participant RP as Replicate (Demucs)

    App->>BE: POST /extract {title, artist}
    BE->>YT: ytsearch1 + download best audio
    YT-->>BE: audio stream
    BE-->>App: {audio_url: https://.../files/id.mp3}
    App->>RP: POST /predictions {audio, stem: vocals}
    RP->>BE: GET /files/id.mp3
    BE-->>RP: MP3 bytes
    RP-->>App: {no_vocals: url} (polled until done)
    App->>App: Download + save as BackingTrack (SwiftData)
```

The backend exists for one reason: **Replicate needs a public URL** to fetch the audio from. Locally, that public URL is provided by an ngrok tunnel; in production it would be a deployed backend (Railway, Render, Fly.io, etc.).

---

## Tech stack

**iOS app**
- SwiftUI + MVVM with the `@Observable` macro (iOS 17+ Observation framework — no `ObservableObject`)
- `AVFoundation` (`AVAudioEngine` + `AVAudioUnitTimePitch`) for playback and real-time transpose
- `Accelerate` (`vDSP` FFT) for the live waveform spectrum
- `SwiftData` for persistence
- Single `NavigationStack` with a toolbar `Menu` (no `TabView`)

**Backend**
- FastAPI + uvicorn (single-file server, ~160 lines)
- yt-dlp + ffmpeg for YouTube audio extraction
- Deno + bgutil-ytdlp-pot-provider to work around YouTube's bot detection / SSAP experiment

**External services**
- Spotify Web API (Client Credentials flow) — song search
- iTunes Search API — 30-second preview fallback
- Replicate (`ryan5453/demucs`) — AI vocal removal

---

## Project structure

```
Epic-Downloader/
├── Epic-Downloader/              # iOS app (SwiftUI)
│   ├── Core/
│   │   ├── AppConfig.swift        # Secrets + base URLs (placeholders in git)
│   │   ├── Audio/                 # AudioEngine, BackingTrackRenderer, TransposeService
│   │   ├── Networking/            # Spotify, iTunes, Backend, Replicate services
│   │   └── Persistence/           # BackingTrack (@Model) + FileStorageService
│   ├── Features/
│   │   ├── Search/                # SearchView + SearchViewModel
│   │   ├── SongDetail/            # Orchestrates the backing-track pipeline
│   │   ├── Library/               # Grid + editor (scrub, transpose, A/B cut)
│   │   └── Player/                # PlayerViewModel + MiniPlayerView
│   └── UI/Components/             # AlbumArtView, WaveformView, TransposeControl, …
├── backend/                       # FastAPI + yt-dlp server
│   ├── main.py
│   ├── requirements.txt
│   └── Dockerfile
├── ARCHITECTURE.md                # Deep-dive on data flows and design
├── RUNNING.md                     # Three-terminal local runbook
└── README.md                      # You are here
```

---

## Getting started

### Requirements

- Xcode 16+ with an iOS 17+ target (project deployment target is iOS 26.4)
- A physical iPhone is recommended for audio validation; the Simulator works for UI iteration
- Python 3.11+ and ffmpeg for the backend

### Run the iOS app (search + preview only)

1. Open `Epic-Downloader.xcodeproj` in Xcode.
2. Add your Spotify credentials to `Epic-Downloader/Core/AppConfig.swift` (see [Configuration](#configuration)).
3. Build & run (⌘R). Search and 30-second previews work immediately — no backend required.

The **backing-track download** feature additionally requires the backend and a Replicate token. See [Running the full pipeline](#running-the-full-pipeline).

---

## Configuration

All secrets live in `Epic-Downloader/Core/AppConfig.swift`. The committed version uses **placeholders** — replace them with your own values locally:

```swift
nonisolated enum AppConfig {
    static let spotifyClientID = "YOUR_SPOTIFY_CLIENT_ID"       // developer.spotify.com/dashboard
    static let spotifyClientSecret = "YOUR_SPOTIFY_CLIENT_SECRET"
    static let replicateAPIToken = "YOUR_REPLICATE_API_TOKEN"   // replicate.com/account/api-tokens
    static let backendBaseURL = "http://localhost:8000"         // your ngrok/deployed URL
    static let demucsModelVersion = "ryan5453/demucs"
}
```

> **Do not commit real secrets.** Keep the placeholders in git and only fill in real values on your machine.

| Credential | Where to get it | Needed for |
| --- | --- | --- |
| Spotify Client ID / Secret | [developer.spotify.com/dashboard](https://developer.spotify.com/dashboard) | Search |
| Replicate API Token | [replicate.com/account/api-tokens](https://replicate.com/account/api-tokens) | Vocal removal |
| Backend Base URL | ngrok (local) or your deployment | Backing-track download |

---

## Running the full pipeline

The full backing-track pipeline (iOS → backend → Replicate → vocal removal) requires the backend to have a **public URL** so Replicate can fetch the audio. Locally this means three terminals plus Xcode:

```bash
# Terminal 1 — public tunnel
ngrok http 8000

# Terminal 2 — backend (use the ngrok HTTPS URL from Terminal 1)
cd backend
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
BASE_URL=https://YOUR-NGROK-URL.ngrok-free.dev uvicorn main:app --host 0.0.0.0 --port 8000

# Terminal 3 (optional) — smoke test
curl -X POST https://YOUR-NGROK-URL.ngrok-free.dev/extract \
  -H "Content-Type: application/json" \
  -d '{"title":"Bohemian Rhapsody","artist":"Queen"}'
```

Then set `backendBaseURL` in `AppConfig.swift` to the ngrok URL and run the app in Xcode.

See [`RUNNING.md`](RUNNING.md) for the full step-by-step runbook (including the Chrome-cookies Keychain prompt) and [`backend/README.md`](backend/README.md) for deployment options.

---

## Key technical decisions

- **`@Observable` over `ObservableObject`.** ViewModels are `@Observable` classes held as `@State`, using the iOS 17+ Observation framework. Only `AudioEngine` and `PlayerViewModel` are singletons.
- **iTunes for previews.** Spotify rolled back `preview_url` in 2024, so an `ITunesPreviewService` fills the gap via a concurrent `TaskGroup` capped at 5 requests.
- **`AVAudioEngine` is rebuilt per playback.** Reusing an engine across format changes causes crashes, so it's torn down and rebuilt on every `play()`.
- **Transpose is a real-time effect.** `AVAudioUnitTimePitch` shifts pitch on the way to the speaker; the source file is never modified — except when "Save as New" bakes it into a fresh AAC render offline.
- **Correct audio file extensions.** iTunes previews are AAC/M4A (not MP3); `AudioEngine.resolveAudioExtension()` inspects the `Content-Type` header to avoid playback error `1685348671`.
- **Replicate version hashes are fetched at runtime** (`latest_version.id`) and cached, so a rotated model hash never breaks the build.
- **Seek uses `scheduleSegment` with a generation counter** so stale completion handlers don't corrupt the UI after seeking.

For the full rationale and troubleshooting history, see [`ARCHITECTURE.md`](ARCHITECTURE.md).

---

## Documentation

| Doc | Contents |
| --- | --- |
| [`ARCHITECTURE.md`](ARCHITECTURE.md) | System overview, data flows, concurrency model, persistence, and gotchas |
| [`RUNNING.md`](RUNNING.md) | Three-terminal local runbook and common errors |
| [`backend/README.md`](backend/README.md) | Backend setup, API reference, and deployment (Railway / Render / Fly.io) |

---

## License

Released under the [MIT License](LICENSE). © 2026 Luis Angel Alba Alfaro.
