# storage_manager/state.py
import json
import logging
import asyncio
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
from typing import Dict, Optional

from .config import (
    REDIS_URL, REDIS_HOST, REDIS_PORT, REDIS_DB, REDIS_PASSWORD,
    CREDENTIALS_JSON
)


class StorageUnavailable(Exception):
    """The storage backend (GCS) is not configured or not reachable.

    app.py maps it to 503 + Retry-After. Routes must let it propagate (re-raise it
    above any broad `except Exception`), so an outage never reads as a 500 bug.
    """


def _load_outage_errors() -> tuple:
    """Exception classes that mean "GCS is down / unreachable", not "bad request"."""
    classes: list = []
    try:
        from google.api_core import exceptions as api_exc
        classes += [api_exc.ServiceUnavailable, api_exc.GatewayTimeout]
    except ImportError:  # pragma: no cover - google-cloud-storage is in requirements.txt
        pass
    try:
        from google.auth.exceptions import TransportError
        classes.append(TransportError)
    except ImportError:  # pragma: no cover
        pass
    try:
        # The GCS client talks HTTP through requests; a refused/reset connection
        # surfaces as this after google's own retries give up.
        from requests.exceptions import ConnectionError as RequestsConnectionError
        classes.append(RequestsConnectionError)
    except ImportError:  # pragma: no cover
        pass
    return tuple(classes)


_OUTAGE_ERRORS: tuple = _load_outage_errors()


def is_storage_outage(exc: BaseException) -> bool:
    if isinstance(exc, StorageUnavailable):
        return True
    if _OUTAGE_ERRORS and isinstance(exc, _OUTAGE_ERRORS):
        return True
    # google.cloud.storage.exceptions.InvalidResponse (resumable uploads) carries the
    # HTTP response; a 503/504 there is the same outage.
    try:
        from google.cloud.storage.exceptions import InvalidResponse
    except ImportError:  # pragma: no cover
        return False
    if isinstance(exc, InvalidResponse):
        status = getattr(getattr(exc, "response", None), "status_code", None)
        return status in (503, 504)
    return False

# OpenTelemetry initialization check
try:
    from opentelemetry.instrumentation.fastapi import FastAPIInstrumentor
    _OTEL_AVAILABLE = True
except ImportError:
    _OTEL_AVAILABLE = False

# Structured Logging
_log_handler = logging.StreamHandler()
_log_handler.setFormatter(logging.Formatter("%(message)s"))
_struct_logger = logging.getLogger("storage_manager.sync")
_struct_logger.setLevel(logging.INFO)
if not _struct_logger.handlers:
    _struct_logger.addHandler(_log_handler)
_struct_logger.propagate = False


def _log_event(event: str, **kwargs) -> None:
    """Emit a structured JSON log line for intent state transitions."""
    record = {"event": event, "ts": datetime.utcnow().isoformat() + "Z", **kwargs}
    _struct_logger.info(json.dumps(record))


# Global Cloud Storage & I/O
gcs_client = None
bucket = None
io_executor = ThreadPoolExecutor(max_workers=20)

_has_signing_creds: bool = False
_media_semaphore: Optional[asyncio.Semaphore] = None


def _create_cache_backend():
    if REDIS_URL or REDIS_HOST:
        try:
            from urllib.parse import urlparse
            from aiocache import Cache
            from aiocache.serializers import JsonSerializer

            if REDIS_URL:
                parsed = urlparse(REDIS_URL)
                host = parsed.hostname or "localhost"
                port = parsed.port or 6379
                password = parsed.password
                db = int(parsed.path.lstrip("/") or 0)
            else:
                host = REDIS_HOST
                port = REDIS_PORT
                password = REDIS_PASSWORD
                db = REDIS_DB

            return Cache(
                Cache.REDIS,
                endpoint=host,
                port=port,
                password=password,
                db=db,
                namespace="storage_manager",
                # An instance, not the {"class": ...} config dict (only caches.add() takes
                # that form; here aiocache calls .loads on it and GET /api/shaders 500s).
                serializer=JsonSerializer(),
            )
        except Exception as exc:
            _log_event("redis_cache_init_failed", error=str(exc))

    from aiocache import Cache
    return Cache(Cache.MEMORY)


cache = _create_cache_backend()

RESOURCE_LOCKS: Dict[str, asyncio.Lock] = {}


def get_resource_lock(resource_type: str) -> asyncio.Lock:
    """Return (creating if necessary) a per-resource asyncio.Lock."""
    if resource_type not in RESOURCE_LOCKS:
        RESOURCE_LOCKS[resource_type] = asyncio.Lock()
    return RESOURCE_LOCKS[resource_type]


async def clear_cache_for_type(item_type: Optional[str] = None) -> None:
    """Invalidate cache entries for a specific asset type or clear everything."""
    if item_type is None:
        await cache.clear()
        return

    patterns = {"library:all"}
    if item_type == "shader":
        patterns.update({"shaders:list", "shader:", "library:shader"})
    else:
        patterns.add(f"library:{item_type}")

    try:
        keys = await cache.keys("*")
    except Exception:
        await cache.clear()
        return

    for key in keys:
        if any(pattern in str(key) for pattern in patterns):
            await cache.delete(key)


def get_gcs_client():
    global gcs_client
    if gcs_client is None:
        from google.cloud import storage
        from google.oauth2 import service_account
        if CREDENTIALS_JSON:
            try:
                info = json.loads(CREDENTIALS_JSON)
                creds = service_account.Credentials.from_service_account_info(info)
                gcs_client = storage.Client(credentials=creds)
            except Exception:
                gcs_client = storage.Client()
        else:
            gcs_client = storage.Client()
    return gcs_client


def require_bucket():
    """Return the GCS bucket, or raise StorageUnavailable when storage is not configured."""
    current = bucket
    if current is None:
        raise StorageUnavailable("Storage backend is not connected")
    return current


async def run_io(func, *args, **kwargs):
    """Run blocking I/O on the executor; GCS outages come back as StorageUnavailable."""
    loop = asyncio.get_running_loop()
    try:
        return await loop.run_in_executor(io_executor, lambda: func(*args, **kwargs))
    except StorageUnavailable:
        raise
    except Exception as exc:
        if is_storage_outage(exc):
            raise StorageUnavailable(f"Storage backend unreachable ({type(exc).__name__})") from exc
        raise
