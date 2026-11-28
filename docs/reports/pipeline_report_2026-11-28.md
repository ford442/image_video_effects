# Pipeline report — 2026-11-28

Scope: hygiene only. Fresh clone of `ford442/image_video_effects` at `main` `8fdfebb5`. No feature work. Nothing was deployed.

## Summary

| Stage | Result | Notes |
|-------|--------|-------|
| 1. `npm ci` + `npm run build` (Node 24.22.3) | PASS | Build exit 0, 17 s wall. Two warnings, one chunk-size warning. |
| 2. `npm run verify:shaders` | PASS | All 11 gates pass. naga: 2 known failures, 0 new. |
| 3. storage_manager pytest + live endpoints | PASS | 163 pytest passed. Replay protection holds. GCS not connected (no credentials). |
| 4. Deploy (preview) | NOT RUN | No deploy credentials in this environment. Dry run passes. Requirement documented in `tools/deploy/README.md`. |
| 5. CI on `main` | FAIL | `ci.yml` run #3477 (2026-11-28): `test` job failed. Blocker, fixed in this PR. |
| Unit tests (`npm test`) | PASS after fix | 227 files, 2040 passed, 1 skipped. 1 failed before the fix. |
| Lint (`npm run lint`) | PASS | 0 errors, 100 warnings. The gate is `--max-warnings 100`, so it is at its ceiling. |

## Environment

- Node: `v24.22.3`, installed as the `node@24` npm package. The sandbox default is v22.23.5, which does not meet `engines.node >=24`.
- Python 3.11.18. The storage_manager venv uses `storage_manager/requirements.txt`.
- The sandbox has no deploy credentials. The only token present is `ANTHROPIC_COMMIT_TOKEN`, which is not a deploy credential.

## 1. Install and build

- `npm ci`: exit 0, 48 s. Deprecation warnings only (`mp4-muxer`, `webm-muxer`, `glob@10.5.0`, `eslint@9.39.5`).
- `npm run build`: exit 0, 17 s wall. `vite build` itself reports 13.20 s. `prebuild` (`wasm_renderer/prebuild.sh`) and `gen` ran first. `gen` generated 1,419 manifest entries across 14 shader lists.
- Warnings:
  - `src/recording/gpuEncodeSupport.ts` is both dynamically and statically imported, so the dynamic import does not split it.
  - Chunks over 500 kB, the vite chunk-size warning.
  - Two shader-definition warnings: `photon-bins` and `sph-fluid` have no `textureStore` call.
- Main chunk sizes:

| Chunk | Raw | gzip |
|-------|-----|------|
| `main.378eb5da.js` | 1,082.29 kB | 308.71 kB |
| `render.worker.6a0e1e6e.js` | 271.84 kB | — |
| `web-llm` (lazy) | 6,040.96 kB | 2,144.40 kB |
| `transformers` (lazy) | 587.85 kB | 171.16 kB |
| `hls` (lazy) | 523.09 kB | 162.11 kB |
| `graph-lab-editor` (lazy) | 363.67 kB | 119.12 kB |
| `main-renderer` (lazy) | 151.08 kB | 43.40 kB |

- Not run: `scripts/check-bundle-size.mjs` and the `verify:bundle-budget` script.
- Tracked drift: the build re-encoded 22 CLIP embeddings, so `public/shader-search-index.json` changed by one line. It is not part of this PR.

## 2. `npm run verify:shaders`

- Exit 0, 21 s. `✅ all 11 shader gates pass`.
- naga (`verify-naga-wasm.mjs --all`, naga-wasm 30.0): 1,478 files, 1,476 valid, 2 invalid (2 known, 0 new).
- Known-failure list: `src/contracts/wgsl_validation.json` `knownFailures.ids` = `optical-flow-advect`, `optical-flow-grade`. The file was last changed 2026-11-21 (`5805dc30`), so no new known failures have been added since 11-21.
- Prelude ledger: 1,458 shaders include `_prelude.wgsl`, 12 still paste it (eligible 12). Tracker consistent.
- Orphan audit prints `orphan: 2 [FAIL]`, but the CI gate passes. It only fails on `likely-broken` or `parse-error` IDs outside `reports/orphan_baseline.json`. The two orphans are the same two optical-flow files as the naga known failures. The `[FAIL]` label is misleading.
- Drift: `verify:shaders` rewrote 13 tracked files under `reports/`. They are not included in this PR. `reports/wgsl_precommit_report.json` grew by about 25,000 lines.

## 3. storage_manager

- `pytest -q` in `storage_manager/`: 163 passed, 3 warnings, 4.3 s.
- The app is a package. Run it from the repo root with `uvicorn storage_manager.app:app`. It does not start from inside the directory because of relative imports. `storage_manager/README.md` does not say this.
- `GET /api/health`: 200, `status: online`, `gcs_connected: false` (no GCS credentials here, expected).

Endpoint checks, run against a local server with `WEBHOOK_SIGNING_SECRET` set and `WEBHOOK_ALLOWED_ORIGINS=https://test.1ink.us`:

