# Session Notes — First Big Draft

Captures what was done across the bring-up session so the next session can resume cold.

## Library editor + Edits tab + scrub-race fix (most recent)

### Editor
`BackingTrackEditView` — tap any library track's artwork/title to open. Lets the user scrub, transpose, set A/B cut points, and save as a new track.

- `AudioEngine.swift`: added `seek(to:)` + `playbackStartTimeOffset` tracking
- `Core/Audio/BackingTrackRenderer.swift` (new): offline `AVAudioEngine` render through `AVAudioUnitTimePitch`, writes AAC m4a 192 kbps
- `Features/Library/BackingTrackEditViewModel.swift` (new): live audio proxies, A/B clamping, `saveAsNew` → renders + inserts new `BackingTrack`
- `Features/Library/BackingTrackEditView.swift` (new): scrubber, big play button, `TransposeControl`, two A/B sliders with "new duration" readout, save button (disabled until changes are made)
- `LibraryView.swift`: `NavigationLink(value: track)` around art+title; `navigationDestination(for: BackingTrack.self)`; action buttons (play/share/delete) stay outside the link
- Pitch is **baked into the rendered file**, so the new record's `semitoneOffset = 0`. Title gets ` (Edit)` appended; `trackId` gets `_edit_<8char>` suffix

### Scrub-race fix
First scrub attempt revealed a race: dragging the scrubber, releasing, then seeing **the playhead jump to the end and the play button flip to "paused" while audio kept playing**. Root cause: `AVAudioPlayerNode` completion handlers fire on `stop()`, not just on natural finish. The original `scheduleFile`'s completion handler from `playFile()` ran after `seek()`'s internal `playerNode.stop()`, invoking `handlePlaybackFinished()` and corrupting UI state. Fixed with a `scheduleGeneration: UInt64` counter — bumped on every schedule/seek/stop. Completion handlers capture the generation and no-op if it's been bumped since.

### Edits tab
`LibraryView` now has a segmented picker ("Tracks" / "Edits") at the top. Filter uses `BackingTrack.isEdit` (a computed property checking for `_edit_` in `trackId`). Empty-state copy adapts to the tab. No SwiftData schema migration needed — the existing trackId convention already distinguishes edits.

Build verified — `xcodebuild ... BUILD SUCCEEDED`.

## Earlier this session: audio-reactive waveform + backend bring-up

## What was implemented earlier

### Audio-reactive waveform visualization
Replaced the synthetic sine-wave `WaveformView` with a real FFT-driven spectrum that follows the audio playing in `AudioEngine`.

- `Core/Audio/AudioEngine.swift`
  - `import Accelerate`
  - Installs a tap on `engine.mainMixerNode` whenever the engine starts (`setupAndStartEngine`), removes it on `stop()`
  - Per buffer: mono mix → Hann window → `vDSP_fft_zrip` → `vDSP_zvabs` → log-spaced 50 frequency bands (40 Hz – 16 kHz) via `computeFrequencyBands`
  - Running-max normalization + asymmetric smoothing (attack α=0.8, decay α=0.15) → publishes `spectrumLevels: [Float]` on the main thread at ~30 fps
  - FFT setup created once in `init()`, destroyed in `deinit`
  - `spectrumLevels` zeroed on stop/finish so the bars settle when nothing is playing
- `UI/Components/WaveformView.swift`
  - Now accepts `levels: [Float]` parameter
  - When `isPlaying && !levels.isEmpty`, bar height = `max(minH, height * levels[index])`
  - When idle, falls back to the static sine silhouette
  - `.animation(.easeOut(duration: 0.08), value: barH)` per bar — smooths the 30 fps stream into ~60 fps motion
- `Features/SongDetail/SongDetailViewModel.swift`: added `var spectrumLevels: [Float] { audioEngine.spectrumLevels }`
- `Features/SongDetail/SongDetailView.swift`: passes `levels: viewModel.spectrumLevels` to `WaveformView`
- Build verified with `xcodebuild ... CODE_SIGNING_ALLOWED=NO build` — **BUILD SUCCEEDED** on iOS 26.4 SDK

### Backend (Python FastAPI) — got it running for the first time
The backend was scaffolded but had never actually been brought up. Setup required several non-obvious pieces because YouTube's anti-bot/SSAP experiment had broken stock yt-dlp.

**System deps installed (Homebrew):**
- `ffmpeg` — required by yt-dlp's `FFmpegExtractAudio` postprocessor
- `deno` — yt-dlp-ejs only recognizes Deno / Bun / QuickJS as JS runtimes. **Node.js from nvm is detected as "unavailable"** by yt-dlp-ejs v0.8.0 — installing Deno was the fix
- `ngrok` — for exposing the local server to Replicate

**Python deps in `backend/requirements.txt`:**
```
fastapi==0.115.0
uvicorn[standard]==0.30.0
yt-dlp[default]>=2026.3.17           # [default] pulls in yt-dlp-ejs for signature solving
bgutil-ytdlp-pot-provider>=1.3.1     # PO token provider for SSAP-affected accounts
python-multipart==0.0.9
boto3==1.35.0
```

**Changes to `backend/main.py`:**
- Added `COOKIES_FROM_BROWSER` env var (defaults to `"chrome"`) → `cookiesfrombrowser=("chrome",)` in `ydl_opts`
- Added optional `COOKIES_FILE` env var → `cookiefile` (fallback when no browser cookies)
- `quiet: False` so the verbose yt-dlp output goes to the uvicorn log (useful for debugging)
- Removed `format: "bestaudio/best"` — letting yt-dlp pick the default works better
- **No `extractor_args` / `player_client` override needed** once Deno + bgutil are installed; the default `web_creator`/`tv` clients work

