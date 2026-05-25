# Running locally

A short runbook to get the iPhone app talking to a local backend with the Replicate vocal-removal step working. Assumes one-time setup is already done (see end of file).

## Every session — three terminals + Xcode

### Terminal 1 — ngrok tunnel

```bash
ngrok http 8000
```

Look for the line:
```
Forwarding   https://something-something.ngrok-free.dev -> http://localhost:8000
```

Copy that HTTPS URL. The subdomain is fresh each session unless you have a paid ngrok plan.

### Terminal 2 — backend (FastAPI + yt-dlp)

```bash
cd "/Users/luisangelalbaalfaro/Desktop/XCODE TEST/Epic-Downloader/backend"
source .venv/bin/activate
BASE_URL=https://YOUR-NGROK-URL.ngrok-free.dev uvicorn main:app --host 0.0.0.0 --port 8000
```

Replace `YOUR-NGROK-URL` with the subdomain from Terminal 1.

Why each flag matters:
- `BASE_URL=…` — the backend stamps this into the `audio_url` it returns from `/extract`. Replicate then pulls audio from that URL, so it must be publicly reachable.
- `--host 0.0.0.0` — listens on all interfaces (otherwise only `localhost`, which excludes the iPhone if you ever want LAN access instead of ngrok).
- `--port 8000` — must match the port you gave ngrok.

The first time this runs in a fresh shell, macOS will pop a **Keychain prompt** asking for permission to read Chrome cookies. Click **Always Allow** — yt-dlp needs YouTube cookies to bypass bot detection.

### Update `AppConfig.swift` in Xcode

Open `Epic-Downloader/Core/AppConfig.swift` and paste the ngrok URL:

```swift
static let backendBaseURL = "https://YOUR-NGROK-URL.ngrok-free.dev"
```

Don't commit this — the placeholder is intentional in `main`.

### Xcode — build & run

⌘R. Simulator or physical device both work. If running on a physical iPhone, it doesn't need to be on the same WiFi anymore — ngrok handles that.

### Terminal 3 (optional) — health check / debugging

```bash
# Liveness
curl https://YOUR-NGROK-URL.ngrok-free.dev/health

# Run the same extract call the app would make
curl -sS -X POST https://YOUR-NGROK-URL.ngrok-free.dev/extract \
  -H "Content-Type: application/json" \
  -d '{"title":"Bohemian Rhapsody","artist":"Queen"}' | python3 -m json.tool

# Confirm Replicate can reach the returned file
curl -I "<audio_url from previous response>"
```

The `/extract` call takes ~10-30s and runs yt-dlp visibly in Terminal 2's log.

## Shutting down

```bash
# In each terminal: Ctrl-C

# Belt-and-braces in case uvicorn went rogue:
pkill -f "uvicorn main:app"
```

## Common errors

| Symptom | Fix |
|---|---|
| Replicate `422 Invalid version` | `ReplicateService` should auto-fetch the latest hash. Confirm `ryan5453/demucs` still exists at replicate.com. |
| Replicate `402 Insufficient credit` | Top up at [replicate.com/account/billing](https://replicate.com/account/billing). A 3-min song costs ~$0.005. |
| yt-dlp returns only storyboard images | Keychain prompt was denied. Run `yt-dlp --cookies-from-browser chrome --get-title "ytsearch1:test" 2>&1` from the backend `.venv` to re-trigger it. |
| App shows "Network error" on `/extract` | Did you update `backendBaseURL` after restarting ngrok? Did you start uvicorn with `BASE_URL=…`? |
| `AVAudioFile: error 1685348671` | iTunes preview was saved with the wrong extension. Should be auto-handled by `resolveAudioExtension`. |

## One-time setup (skip if already done)

System tools:
```bash
brew install ffmpeg deno ngrok
```

Why each:
- **ffmpeg** — yt-dlp's MP3 postprocessor
- **deno** — JS runtime that `yt-dlp-ejs` uses to solve YouTube signature challenges (Node from `nvm` is not detected)
- **ngrok** — exposes localhost to Replicate

ngrok auth (free signup at ngrok.com to get a token):
```bash
ngrok config add-authtoken YOUR_TOKEN
```

Python venv + deps:
```bash
cd "/Users/luisangelalbaalfaro/Desktop/XCODE TEST/Epic-Downloader/backend"
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

Real secrets in `AppConfig.swift` (Spotify + Replicate) are intentionally kept locally — `backendBaseURL` reverts to the placeholder on every commit but the tokens stay so the app builds out of the box on this machine.

See [`SESSION_NOTES.md`](SESSION_NOTES.md) for the full bring-up history (why Deno not Node, why bgutil, why Chrome cookies, etc.) and [`ARCHITECTURE.md`](ARCHITECTURE.md) for how the pieces fit together.
