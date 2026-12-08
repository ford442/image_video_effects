#!/usr/bin/env python3
"""
App-only deployment script — uploads the React bundle to DreamHost via SFTP
WITHOUT the shaders directory.

Shaders should be synced separately via:
    python3 tools/deploy/sync_shaders_to_storage.py

This avoids the SFTP connection drops caused by uploading 1000+ individual
WGSL files. Only ~20-50 core app files (JS, CSS, HTML, manifests) are
uploaded, which is fast and reliable.

Usage:
    python3 tools/deploy/deploy_app_only.py
    python3 tools/deploy/deploy_app_only.py --force     # re-upload all app files
    python3 tools/deploy/deploy_app_only.py --fresh     # clear manifest & redeploy
    python3 tools/deploy/deploy_app_only.py --dry-run   # print the upload plan; no network, no writes
"""

import argparse
import os
import sys
import json
import hashlib
from pathlib import Path
from typing import Optional

from deploy_credentials import load_credentials, open_sftp
from deploy_plan import (
    REASON_ALWAYS,
    REASON_HASH_CHANGED,
    REASON_NEW,
    DeployPlan,
    build_plan,
    format_plan,
    is_skipped_file,
)

# ── Configuration ────────────────────────────────────────────────────────────
# Host/user/password come from .env.deploy or DEPLOY_* / FTP_* env vars.

LOCAL_DIRECTORY = "build"
# Deploy targets. "prod" ships the app only (shaders are synced to GCS by
# sync_shaders_to_storage.py and the lists point there via SHADER_LIST_BASE_URL).
# "preview" is a self-contained staging copy: built with relative shader paths and
# uploaded *with* build/shaders/, so it never depends on (or touches) prod storage.
TARGETS = {
    "prod": {
        "remote": "test.1ink.us/image_video_effects",
        "manifest": ".deploy_app_manifest.json",
        "skip_dirs": {"shaders"},
    },
    "preview": {
        "remote": "test.1ink.us/image_video_effects-preview",
        "manifest": ".deploy_app_manifest.preview.json",
        "skip_dirs": set(),
    },
    "wof": {
        "remote": "weeks-on-fire.1ink.us",
        "manifest": ".deploy_app_manifest.wof.json",
        "skip_dirs": set(),
    },
}

REMOTE_DIRECTORY = TARGETS["prod"]["remote"]
MANIFEST_FILE = TARGETS["prod"]["manifest"]
# Directories to skip entirely (prod: shaders are synced via storage manager)
SKIP_DIRS = TARGETS["prod"]["skip_dirs"]


def select_target(name: str) -> None:
    global LOCAL_DIRECTORY, REMOTE_DIRECTORY, MANIFEST_FILE, SKIP_DIRS
    target = TARGETS[name]
    LOCAL_DIRECTORY = "build-wof" if name == "wof" else "build"
    REMOTE_DIRECTORY = target["remote"]
    MANIFEST_FILE = target["manifest"]
    SKIP_DIRS = target["skip_dirs"]

# Critical files that must ALWAYS be uploaded
ALWAYS_UPLOAD = {"index.html", ".htaccess", "asset-manifest.json"}

# ── Helpers ──────────────────────────────────────────────────────────────────


def get_file_hash(filepath: str) -> str:
    h = hashlib.md5()
    with open(filepath, "rb") as f:
        for chunk in iter(lambda: f.read(4096), b""):
            h.update(chunk)
    return h.hexdigest()


def load_manifest() -> dict:
    if os.path.exists(MANIFEST_FILE):
        with open(MANIFEST_FILE, "r") as f:
            return json.load(f)
    return {}


def save_manifest(manifest: dict):
    with open(MANIFEST_FILE, "w") as f:
        json.dump(manifest, f, indent=2)


def upload_reason(local_path: str, manifest: dict) -> Optional[str]:
    """None = unchanged (skip); else "always" / "new" / "hash-changed"."""
    filename = os.path.basename(local_path)
    if filename in ALWAYS_UPLOAD:
        return REASON_ALWAYS
    rel_path = os.path.relpath(local_path, LOCAL_DIRECTORY)
    if rel_path not in manifest:
        return REASON_NEW
    if manifest[rel_path].get("hash") == get_file_hash(local_path):
        return None
    return REASON_HASH_CHANGED


def should_upload(local_path: str, manifest: dict) -> bool:
    return upload_reason(local_path, manifest) is not None


def upload_file(sftp, local_path: str, remote_path: str, manifest: dict):
    sftp.put(local_path, remote_path)
    rel_path = os.path.relpath(local_path, LOCAL_DIRECTORY)
    manifest[rel_path] = {
        "hash": get_file_hash(local_path),
        "size": os.path.getsize(local_path),
    }
    # Persist after each file so SFTP drops mid-run can resume.
    save_manifest(manifest)


def upload_directory(sftp, local_path: str, remote_path: str, manifest: dict):
    try:
        sftp.mkdir(remote_path)
    except IOError:
        pass

    uploaded = 0
    skipped = 0

    for item in sorted(os.listdir(local_path)):
        # Skip shader directory entirely
        if item in SKIP_DIRS:
            print(f"  ⏭️  Skipping directory: {item}/")
            continue
        if is_skipped_file(item):
            continue

        local_item = os.path.join(local_path, item)
        remote_item = f"{remote_path}/{item}"
        rel_path = os.path.relpath(local_item, LOCAL_DIRECTORY)

        if os.path.isfile(local_item):
            if should_upload(local_item, manifest):
                print(f"  📤 {rel_path}")
                upload_file(sftp, local_item, remote_item, manifest)
                uploaded += 1
            else:
                skipped += 1
                print(f"  ⏭️  {rel_path}")

        elif os.path.isdir(local_item):
            sub_up, sub_sk = upload_directory(sftp, local_item, remote_item, manifest)
            uploaded += sub_up
            skipped += sub_sk

    return uploaded, skipped