### Other files touched
- `.gitignore` created with `backend/.venv/`, `backend/cookies.txt`, Xcode derived data
- `Epic-Downloader/Core/AppConfig.swift`: `backendBaseURL` set to `"http://10.3.240.236:8000"` (the Mac's WiFi IP at time of writing — **will change** when you move networks)

## Critical gotchas discovered (don't repeat the troubleshooting)

1. **YouTube SSAP experiment blocks format URLs at the account level.** Symptom: `--list-formats` shows only storyboard images (`sb0…sb3`). Verbose yt-dlp will log `Your account may have the SSAP (server-side ads) experiment`. Fix is the `bgutil-ytdlp-pot-provider` package + Deno.
2. **`yt-dlp-ejs` does not detect nvm-installed Node.js.** Even with `node` in PATH, debug shows `JS runtimes: none`. Use Deno (`brew install deno`) — it Just Works.
3. **macOS keychain prompt on first Chrome cookie read.** First yt-dlp run with `cookiesfrombrowser=chrome` triggers a Keychain auth dialog; clicking "Always Allow" prevents future prompts. Without this, you get `cannot decrypt v10 cookies: no key found`.
4. **Cookie-from-browser flags skip clients silently.** With cookies, the `android` and `ios` player clients are skipped because they don't support cookies. This was a red herring during debugging.
5. **The bgutil HTTP server is optional once the package is installed.** Even with the warning "Error reaching GET http://127.0.0.1:4416/ping" in logs, downloads still succeed using the PO tokens the package generates locally — the HTTP fallback only triggers when the local generator fails.
6. **`localhost` in the returned `audio_url` won't work for Replicate.** Replicate fetches the audio URL from its own servers; it cannot reach `localhost:8000` or the Mac's LAN IP. Use ngrok and set `BASE_URL=https://....ngrok-free.app` when starting uvicorn.
7. **iPhone can't reach `localhost`** — it resolves to the iPhone itself. For physical-device testing, point `AppConfig.backendBaseURL` at the Mac's WiFi IP and start uvicorn with `--host 0.0.0.0`.
8. **iOS ATS blocks HTTP by default.** Must add `App Transport Security Settings → Allow Arbitrary Loads = YES` in Xcode's target → Info tab. Project uses `GENERATE_INFOPLIST_FILE = YES` so there's no Info.plist to edit directly — must use the Xcode Info tab.

## Current state — what works, what's pending

**Working end-to-end:**
- App → backend `POST /extract` over LAN → yt-dlp downloads from YouTube → MP3 served at `/files/<id>.mp3` ✓
- Backend `/extract` works via direct `curl` test ✓
- App builds cleanly on iOS 26.4 SDK ✓

**Untested:**
- **Replicate vocal removal stage** of the pipeline. We had ngrok set up and the backend pointed at it (`BASE_URL=https://...ngrok-free.app`), but never confirmed Replicate successfully pulled the file and returned an instrumental. The 422 the user saw last time was Replicate rejecting the localhost URL — would be the next thing to verify.
- **Library + SwiftData persistence of completed backing tracks**. Likely works (code is in place) but hasn't been exercised since Replicate hasn't completed.

**Things that will rot:**
- `AppConfig.backendBaseURL` is hardcoded to a LAN IP (`10.3.240.236`) — will need updating when the Mac's IP changes
- The ngrok URL changes on every ngrok session unless paying for a reserved domain

## Resume checklist

To pick up testing where we stopped:

```bash
# 1. Check current Mac WiFi IP — update AppConfig.swift if different
ipconfig getifaddr en0

# 2. Start ngrok in its own terminal
ngrok http 8000
# Copy the https://....ngrok-free.app URL

# 3. Start backend with that URL as BASE_URL
cd "/Users/luisangelalbaalfaro/Desktop/XCODE TEST/Epic-Downloader/backend"
source .venv/bin/activate
BASE_URL=https://YOUR-NGROK-URL.ngrok-free.app uvicorn main:app --host 0.0.0.0 --port 8000

# 4. Sanity-test the full chain with curl (extracts via backend, returns ngrok URL):
curl -s -X POST http://localhost:8000/extract -H "Content-Type: application/json" \
  -d '{"title":"Blinding Lights","artist":"The Weeknd"}' | python3 -m json.tool
# audio_url should be https://....ngrok-free.app/files/...mp3 — verify you can hit it from a browser

# 5. Build & run the app on a physical iPhone (same WiFi as Mac)
#    Tap "Get Backing Track" — watch the server log for the /extract POST
#    and the Replicate webhook for the vocal-removal job
```

If the ngrok URL is reachable but Replicate still 422s, check `Core/Networking/ReplicateService.swift` for the request body Replicate is receiving — the model version pin (`demucsVersion`) may have drifted.

## Project map (quick reference)

- `Epic-Downloader/Core/Audio/AudioEngine.swift` — playback + FFT spectrum analysis
- `Epic-Downloader/Core/Networking/SpotifyService.swift` — search via Client Credentials OAuth
- `Epic-Downloader/Core/Networking/ITunesPreviewService.swift` — fills missing preview URLs (Spotify rarely returns them)
- `Epic-Downloader/Core/Networking/BackendService.swift` — POSTs to `/extract` on our backend
- `Epic-Downloader/Core/Networking/ReplicateService.swift` — calls Replicate's Demucs model
- `Epic-Downloader/Features/SongDetail/SongDetailViewModel.swift` — orchestrates the 3-stage backing-track pipeline
- `backend/main.py` — FastAPI with `/extract`, `/files/<name>`, `/health`, `/cleanup`
- `CLAUDE.md` — high-level architecture; this file = session-specific deltas + gotchas
