#!/usr/bin/env bash
# Deploy (or roll back to) an exact git tag from a clean worktree.
#   bash tools/deploy/deploy_tag.sh <tag> [prod|preview]
# Builds with `npm ci && npm run build`, uploads with --force (so files from the newer
# build are overwritten), syncs shaders + manifest for prod, then checks the live SHA.
set -euo pipefail
TAG="${1:?usage: deploy_tag.sh <tag> [prod|preview]}"
TARGET="${2:-preview}"
ROOT="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
case "$TARGET" in
  prod)    URL=https://test.1ink.us/image_video_effects ;;
  preview) URL=https://test.1ink.us/image_video_effects-preview ;;
  *) echo "unknown target $TARGET"; exit 2 ;;
esac
WT="$(mktemp -d)/release-$TAG"
git -C "$ROOT" fetch --tags origin
git -C "$ROOT" worktree add --detach "$WT" "$TAG"
trap 'git -C "$ROOT" worktree remove --force "$WT"' EXIT
# Credentials (.env.deploy) live in the main checkout, not the worktree.
[ -f "$ROOT/.env.deploy" ] && cp "$ROOT/.env.deploy" "$WT/.env.deploy"
cd "$WT"
npm ci
SHADER_LIST_BASE_URL="$URL" GIT_TAG="$TAG" bash tools/deploy/build.sh
tar -czf "$ROOT/build-$TAG.tar.gz" build   # archive for the next rollback
python3 tools/deploy/deploy_app_only.py --target "$TARGET" --force
[ "$TARGET" = prod ] && python3 tools/deploy/sync_shaders_to_storage.py
node scripts/verify-live-sha.mjs "$URL" "$TAG"
