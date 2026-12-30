# Release runbook

Production: `https://test.1ink.us/image_video_effects` · Preview: `…/image_video_effects-preview`.

## Build identity
Every `vite build` writes `build/version.json` (`sha`, `tag`, `dirty`, `builtAt`) and a
`<meta name="pixelocity-commit">` tag (`scripts/vite/buildVersionPlugin.ts`).
`GIT_SHA` / `GIT_TAG` override the git lookup. Check a live site:

```bash
npm run verify:live-sha -- https://test.1ink.us/image_video_effects v1.2.3
```

## Cutting a release
1. Freeze `main`. `git tag v<x.y.z>-rc.1 && git push origin v<x.y.z>-rc.1`.
2. `bash tools/deploy/deploy_tag.sh v<x.y.z>-rc.1 preview` (clean worktree, `npm ci`, build, upload, SHA check).
3. Smoke against preview: `PLAYWRIGHT_BASE_URL=<preview url> npm run test:engine2:smoke` + manual pass.
   Headers (rules in `public/.htaccess`):

   ```bash
   U=<preview url>
   JS=$(curl -s $U/asset-manifest.json | grep -o 'static/js/main-renderer[^"]*')
   for f in "" version.json shaders/liquid.wgsl wasm/pixelocity_wasm.wasm wasm/wasm_bridge.js "$JS"; do
     echo "== /$f"; curl -sI "$U/$f" | grep -i 'cross-origin\|cache-control'
   done
   ```

   Every response has both `cross-origin-*` headers. `cache-control` is `no-cache, no-store, …` for `/`,
   `no-cache` for `.json`, `.wgsl` and `wasm/*` (their names do not change between deploys), and
   `…, immutable` for the hashed `static/` file.
4. Release notes: features, shader count (`npm run verify:catalog-counts`), fixes, known limits (WebGPU required).
5. Tag `v<x.y.z>` on the RC commit, publish the GitHub Release.
6. `bash tools/deploy/deploy_tag.sh v<x.y.z> prod` — sets `SHADER_LIST_BASE_URL`, `build.sh`
   fails if `.htaccess` is missing, syncs shaders, verifies the live SHA.

## Rollback
One command, previous tag:

```bash
bash tools/deploy/deploy_tag.sh v<previous> prod
```

Each run also leaves `build-<tag>.tar.gz` in the repo root as an archived bundle.
Rehearse on preview first: `bash tools/deploy/deploy_tag.sh v<previous> preview`.
