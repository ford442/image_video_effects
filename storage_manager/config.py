# storage_manager/config.py
import os

# --- GCS / GCP CONFIGURATION ---
BUCKET_NAME = os.environ.get("GCP_BUCKET_NAME")
CREDENTIALS_JSON = os.environ.get("GCP_CREDENTIALS")

# --- FTP CONFIGURATION ---
FTP_HOST = os.environ.get("FTP_HOST", "")
FTP_USER = os.environ.get("FTP_USER", "")
FTP_PASS = os.environ.get("FTP_PASS", "")
FTP_DIR = os.environ.get("FTP_DIR", "/shaders")
FTP_ENABLED = bool(FTP_HOST)

# --- STORAGE MAP ---
STORAGE_MAP = {
    "song": {"folder": "songs/", "index": "songs/_songs.json"},
    "pattern": {"folder": "patterns/", "index": "patterns/_patterns.json"},
    "bank": {"folder": "banks/", "index": "banks/_banks.json"},
    "sample": {"folder": "samples/", "index": "samples/_samples.json"},
    "music": {"folder": "music/", "index": "music/_music.json"},
    "note": {"folder": "notes/", "index": "notes/_notes.json"},
    "location": {"folder": "locations/", "index": "locations/_locations.json"},
    "shader": {"folder": "shaders/", "index": "shaders/_shaders.json"},
    "preset_pack": {"folder": "preset_packs/", "index": "preset_packs/_preset_packs.json"},
    "brainfuck": {
        "folder": "brainfuck/",
        "index": "brainfuck/_brainfuck.json"
    },
    "image": {"folder": "images/", "index": "images/_images.json"},
    "video": {"folder": "videos/", "index": "videos/_videos.json"},
    "default": {"folder": "misc/", "index": "misc/_misc.json"},
}

# --- REDIS CONFIGURATION ---
REDIS_URL = os.environ.get("REDIS_URL")
REDIS_HOST = os.environ.get("REDIS_HOST")
REDIS_PORT = int(os.environ.get("REDIS_PORT", "6379"))
REDIS_DB = int(os.environ.get("REDIS_DB", "0"))
REDIS_PASSWORD = os.environ.get("REDIS_PASSWORD")

# --- RATE LIMIT CONFIGURATION ---
RATE_LIMIT_REQUESTS = int(os.environ.get("RATE_LIMIT_REQUESTS", "120"))
RATE_LIMIT_WINDOW = int(os.environ.get("RATE_LIMIT_WINDOW", "60"))
RATE_LIMIT_PATHS = [path.strip() for path in os.environ.get("RATE_LIMIT_PATHS", "/api").split(",") if path.strip()]
RATE_LIMIT_IP_HEADER = os.environ.get("RATE_LIMIT_IP_HEADER", "X-Forwarded-For")
# Reverse proxies whose RATE_LIMIT_IP_HEADER we believe: comma-separated IPs or CIDRs
# (e.g. "127.0.0.1,::1,10.0.0.0/8"). The header is read ONLY when the TCP peer
# (request.client.host) is one of these; otherwise it is ignored, because any client can
# send it. Default is loopback: the usual nginx/caddy on the same host. "" => never trust it.
TRUSTED_PROXIES = os.environ.get("TRUSTED_PROXIES", "127.0.0.1,::1")

# --- WEBHOOK WRITES (upload tokens) ---
# Server-only HMAC key for POST /upload-token + POST /image-effects. Never
# shipped to the browser, never logged or returned. Unset/short => the webhook
# endpoints answer 503. Generate with: openssl rand -hex 32
WEBHOOK_SIGNING_SECRET = os.environ.get("WEBHOOK_SIGNING_SECRET", "")
WEBHOOK_SECRET_MIN_LENGTH = 32
WEBHOOK_TOKEN_TTL_SECONDS = 60
# Requests per RATE_LIMIT_WINDOW per client IP across both webhook routes
# (separate, stricter bucket than the /api one).
WEBHOOK_RATE_LIMIT_REQUESTS = int(os.environ.get("WEBHOOK_RATE_LIMIT_REQUESTS", "30"))
WEBHOOK_MAX_BODY_BYTES = int(os.environ.get("WEBHOOK_MAX_BODY_BYTES", str(25 * 1024 * 1024)))
# Browser origins allowed to mint/use tokens, in addition to the explicit
# (non-"*") entries of ALLOWED_ORIGINS. Comma-separated.
WEBHOOK_EXTRA_ORIGINS = [o.strip() for o in os.environ.get("WEBHOOK_ALLOWED_ORIGINS", "").split(",") if o.strip()]
# Single-use nonces live in their own Redis logical DB. The response cache shares
# REDIS_URL/REDIS_DB and `state.clear_cache_for_type` ends in aiocache's
# `clear()`, which is FLUSHDB: nonces kept there would be wiped by any shader
# save, silently re-opening the replay window.
WEBHOOK_REDIS_DB = int(os.environ.get("WEBHOOK_REDIS_DB", str(REDIS_DB + 1)))
# The client's STORAGE_VPS_URL defaults to https://<host>/webhook, so the routes
# are served both bare and under this prefix.
WEBHOOK_PATH_PREFIXES = ("/upload-token", "/image-effects", "/webhook")

