# Epic Downloader Backend -- Setup Guide

A lightweight FastAPI server that searches YouTube and extracts audio using
`yt-dlp` + `ffmpeg`. The iOS app sends a song title + artist, and gets back a
publicly accessible URL to the MP3 file. That URL is then passed to Replicate
(Demucs) for AI vocal removal.

---

## Architecture

```
iOS App                    This Backend              Replicate (Demucs)
  |                            |                        |
  |-- POST /extract ---------->|                        |
  |   { title, artist }       |                        |
  |                            |-- yt-dlp search ------>|
  |                            |   YouTube              |
  |                            |<-- video found --------|
  |                            |-- ffmpeg extract ----->|
  |                            |   audio -> MP3         |
  |                            |                        |
  |<-- { audio_url } ---------|                        |
  |                            |                        |
  |   (iOS app passes URL     |                        |
  |    to Replicate API)      |                        |
  |                            |                        |
  |                            |<-- Replicate fetches --|
  |                            |    MP3 from /files/    |
  |                            |-- serves MP3 -------->|
  |                            |                        |
  |<-- backing track URL ----------------------------- |
```

Key detail: Replicate must be able to reach your server over the internet to
fetch the MP3. This means `localhost` works for testing the `/extract` endpoint
but the **full pipeline** (iOS -> backend -> Replicate -> vocal removal) only
works when the backend is deployed with a public URL.

---

## Prerequisites

| Tool       | Version | Install (macOS)                     |
|------------|---------|-------------------------------------|
| Python     | 3.11+   | `brew install python@3.12`          |
| ffmpeg     | any     | `brew install ffmpeg`               |
| pip        | latest  | comes with Python                   |

Verify both are installed:

```bash
python3 --version   # should print 3.11 or higher
ffmpeg -version     # should print version info
```

---

## Local Setup (Step by Step)

### 1. Navigate to the backend folder

```bash
cd "/path/to/Epic-Downloader/backend"
```

### 2. Create a virtual environment

```bash
python3 -m venv .venv
```

### 3. Activate the virtual environment

```bash
source .venv/bin/activate
```

Your terminal prompt should now show `(.venv)` at the beginning.

To deactivate later: just type `deactivate`.

### 4. Install dependencies

```bash
pip install -r requirements.txt
```

This installs:
- **FastAPI** -- the web framework
- **uvicorn** -- the ASGI server that runs FastAPI
- **yt-dlp** -- YouTube video/audio downloader
- **python-multipart** -- form data parsing
- **boto3** -- AWS SDK (for future S3 storage if needed)

### 5. Start the server

```bash
uvicorn main:app --reload --port 8000
```

- `--reload` makes it restart when you edit `main.py` (dev only)
- `--port 8000` sets the port (matches the iOS app default)

You should see:

```
INFO:     Uvicorn running on http://127.0.0.1:8000 (Press CTRL+C to quit)
INFO:     Started reloader process
```

### 6. Test it

Open another terminal and run:

```bash
curl -X POST http://localhost:8000/extract \
  -H "Content-Type: application/json" \
  -d '{"title": "Bohemian Rhapsody", "artist": "Queen"}'
```

Expected response (takes 10-30 seconds):

```json
{
  "audio_url": "http://localhost:8000/files/a1b2c3d4e5f6.mp3",
  "title": "Queen - Bohemian Rhapsody (Official Video)",
  "duration": 354.0
}
```

You can also visit http://localhost:8000/docs in your browser for the
interactive Swagger UI.

### 7. Connect the iOS app (local testing)

In `Epic-Downloader/Core/AppConfig.swift`, set:

```swift
static let backendBaseURL = "http://localhost:8000"
```

Note: the full pipeline (with Replicate vocal removal) won't work locally
because Replicate can't reach `localhost`. For that, you need to deploy.

---

## Deploying to Production

### Option 1: Railway (recommended)

Railway is the easiest -- free tier available, auto-deploys from GitHub.

