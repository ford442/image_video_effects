# .swarm-state.md — Make main CI green: search index, smoke page error, stage pacing spec
branch: fix/main-ci-green
base: origin/main cba147d
baseline (before work): tsc ok; lint 0 err / 100 warn; vitest 248 files / 2368 passed / 1 skipped; build ok but leaves public/shader-search-index.json modified; main 317.71 KiB gzip / 325; app-smoke passes only while storage.1ink.us answers; stage-output-b2 pacing (worker) fails

## milestones
- [x] M1 search index: kept committed, now bot-owned; deterministic output; rebuilt on main by regenerate-generated-files.yml
- [x] M2 page error: found (uncaught EncodingError from img.decode() when the boot image cannot load); worker backend throws an Error naming the URL; smoke spec never prints an empty page error
- [ ] M2b the rejection itself is still uncaught: `void handleNewRandomImage()` in src/hooks/useShaderBoot.ts (needs approval, src/hooks was outside this task's allowed files)
- [x] M3 stage pacing spec: SwiftShader's rAF is too irregular for the pacer's 500 ms / 100 ms limits; the spec ticks the stage from a 12 Hz timer, no skip

## last verify
See the table in the PR description.

## known issues
- app-smoke goes red again whenever the media host fails, until M2b lands.
- The stage-output specs run in no workflow, only locally (`npm run test:engine2`).
- Shader-batch merges can still break hand-edited shared JSON (reports/thumbnail_deferrals.json did not parse after #1938).

## next step
Decide on M2b; merge; check that the first regenerate run on main commits public/shader-search-index.json.