def verify_build() -> bool:
    html_path = Path(LOCAL_DIRECTORY) / "index.html"
    if not html_path.exists():
        print("❌  index.html not found. Run 'npm run build' first.")
        return False
    if not (Path(LOCAL_DIRECTORY) / ".htaccess").exists():
        print("❌  build/.htaccess not found (COOP/COEP headers). It comes from public/.htaccess.")
        return False
    if LOCAL_DIRECTORY == "build-wof":
        missing = [name for name in ("images.json", "videos.json", "songs.json")
                   if not (Path(LOCAL_DIRECTORY) / "wof" / name).is_file()]
        if missing:
            print(f"❌  WoF manifests missing: {', '.join(missing)}. Add them and rebuild before deploying.")
            return False
    return True


def compute_plan(local_dir: str, manifest: dict, fresh: bool = False, force: bool = False) -> DeployPlan:
    """Offline equivalent of a real run: reads ``local_dir`` + ``manifest`` only."""
    plan = build_plan(
        script="tools/deploy/deploy_app_only.py",
        local_dir=local_dir,
        remote_root=REMOTE_DIRECTORY,
        manifest_file=MANIFEST_FILE,
        manifest=manifest,
        reason_for=upload_reason,
        skip_dirs=SKIP_DIRS,
        # --force and --fresh both start the real run from an empty manifest.
        fresh=fresh or force,
    )
    plan.deletes_supported = False
    stale = sorted(
        rel for rel in manifest
        if not os.path.exists(os.path.join(local_dir, rel))
        and rel.split(os.sep, 1)[0] not in SKIP_DIRS
    )
    if stale and not (fresh or force):
        plan.notes.append(
            f"{len(stale)} manifest entries point at files no longer in build/ "
            "(never deleted remotely by this script)"
        )
    return plan


def parse_args(argv=None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="App-only SFTP deploy of build/ (shaders/ excluded) to DreamHost.",
        allow_abbrev=False,
    )
    parser.add_argument("--target", choices=sorted(TARGETS), default="prod",
                        help="prod (default), preview, or wof (self-contained)")
    parser.add_argument("--force", action="store_true", help="Re-upload all app files")
    parser.add_argument("--fresh", action="store_true", help="Clear manifest and redeploy")
    parser.add_argument("--dry-run", action="store_true",
                        help="Print the upload plan from build/ + the manifest and exit. "
                             "Opens no network connection, never asks for credentials, writes nothing.")
    return parser.parse_args(argv)


def run_dry_run(fresh: bool, force: bool) -> int:
    """Print the plan. Must stay free of load_credentials()/open_sftp()/any write."""
    if not os.path.isdir(LOCAL_DIRECTORY):
        print(f"❌  Directory '{LOCAL_DIRECTORY}' not found. Run 'npm run build' first.")
        return 1
    if not verify_build():
        return 1
    print(format_plan(compute_plan(LOCAL_DIRECTORY, load_manifest(), fresh=fresh, force=force)))
    return 0


# ── Main ─────────────────────────────────────────────────────────────────────


def main(argv=None):
    args = parse_args(argv)
    select_target(args.target)
    if args.dry_run:
        sys.exit(run_dry_run(fresh=args.fresh, force=args.force))

    if not verify_build():
        sys.exit(1)

    force = args.force
    fresh = args.fresh

    manifest = load_manifest()

    if fresh:
        print("🗑️  Fresh deploy requested — clearing manifest")
        if Path(MANIFEST_FILE).exists():
            Path(MANIFEST_FILE).unlink()
        manifest = {}
    elif force:
        print("⚠️  Force redeploy — uploading all app files")
        manifest = {}

    creds = load_credentials()
    client = None
    sftp = None

    try:
        print(f"🔌  Connecting to {creds.host} as {creds.username} ({creds.source})...")
        client, sftp = open_sftp(creds)
        print("✅  Connected!\n")

        print(f"🚀  Deploying app bundle [{args.target}]"
              + (" (shaders excluded)" if "shaders" in SKIP_DIRS else " (with shaders/)"))
        print(f"    Local:  {LOCAL_DIRECTORY}")
        print(f"    Remote: {REMOTE_DIRECTORY}\n")

        uploaded, skipped = upload_directory(sftp, LOCAL_DIRECTORY, REMOTE_DIRECTORY, manifest)

        save_manifest(manifest)

        print()
        print("=" * 50)
        print("✅  App deployment complete!")
        print(f"   📤 Uploaded: {uploaded} files")
        print(f"   ⏭️  Skipped:  {skipped} files (unchanged)")
        print("=" * 50)
        print()
        if args.target == "prod":
            print("💡  Next step: sync shaders to storage manager")
            print("    python3 tools/deploy/sync_shaders_to_storage.py")

    except Exception as e:
        print(f"\n❌  Error: {e}")
        import traceback
        traceback.print_exc()
        sys.exit(1)
    finally:
        if sftp:
            sftp.close()
        if client:
            client.close()
        print("\n🔒  Connection closed.")


if __name__ == "__main__":
    main()