1. Push your repo to GitHub (make sure `backend/` folder is included)
2. Go to [railway.app](https://railway.app) and sign in with GitHub
3. Click **New Project** > **Deploy from GitHub repo**
4. Select your repo
5. In the service settings, set **Root Directory** to `backend`
6. Go to **Variables** tab and add:
   ```
   BASE_URL = https://your-app-name.up.railway.app
   ```
   (Railway shows you the URL after first deploy -- update this variable then)
7. Railway auto-detects the `Dockerfile` and deploys

After deploy, test it:
```bash
curl -X POST https://your-app-name.up.railway.app/extract \
  -H "Content-Type: application/json" \
  -d '{"title": "Bohemian Rhapsody", "artist": "Queen"}'
```

Then update `AppConfig.swift`:
```swift
static let backendBaseURL = "https://your-app-name.up.railway.app"
```

### Option 2: Render

1. Go to [render.com](https://render.com) and create a **New Web Service**
2. Connect your GitHub repo
3. Set **Root Directory** to `backend`
4. Render detects the Dockerfile automatically
5. Add environment variable:
   ```
   BASE_URL = https://your-app-name.onrender.com
   ```
6. Deploy

Note: Render's free tier spins down after inactivity. First request after idle
takes ~30 seconds to cold-start.

### Option 3: Fly.io

```bash
cd backend
fly launch          # creates fly.toml, follow prompts
fly secrets set BASE_URL=https://your-app-name.fly.dev
fly deploy
```

---

## Environment Variables Reference

| Variable               | Default                    | Description                                        |
|------------------------|----------------------------|----------------------------------------------------|
| `BASE_URL`             | `http://localhost:8000`    | **Public** URL of this server (critical for prod)  |
| `DOWNLOAD_DIR`         | `/tmp/epic-downloader`     | Temp directory for downloaded audio files           |
| `MAX_DURATION_SECONDS` | `600`                      | Reject videos longer than this (default 10 min)     |
| `CLEANUP_AGE_SECONDS`  | `900`                      | Auto-delete files older than this (default 15 min)  |
| `PORT`                 | `8000`                     | Server port                                         |

---

## API Reference

### `POST /extract`

Search YouTube for a song and extract audio as MP3.

**Request body:**
```json
{
  "title": "Bohemian Rhapsody",
  "artist": "Queen"
}
```

**Response (200):**
```json
{
  "audio_url": "https://your-server.com/files/a1b2c3d4e5f6.mp3",
  "title": "Queen - Bohemian Rhapsody (Official Video)",
  "duration": 354.0
}
```

**Errors:**
- `502` -- yt-dlp failed (video not found, geo-blocked, etc.)
- `500` -- downloaded file not found on disk

---

### `GET /files/{filename}`

Serves a downloaded MP3 file. This endpoint is called by Replicate to fetch the
audio before running vocal removal.

---

### `GET /health`

Returns `{"status": "ok"}`. Use for uptime monitoring.

---

### `POST /cleanup`

Manually trigger cleanup of old temp files. Returns `{"removed": N}`.

In production, call this from a cron job or let the OS `/tmp` cleanup handle it.

---

## Troubleshooting

### "ffmpeg not found"

```bash
brew install ffmpeg
```

Or on Linux:
```bash
apt-get install ffmpeg
```

### "No results found" from /extract

- The YouTube search might not match. Try a more popular song.
- Some videos are region-locked. Add `"geo_bypass": True` to `ydl_opts` if
  needed.
- yt-dlp may need updating: `pip install -U yt-dlp`

### Replicate can't fetch the audio URL

This means your `BASE_URL` is set to `localhost` or is unreachable. Replicate
runs on their cloud servers and needs a publicly accessible URL to download the
MP3. Deploy the backend first, then use that URL.

### "HTTP 429" or rate limiting from YouTube

YouTube may throttle aggressive requests. Solutions:
- Add delays between requests
- Use cookies from a logged-in browser session (advanced):
  ```python
  ydl_opts["cookiesfrombrowser"] = ("chrome",)
  ```

### Port already in use

```bash
# Find what's using port 8000
lsof -i :8000

# Kill it
kill -9 <PID>

# Or use a different port
uvicorn main:app --reload --port 9000
```

### Virtual environment issues

```bash
# Remove and recreate
rm -rf .venv
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

---

## Stopping the Server

Press `Ctrl+C` in the terminal where uvicorn is running.

To deactivate the virtual environment:
```bash
deactivate
```

---

## File Structure

```
backend/
  main.py              -- The entire server (single file, ~160 lines)
  requirements.txt     -- Python dependencies with pinned versions
  Dockerfile           -- For containerized deployment
  README.md            -- This file
```