# --- MEDIA STREAMING CONFIGURATION ---
GCS_SIGNED_URL_MAX_SECONDS = 604800
GCS_SIGNED_URL_EXPIRATION_SECONDS: int = min(
    int(os.environ.get("GCS_SIGNED_URL_EXPIRATION_SECONDS", "3600")),
    GCS_SIGNED_URL_MAX_SECONDS,
)
MEDIA_STREAM_MAX_CONCURRENT: int = int(os.environ.get("MEDIA_STREAM_MAX_CONCURRENT", "10"))

# --- STORAGE OUTAGES ---
# Retry-After (seconds) sent with 503 storage_unavailable. A fixed hint, not a probe.
STORAGE_RETRY_AFTER_SECONDS = int(os.environ.get("STORAGE_RETRY_AFTER_SECONDS", "30"))

# --- CORS & EXTENSIONS ---
ALLOWED_ORIGINS = [
    "http://localhost:3000",
    "http://localhost:5173",
    "https://test1.1ink.us",
    "https://test.1ink.us",
    "https://storage.1ink.us",
    "*"
]

_IMAGE_EXTS = {".jpg", ".jpeg", ".png", ".gif", ".webp", ".bmp", ".svg"}
_VIDEO_EXTS = {".mp4", ".webm", ".mov", ".mkv", ".avi"}

# --- CATEGORY GROUPS ---
CATEGORY_GROUPS = {
    "interactive": {"label": "🖱️ Interactive", "description": "Mouse and touch-driven effects", "subcategories": ["interactive", "interactive-mouse"]},
    "generative": {"label": "✨ Generative", "description": "Procedural and algorithmic art", "subcategories": ["generative", "simulation"]},
    "distortion": {"label": "🔮 Distortion", "description": "Warp, bend, and transform space", "subcategories": ["distortion", "warp"]},
    "image": {"label": "🖼️ Image", "description": "Filters, color grading, adjustments", "subcategories": ["image", "filter"]},
    "artistic": {"label": "🎨 Artistic", "description": "Stylized looks and painterly effects", "subcategories": ["artistic"]},
    "retro": {"label": "📺 Retro & Glitch", "description": "Vintage, analog, digital corruption", "subcategories": ["retro-glitch", "glitch"]},
    "geometric": {"label": "📐 Geometric", "description": "Patterns, tessellation, shapes", "subcategories": ["geometric", "tessellation", "geometry"]},
    "visual": {"label": "🎬 Visual Effects", "description": "Particles, glow, overlays, VFX", "subcategories": ["visual-effects", "lighting"]},
    "liquid": {"label": "💧 Liquid", "description": "Fluid, water, oil, viscous effects", "subcategories": ["liquid", "liquid-effects"]},
    "other": {"label": "🔧 Other", "description": "Miscellaneous and specialized", "subcategories": ["transition", "feedback", "shader", "reactive"]}
}

# --- OSC RELAY (VJ Studio, opt-in) ---
# UDP OSC → WebSocket relay at /osc/ws. Off by default; meant for a local
# storage_manager on the performer's machine, never a public deployment.
OSC_RELAY_ENABLED = os.environ.get("OSC_RELAY_ENABLED", "").strip().lower() in ("1", "true", "yes", "on")
OSC_UDP_HOST = os.environ.get("OSC_UDP_HOST", "127.0.0.1")
OSC_UDP_PORT = int(os.environ.get("OSC_UDP_PORT", "9000"))
# Extra browser origins allowed to open the relay socket (comma-separated).
OSC_ALLOWED_ORIGINS = [o.strip() for o in os.environ.get("OSC_ALLOWED_ORIGINS", "").split(",") if o.strip()]