| Request | Status | Error code |
|---------|--------|------------|
| `POST /upload-token`, no Origin | 403 | `origin_not_allowed` |
| `POST /upload-token`, foreign Origin | 403 | `origin_not_allowed` |
| `POST /upload-token`, bad action | 400 | `unsupported_action` |
| `POST /upload-token`, allowed Origin | 200 | token, `expires_in: 60` |
| `POST /image-effects`, no Authorization | 401 | `missing_token` |
| `POST /image-effects`, tampered signature | 403 | `token_mismatch` |
| `POST /image-effects`, wrong name | 403 | `token_mismatch` |
| `POST /image-effects`, first use | 503 | `storage_unavailable` (no bucket) |
| `POST /image-effects`, replay | 401 | `token_already_used` |

- Replay protection holds. The nonce is consumed before the bucket check, so a token is burned even when the write then fails with 503. The client has to request a new token. This is expected, but it should be documented.
- Shader read endpoints: `GET /api/shaders` returns 500 (`Failed to list shaders: 'NoneType' object has no attribute 'blob'`) without GCS. It should return a 503 with a clear message. `GET /api/shaders/categories` returns 200 without GCS. `GET /api/library` returns 200 with `[]`.
- The frontend does not read `/api/shaders` for its lists. It loads static files from `/shader-lists/` plus a list file name. 14 files are generated by the build.

## 4. Deploy path

- Not run. Reasons:
  - Credentials: `tools/deploy/deploy_credentials.py` needs `DEPLOY_PASS` or `DEPLOY_KEY` (aliases `FTP_PASS`, `SHADER_SYNC_PASSWORD`, `FTP_KEY`), or an SSH key at `~/.ssh/id_ed25519` or `~/.ssh/id_rsa`.
  - `DEPLOY_TOKEN` is not read by any script in `tools/deploy`. It appears only in `reports/release-3/STATE_OF_THE_APP.md`.
  - A real preview deploy attempt was blocked by the sandbox's bash permissions. I did not retry it.
  - `npm run sync:shaders` was not run. It uploads to the storage API.
  - `app-smoke.yml` was not dispatched. There is no workflow-dispatch tool here, and the REST dispatch needs a token this environment does not expose.
- Dry run that needs no credentials: `python3 tools/deploy/deploy_app_only.py --target preview --dry-run` exits 0. Plan: 2,893 files, 138.4 MiB, 2,890 new, 3 always-upload, 0 skipped, delete n/a.
- Deploy tests: `test_deploy_credentials.py` and `test_deploy_dry_run.py`, 14 passed.
- Fix in this PR: `tools/deploy/README.md` lists the accepted credential keys, the lookup order, the error message, and states that `DEPLOY_TOKEN` is ignored.

## 5. CI

Source: the public Actions page (`github.com/ford442/image_video_effects/actions`), first 24 runs, snapshot 2026-11-28. The REST API was rate-limited from the sandbox.

| Workflow | Latest run | Conclusion | Notes |
|----------|-----------|------------|-------|
| `ci.yml` (CI) | #3477, 2026-11-28 | FAILURE | Every run from #3464 (11-21) to #3477 failed. |
| `app-smoke.yml` | #13, 2026-11-22 | SUCCESS | Last green run. Manual or PR trigger. |
| `wasm.yml` (WASM R&D) | #49, 2026-11-23 | FAILURE | PR trigger. |
| `thumbnail-coverage-status.yml` | #18, 2026-11-23 | FAILURE | |
| `generate-thumbnails.yml`, `gpu-required.yml`, `thumbs-capture-farm.yml` | — | not in window | Manual dispatch. Not checked. |

Jobs in `ci.yml` run #3477:

| Job | Result |
|-----|--------|
| `test` | FAILURE |
| `lint` | success |
| `wgsl-precommit-gate` | success |
| `catalog-consistency-audit` | success |
| `storage-manager-tests` | success |
| `thumbnail-coverage` | warning |

Blocker: `test` fails at `src/renderer/webgpu/physicsLabSet2.test.ts:236`. Commit `597b0448` (batch-58, 2026-11-22) added `let satiation = 1.0 / (1.0 + c.r * 0.35);` and changed the deposit line in `public/shaders/physarum-agents-step.wgsl` to `dep * satiation`. The test pins the exact string, so it fails. `satiation` depends only on `c`, the texel's own trail, so the test's invariant still holds. This PR updates the expected string and keeps the invariant comment. Reviewers should confirm the shader change is intended.

Required checks: not verified. Branch protection returned 403 to the unauthenticated API, and the GitHub MCP toolset does not expose branch protection. Merges have continued since CI went red on 11-21, which suggests `ci.yml` is not enforced by branch protection. This is an inference, not a verified fact.

## Blockers

1. `ci.yml` `test` job failing on `main` since 11-22. Fixed in this PR.

## Non-blocking

- Lint is at its ceiling: 100 warnings against a `--max-warnings 100` gate. Any new warning fails it.
- `verify:shaders` rewrites 13 tracked report files and `public/shader-search-index.json`. Commit them or make the gates read-only in CI.
- Orphan audit prints `[FAIL]` for a non-blocking condition.
- `GET /api/shaders` returns 500 instead of 503 without storage.
- Shader upload tokens are burned on `storage_unavailable`.
- The storage_manager README does not say to run the app from the repo root.
- Deploy credentials are not available here. The preview deploy and the app-smoke dispatch need a maintainer with credentials.

## Changes in this PR

- `docs/reports/pipeline_report_2026-11-28.md` (this file).
- `tools/deploy/README.md` (new): credential keys, lookup order, `DEPLOY_TOKEN` note.
- `src/renderer/webgpu/physicsLabSet2.test.ts`: expected deposit string updated to `dep * satiation`. Invariant comment kept.
