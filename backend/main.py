import os
import uuid
import asyncio
import logging
from pathlib import Path
from contextlib import asynccontextmanager

from fastapi import FastAPI, HTTPException
from fastapi.responses import FileResponse
from pydantic import BaseModel

import yt_dlp

# ---------------------------------------------------------------------------
# Config
# ---------------------------------------------------------------------------

DOWNLOAD_DIR = Path(os.getenv("DOWNLOAD_DIR", "/tmp/epic-downloader"))
MAX_DURATION_SECONDS = int(os.getenv("MAX_DURATION_SECONDS", "600"))  # 10 min cap
CLEANUP_AGE_SECONDS = int(os.getenv("CLEANUP_AGE_SECONDS", "900"))    # 15 min
BASE_URL = os.getenv("BASE_URL", "http://localhost:8000")
# Browser to pull cookies from ("chrome", "firefox", "safari", "edge") or empty to skip
# Set to empty string to use a cookies.txt file via COOKIES_FILE instead
COOKIES_FROM_BROWSER = os.getenv("COOKIES_FROM_BROWSER", "chrome")
# Path to a Netscape-format cookies.txt file (used when COOKIES_FROM_BROWSER is empty)
COOKIES_FILE = os.getenv("COOKIES_FILE", str(Path(__file__).parent / "cookies.txt"))

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("epic-backend")

# ---------------------------------------------------------------------------
# Lifespan — create download dir on startup
# ---------------------------------------------------------------------------

@asynccontextmanager
async def lifespan(app: FastAPI):
    DOWNLOAD_DIR.mkdir(parents=True, exist_ok=True)
    yield
    # cleanup on shutdown
    for f in DOWNLOAD_DIR.glob("*"):
        f.unlink(missing_ok=True)


app = FastAPI(title="Epic Downloader Backend", lifespan=lifespan)

# ---------------------------------------------------------------------------
# Models
# ---------------------------------------------------------------------------

class ExtractRequest(BaseModel):
    title: str
    artist: str


class ExtractResponse(BaseModel):
    audio_url: str
    title: str
    duration: float | None = None

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def search_and_download(query: str, output_path: Path) -> dict:
    """Use yt-dlp to find the best YouTube match and extract audio."""
    ydl_opts = {
        "postprocessors": [{
            "key": "FFmpegExtractAudio",
            "preferredcodec": "mp3",
            "preferredquality": "192",
        }],
        "outtmpl": str(output_path),
        "noplaylist": True,
        "quiet": False,
        "default_search": "ytsearch1",
        "match_filter": yt_dlp.utils.match_filter_func(
            f"duration <= {MAX_DURATION_SECONDS}"
        ),
    }

    if COOKIES_FROM_BROWSER:
        ydl_opts["cookiesfrombrowser"] = (COOKIES_FROM_BROWSER,)
    elif Path(COOKIES_FILE).exists():
        ydl_opts["cookiefile"] = COOKIES_FILE

    with yt_dlp.YoutubeDL(ydl_opts) as ydl:
        info = ydl.extract_info(query, download=True)

        if info is None:
            raise ValueError("No results found")

        # ytsearch returns a list inside "entries"
        if "entries" in info:
            info = info["entries"][0]
            if info is None:
                raise ValueError("No results found")

        return {
            "title": info.get("title", ""),
            "duration": info.get("duration"),
        }

# ---------------------------------------------------------------------------
# Routes
# ---------------------------------------------------------------------------

@app.post("/extract", response_model=ExtractResponse)
async def extract_audio(req: ExtractRequest):
    """
    Accepts { title, artist }, searches YouTube, extracts audio,
    returns a publicly accessible URL to the MP3.
    """
    query = f"{req.artist} - {req.title} official audio"
    file_id = uuid.uuid4().hex[:12]
    output_path = DOWNLOAD_DIR / file_id  # yt-dlp adds .mp3 via postprocessor

    logger.info(f"Searching: {query}")

    try:
        loop = asyncio.get_event_loop()
        info = await loop.run_in_executor(None, search_and_download, query, output_path)
    except Exception as e:
        logger.error(f"yt-dlp failed: {e}")
        raise HTTPException(status_code=502, detail=f"Audio extraction failed: {e}")

    # yt-dlp adds .mp3 extension after postprocessing
    mp3_path = DOWNLOAD_DIR / f"{file_id}.mp3"
    if not mp3_path.exists():
        # fallback: look for any file with this prefix
        candidates = list(DOWNLOAD_DIR.glob(f"{file_id}.*"))
        if candidates:
            mp3_path = candidates[0]
        else:
            raise HTTPException(status_code=500, detail="Downloaded file not found")

    audio_url = f"{BASE_URL}/files/{mp3_path.name}"

    logger.info(f"Ready: {audio_url} ({info.get('duration', '?')}s)")

    return ExtractResponse(
        audio_url=audio_url,
        title=info.get("title", req.title),
        duration=info.get("duration"),
    )


@app.get("/files/{filename}")
async def serve_file(filename: str):
    """Serve a downloaded audio file. Replicate will fetch from this URL."""
    file_path = DOWNLOAD_DIR / filename

    if not file_path.exists():
        raise HTTPException(status_code=404, detail="File not found")

    # security: prevent path traversal
    if not file_path.resolve().is_relative_to(DOWNLOAD_DIR.resolve()):
        raise HTTPException(status_code=403, detail="Forbidden")

    return FileResponse(
        path=file_path,
        media_type="audio/mpeg",
        filename=filename,
    )


@app.get("/health")
async def health():
    return {"status": "ok"}


@app.post("/cleanup")
async def cleanup():
    """Remove files older than CLEANUP_AGE_SECONDS. Call from a cron or manually."""
    import time
    now = time.time()
    removed = 0
    for f in DOWNLOAD_DIR.glob("*"):
        if now - f.stat().st_mtime > CLEANUP_AGE_SECONDS:
            f.unlink(missing_ok=True)
            removed += 1
    return {"removed": removed}
