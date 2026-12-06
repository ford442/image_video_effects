"""Storage outages are 503 + Retry-After, never a 500 that reads like a bug.

`state.bucket is None` (GCS not configured) and GCS "service unavailable" style
errors both become `state.StorageUnavailable`, which app.py maps to
503 {"error": "storage_unavailable"} with a Retry-After header. A corrupted
index and a genuine (non-outage) failure stay 500.
"""

from __future__ import annotations

import io
import json
import logging
import uuid
from concurrent.futures import ThreadPoolExecutor

import pytest
from aiocache import Cache
from fastapi.testclient import TestClient
from google.api_core import exceptions as gapi_exc
from requests.exceptions import ConnectionError as RequestsConnectionError

from storage_manager import config, state
from storage_manager.app import app
from storage_manager.state import clear_cache_for_type as _real_clear_cache_for_type

ORIGIN = "https://test.1ink.us"
INDEX = config.STORAGE_MAP["shader"]["index"]


class FakeBlob:
    def __init__(self, bucket: "FakeBucket", path: str) -> None:
        self.bucket, self.path = bucket, path

    @property
    def public_url(self) -> str:
        return f"https://storage.example/{self.path}"

    def _maybe_fail(self) -> None:
        if self.bucket.fail_with is not None:
            raise self.bucket.fail_with

    def exists(self) -> bool:
        self._maybe_fail()
        return self.path in self.bucket.objects

    def download_as_text(self) -> str:
        self._maybe_fail()
        data = self.bucket.objects[self.path]
        return data.decode() if isinstance(data, bytes) else data

    def upload_from_string(self, data, content_type=None) -> None:
        self._maybe_fail()
        self.bucket.objects[self.path] = data

    def upload_from_file(self, fileobj, content_type=None) -> None:
        self._maybe_fail()
        self.bucket.objects[self.path] = fileobj.read()


class FakeBucket:
    def __init__(self, index=None) -> None:
        self.objects: dict = {}
        self.fail_with: Exception | None = None
        if index is not None:
            self.objects[INDEX] = json.dumps(index)

    def blob(self, path: str) -> FakeBlob:
        return FakeBlob(self, path)


SHADER = {"id": "liquid", "name": "Liquid", "filename": "liquid.wgsl", "tags": []}


@pytest.fixture(autouse=True)
def isolated_state(monkeypatch):
    # The list route answers from cache before touching storage: start cold.
    monkeypatch.setattr(state, "cache", Cache(Cache.MEMORY))
    monkeypatch.setattr(state, "clear_cache_for_type", _real_clear_cache_for_type, raising=False)
    monkeypatch.setattr(state, "io_executor", ThreadPoolExecutor(max_workers=2))
    monkeypatch.setattr(state, "RESOURCE_LOCKS", {})
    monkeypatch.setattr(state, "bucket", None)
    monkeypatch.setattr(config, "FTP_ENABLED", False)
    monkeypatch.setattr(config, "STORAGE_RETRY_AFTER_SECONDS", 30)


@pytest.fixture()
def client() -> TestClient:
    # Own TCP peer per test so the app-wide rate limiter never interferes.
    n = uuid.uuid4().int
    return TestClient(app, client=(f"203.0.{n % 250}.{(n >> 8) % 250 + 1}", 50000))


def _upload(c: TestClient):
    return c.post(
        "/api/shaders/upload",
        files={"file": ("x.wgsl", io.BytesIO(b"@compute fn main() {}"), "text/plain")},
        data={"name": "X"},
    )


ROUTES = {
    "list": lambda c: c.get("/api/shaders"),
    "get-meta": lambda c: c.get("/api/shaders/liquid"),
    "rate": lambda c: c.post("/api/shaders/liquid/rate", data={"stars": "4"}),
    "play": lambda c: c.post("/api/shaders/liquid/play"),
    "upload": _upload,
    "wgsl": lambda c: c.get("/api/shaders/liquid/wgsl"),
    "wgsl-head": lambda c: c.head("/api/shaders/liquid/wgsl"),
    "code": lambda c: c.get("/api/shaders/liquid/code"),
    "thumbnail": lambda c: c.get("/api/shaders/liquid/thumbnail"),
}


def _assert_storage_503(response, retry_after: str = "30") -> None:
    assert response.status_code == 503, response.text
    assert response.headers["retry-after"] == retry_after
    if response.request.method != "HEAD":
        body = response.json()
        assert body["error"] == "storage_unavailable"
        assert body["message"]


@pytest.mark.parametrize("route", list(ROUTES))
def test_bucket_none_is_503_with_retry_after(client, route, caplog):
    with caplog.at_level(logging.WARNING):
        response = ROUTES[route](client)
    _assert_storage_503(response)
    # An outage is logged as one warning line, not an AttributeError traceback.
    assert "AttributeError" not in caplog.text
    assert "Traceback" not in caplog.text
    assert "NoneType" not in response.text


@pytest.mark.parametrize(
    "error",
    [
        gapi_exc.ServiceUnavailable("backend down"),
        gapi_exc.GatewayTimeout("timed out"),
        RequestsConnectionError("connection reset"),
    ],
    ids=["ServiceUnavailable", "GatewayTimeout", "ConnectionError"],
)
@pytest.mark.parametrize("route", ["list", "get-meta", "rate", "play", "upload", "wgsl"])
def test_gcs_outage_errors_are_503(client, monkeypatch, route, error):
    bucket = FakeBucket(index=[SHADER])
    bucket.fail_with = error
    monkeypatch.setattr(state, "bucket", bucket)
    _assert_storage_503(ROUTES[route](client))


