# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build & Run

**iOS App:** Open `Epic-Downloader.xcodeproj` in Xcode. Build and run on a physical iPhone (iOS 17+). The simulator works for UI iteration but audio playback should be validated on device.

**Python Backend:** see [`RUNNING.md`](RUNNING.md) for the full three-terminal runbook (ngrok + uvicorn with `BASE_URL` + Xcode). Minimum commands:

```bash
cd backend
source .venv/bin/activate
BASE_URL=https://YOUR-NGROK-URL.ngrok-free.dev uvicorn main:app --host 0.0.0.0 --port 8000
```

The full backing track pipeline (iOS → backend → Replicate → vocal removal) only works when the backend has a **public URL** — Replicate must be able to reach the audio file over the internet. `BASE_URL` is what gets stamped into the `/extract` response so Replicate can fetch it.

## Architecture

**Pattern:** MVVM with `@Observable` (iOS 17+). ViewModels are `@Observable` classes instantiated as `@State` in their root view, except two singletons: `AudioEngine.shared` and `PlayerViewModel.shared`.

**Navigation:** Single `NavigationStack` in `ContentView` with a toolbar `Menu` for switching between Search and Library views. No `TabView`. `MiniPlayerView` overlays the bottom via `.safeAreaInset`.

**State management rules:**
- Use `@Observable` class + `@State private var vm = ViewModel()` for feature ViewModels
- Use `@Bindable` to create bindings into `@Observable` properties
- Never use `ObservableObject` / `@StateObject` / `@ObservedObject` — those are pre-iOS 17

## Key Data Flows

**Search → Preview:**
1. `SearchViewModel` debounces input 300ms, calls `SpotifyService` (Client Credentials OAuth)
2. Spotify `preview_url` is almost always `null` — `ITunesPreviewService` fills the gap via a concurrent `TaskGroup`
3. `AudioEngine` plays 30s previews using `AVAudioEngine + AVAudioPlayerNode`

**Backing Track Pipeline (3 stages in `SongDetailViewModel`):**
1. `BackendService.extractAudio()` → Python backend uses yt-dlp to find and extract YouTube audio as MP3
2. `ReplicateService.removeVocals()` → Demucs AI model on Replicate strips vocals; polls until complete
3. `FileStorageService.downloadAndSave()` → downloads instrumental to `Documents/BackingTracks/`; persists as `BackingTrack` SwiftData model

**Library Editor (`BackingTrackEditView`):** Tap a track's artwork/title in the library to open the editor — scrubber, transpose, A/B cut. Save renders offline via `BackingTrackRenderer` (AVAudioEngine in manualRenderingMode + AVAudioUnitTimePitch), bakes the pitch into a new AAC m4a, and inserts a separate `BackingTrack` record. Original is untouched.

**Mini Player visibility:** `PlayerViewModel.isDetailViewActive` is set `true` on `SongDetailView.onAppear` and `false` on `onDisappear`. `MiniPlayerView` only renders when `PlayerViewModel.isVisible` is true, which requires both a current track AND `!isDetailViewActive`. Audio does NOT stop when leaving detail view — the mini player continues playback.

## Critical Technical Gotchas

- **iTunes previews are AAC/M4A, not MP3.** `AudioEngine.resolveAudioExtension()` inspects the HTTP `Content-Type` header and URL to determine the correct file extension before saving. Saving AAC as `.mp3` causes error `1685348671` on playback.
- **`AVAudioEngine` must be rebuilt per playback session.** Re-using an engine instance across format changes causes format mismatch crashes. `AudioEngine` tears down and rebuilds on every `play()` call.
- **`matchedGeometryEffect` is intentionally absent** from the song detail navigation. It conflicts with `NavigationStack` push transitions and was replaced with a spring scale-in animation.
- **Spotify `limit` must be 1–50** and `market` must be set (e.g. `US`) to avoid 400 errors.

## Logging

All console logs use module-prefixed format: `[AudioEngine]`, `[Spotify]`, `[LibraryView]`, `[Backend]`, etc. Maintain this convention in any new code.

## Secrets

`AppConfig.swift` contains `SPOTIFY_CLIENT_ID`, `SPOTIFY_CLIENT_SECRET`, and `REPLICATE_API_TOKEN`. Never commit real values. Keep placeholders or use environment injection when modifying this file.

## Backend Environment Variables

| Variable | Default | Description |
|---|---|---|
| `BASE_URL` | `http://localhost:8000` | Public URL of the server (required for Replicate to fetch audio) |
| `MAX_DURATION_SECONDS` | `600` | Rejects videos longer than 10 min |
| `CLEANUP_AGE_SECONDS` | `900` | Auto-deletes temp files older than 15 min |
