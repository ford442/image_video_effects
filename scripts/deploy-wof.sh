#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
for arg in "$@"; do
  case "$arg" in
    --dry-run|--force|--fresh|--help|-h) ;;
    *) echo "Unsupported WoF deploy option: $arg" >&2; exit 2 ;;
  esac
done
exec python3 tools/deploy/deploy_app_only.py --target wof "$@"