def test_retry_after_follows_config(client, monkeypatch):
    monkeypatch.setattr(config, "STORAGE_RETRY_AFTER_SECONDS", 7)
    _assert_storage_503(client.get("/api/shaders"), retry_after="7")


def test_retry_after_is_exposed_to_cross_origin_scripts(client):
    response = client.get("/api/shaders", headers={"Origin": ORIGIN})
    _assert_storage_503(response)
    exposed = {h.strip().lower() for h in response.headers["access-control-expose-headers"].split(",")}
    assert "retry-after" in exposed


def test_warm_list_cache_still_serves_during_an_outage(client, monkeypatch):
    monkeypatch.setattr(state, "bucket", FakeBucket(index=[SHADER]))
    assert client.get("/api/shaders").status_code == 200
    monkeypatch.setattr(state, "bucket", None)
    response = client.get("/api/shaders")
    assert response.status_code == 200 and response.json()[0]["id"] == "liquid"


@pytest.mark.parametrize("route", ["get-meta", "rate", "play", "thumbnail"])
def test_non_list_index_is_still_500(client, monkeypatch, route):
    monkeypatch.setattr(state, "bucket", FakeBucket(index={"not": "a list"}))
    response = ROUTES[route](client)
    assert response.status_code == 500
    assert "retry-after" not in response.headers


def test_non_outage_storage_error_is_still_500(client, monkeypatch):
    bucket = FakeBucket(index=[SHADER])
    bucket.fail_with = RuntimeError("permission denied on object")
    monkeypatch.setattr(state, "bucket", bucket)
    response = client.get("/api/shaders")
    assert response.status_code == 500
    assert "retry-after" not in response.headers


def test_wgsl_falls_back_to_ftp_while_storage_is_down(client, monkeypatch):
    from storage_manager import utils

    monkeypatch.setattr(config, "FTP_ENABLED", True)
    monkeypatch.setattr(utils, "_fetch_ftp_file_sync", lambda name: f"// from ftp: {name}")
    response = client.get("/api/shaders/liquid/wgsl")
    assert response.status_code == 200 and response.text == "// from ftp: liquid.wgsl"


def test_wgsl_missing_on_ftp_while_storage_is_down_is_503_not_404(client, monkeypatch):
    from storage_manager import utils

    def missing(name):
        raise FileNotFoundError(name)

    monkeypatch.setattr(config, "FTP_ENABLED", True)
    monkeypatch.setattr(utils, "_fetch_ftp_file_sync", missing)
    _assert_storage_503(client.get("/api/shaders/liquid/wgsl"))


def test_storage_up_routes_still_work(client, monkeypatch):
    bucket = FakeBucket(index=[SHADER])
    bucket.objects["shaders/liquid.wgsl"] = "// code"
    monkeypatch.setattr(state, "bucket", bucket)
    assert client.get("/api/shaders/liquid").json()["id"] == "liquid"
    assert client.post("/api/shaders/liquid/play").json()["play_count"] == 1
    assert client.get("/api/shaders/liquid/wgsl").text == "// code"


# --- the other storage-backed routers ----------------------------------------

OTHER_ROUTES = [
    ("GET", "/api/library", None),
    ("GET", "/api/songs", None),
    ("GET", "/api/items/x/meta", None),
    ("GET", "/api/items/x", None),
    ("POST", "/api/upload", {"name": "n", "author": "a", "type": "song", "data": {}}),
    ("PATCH", "/api/songs/x", {"name": "n"}),
    ("GET", "/api/locations", None),
    ("GET", "/api/locations/x", None),
    ("DELETE", "/api/locations/x", None),
    ("GET", "/api/samples/x", None),
    ("POST", "/api/samples/x/play", None),
    ("GET", "/api/music/x", None),
    ("GET", "/api/images/x", None),
    ("GET", "/api/videos/x", None),
    ("PUT", "/api/videos/x", {"name": "n"}),
    ("GET", "/api/preset-packs", None),
    ("GET", "/api/preset-packs/x", None),
    ("POST", "/api/preset-packs/x/play", None),
    ("POST", "/api/admin/sync-images/plan", None),
    ("POST", "/api/admin/sync", None),
    ("POST", "/api/admin/sync-music", None),
    ("POST", "/api/admin/seed-test-samples", None),
    ("POST", "/api/admin/seed-brainfuck-examples", None),
    ("GET", "/api/storage/files?folder=shaders", None),
    ("POST", "/api/admin/rescan-shaders", {"pull_latest": False}),
    ("POST", "/api/admin/sync-coordinates", {"coordinates": {}}),
]


@pytest.mark.parametrize("method,path,body", OTHER_ROUTES, ids=[f"{m} {p}" for m, p, _ in OTHER_ROUTES])
def test_other_routers_are_503_when_storage_is_down(client, method, path, body, caplog):
    with caplog.at_level(logging.WARNING):
        response = client.request(method, path, json=body)
    _assert_storage_503(response)
    assert "AttributeError" not in caplog.text and "NoneType" not in response.text


def test_health_reports_the_outage_instead_of_failing(client):
    response = client.get("/api/health")
    assert response.status_code == 200
    body = response.json()
    assert body["gcs_connected"] is False
    assert body["storage"]["shader"]["status"] == "error"
    assert "NoneType" not in response.text
