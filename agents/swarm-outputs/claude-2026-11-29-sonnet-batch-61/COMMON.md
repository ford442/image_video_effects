# COMMON — sonnet/batch-61 (radial RGB, chroma + shatter, julia, flare, koch)

Worktree: `/root/iv-sonnet-batch-61` (branch `sonnet/batch-61`, from origin/main 2cc2164c). Law: `docs/SHADER_UPGRADE_BATCH.md` §0–§12. Notes dir: `agents/swarm-outputs/claude-2026-11-29-sonnet-batch-61/` (gitignored; coordinator uses `git add -f`). `node_modules` is symlinked; `agents/mr*.mjs` are gitignored harness copies.

User's message: the ten ids, "radial RGB, chroma and shatter, julia, flare, koch snowflake; optical-flow-tracer only needs ACES". All ten already have an `Upgraded:` header (2nd+ pass; KEEP VERBATIM = everything already in the header's Ideas/Upgrade notes). `optical-flow-tracer` is the coordinator's file: no fork touches it.

## HEAD baseline (coordinator; 384x224, 30 frames, mouse 0.5,0.5 up, audio 0.3,0.2,0.1; image files use the thumbnail scene + synthetic 0=near depth)

`<scratch>` = `/tmp/claude-0/-root-image-video-effects/584304e1-8e65-4a5a-a4a6-5964efbc7b1d/scratchpad`.
HEAD copies (prelude sits next to them): `<scratch>/headsrc/<id>.wgsl`; renders `<scratch>/head/<id>_t{4,17}.png` (panels: rgb | over-white | alpha; storage rows unflipped). Sheets `<scratch>/head_sheet_{1,2}.png` (gen rows flipped).

| fork | id (public/shaders/<id>.wgsl) | JSON dir | p1..p4 | meanL / meanA (t=4) | what the coordinator SAW (verify, do not trust) |
|---|---|---|---|---|---|
| A | radial-rgb | distortion | .5,.5,0,.3 | .354/.824 | reads well as a lensed photo with heavy vignette |
| A | anamorphic-flare | interactive-mouse | .5,.5,0,0 | .552/1.0 | blue streak + a spiral/curved spoke web radiating from the pointer over the whole frame; alpha 1 everywhere |
| B | magnetic-chroma | image | .5,.3,.3,.2 | .441/.813 | RGB split over the whole frame + small lens disc at pointer |
| B | crystalline-shatter | image | .4,.5,.4,.6 | .441/1.0 | Voronoi shards, reads well; alpha 1 everywhere |
| C | hyperbolic-dreamweaver-julia | advanced-hybrid | .5,.5,.5,.5 | .146/.079 | dim photo inside an ellipse, black outside; the Julia body is a tiny speck in the middle |
| C | volumetric-depth-zoom (params range 0..4 / 0..2) | interactive-mouse | 1,.8,.5,.8 | .425/.373 | concentric ring moiré over the frame; stair-stepped bands at t=17 |
| D | gen-singularity-forge-blackbody | advanced-hybrid | .5,.5,.5,.5 | .50/.52 | a blown-out white blob in grey haze; almost no disk / jet structure survives |
| D | gen-luminescent-singularity-loom | generative | .5,.5,.5,0 | .40/.56 | salt-and-pepper speckle round the lens and in alpha (unconverged march?); mirrored composition |
| E | gen-koch-snowflake-storm | generative | .5,.5,.5,.5 | .886/.073 | nearly flat white frame (stdL .027) with three small pale flakes: looks washed out. Check hard |

Check each JSON for its real param defaults; use them if they differ from the table.

## Engine facts (verified in earlier batches)
- `plasmaBuffer` gets ONLY index 0. Audio = `plasmaBuffer[0].xyz`; never `config.y` (= rippleCount) / `zoom_config.x` (= time).
- `extraBuffer[0..2]` bass/mid/treble, `[3]` reserved, `[4]` historyHead, `[5..132]` FFT bins (engine-owned, read-only; reading them as parameters is a bug). `[133..255]` is zeroed every frame (full 256-float write), so NO persistent state there — a spring kept there never persists.
- `ripples[i]` = (x, y, startTime, 0); `.w` is always 0; count = `u.config.y`.
- `u.zoom_config` = (time, mouseX, mouseY, mouseDown); mouse y is top-down.
- Generative input mode presents storage row 0 at the screen BOTTOM; harness PNGs are unflipped. For `gen-*` / generative files view PNGs flipped vertically (PIL `ImageOps.flip`), gravity points to LOW storage rows, and a pointer effect acts at shader row `1 - mouse.y`. Do NOT "fix" a correct y orientation. Image-mode files: no flip, mouse maps directly. For an advanced-hybrid file decide which mode it runs in from its JSON category before judging.
- C is a copy of last frame's A (exact `textureLoad` only).
- App depth is **0 = near, 1 = far** (`agents/mr_wide.mjs` / `mrb.mjs` here already generate that).

## Failure checklist (every file, before writing a card)
1. Display ACES present, fed non-negative input; never tone-map stored raw state; never double tone-map.
2. Audio claim true; no dead audio paths.
3. A write / C read consistent; zero-C early return; state texels read as colour.
4. No writes to extraBuffer[0..132]; no state relied on in [133..255]; engine slots not read as parameters.
5. B: do not start using it.
6. `pow(negative, n)`; `ripples[i].w`; `fract(uv.x*resX)` (always 0.5); atan2 seams; camera inside geometry; alpha hardcoded 1.0; dead / saturated / shared sliders (sweep each of the four across its JSON min→max and report % pixels moved); `fwidth`/`dpdx`; unconverged ray-march steps shaded as hits (speckle); NaN.
Defect fixes are **rescues**: prove on HEAD (vary the input), list them, state loudly if the default picture changes (pixel % + meanL). A rescue-only change does not bump `Upgraded:`.

## §12.2 row ownership (a row appears on at most one file; domain-native non-§12.2 ideas need no claim and are preferred)
- A: Airy disc, Lens-flare ghosts, Energy-conserving bloom, cos⁴ vignetting, Brown–Conrady, Anti-halo
- B: Fresnel–Schlick, Snell, Cauchy dispersion, Structure-tensor orientation, Paper granulation
- C: Orbit trap, Smooth iteration count, Step-count AO, SDF curvature, Over-relaxed sphere tracing, Fold count as material
- D: Rayleigh / blackbody, Henyey–Greenstein, Soft inverse-square, Beer–Lambert, Additive domain twist
- E: Golden-angle layout, Wallis, Boussinesq buoyancy
Rows already in a file at HEAD stay and need no claim. Frame-hash strobing, generic spring/ripple overlays, IQ palettes as the whole look: rejected. No new springs. Pointer/clicks only where the file already owns them.

## Per fork, in this order
1. Read each of your files + its JSON in full. Look at the HEAD render. Run the checklist; vary sliders / mouse / audio / time to find HEAD defects.
2. Write `BRIEFS-fork<X>.md`: Idea Card per shader + §12.1 interrogation answers (tactics 1,2,3,6) + formula admission — BEFORE any WGSL edit.
3. Implement 2 (max 3) NEW native ideas per shader in the existing main path, `// ── Idea n: …` comment at each (continue the file's numbering). Ideas must be VISIBLE at defaults (report the pixel % each idea moves on its own, by disabling it). Saved `params` byte-exact. Keep A packing and state it. Clamp before `aces()`.
4. Header: keep every existing `Ideas:` item, append `, 2026-11-29` to `Upgraded:` and the new idea names to `Ideas:` (add an `Ideas:` line if the file has only the dated variant).
5. JSON: append to `description` only when visible behaviour changed; `features` tags only when true; never touch `params`; `x-meta.upgrade.params` additive only.
6. Write `NOTES-fork<X>.md`.

## Verify (SwiftShader; no visual-QA claim)
- Render: `node agents/mr_wide.mjs <wgsl> <out.png> <WxH> <frames> <tEnd> <p1,p2,p3,p4> <mx,my,down> <bass,mid,treb>`; env `SRC=img SCENE=public/fixtures/thumbnail-scene.png` for image files, `T0`, `MPATH`, `RIPPLES='x,y,t,0;…'` (3rd value is written as-is into ripple.z = absolute start time), `NODEPTH`, `SHIFT`, `RAW=<file>` (float dump). `agents/mrb.mjs` with `AUDX=<fftval>` also writes extraBuffer[0..2] + FFT bins. W*16 must be a multiple of 256 (384 and 512 work). Give a path under `<scratch>/headsrc/` for HEAD and `public/shaders/` for new. Compare HEAD vs NEW side by side at defaults AND exercised sliders/mouse/audio, ≥2 times; check NaN, not blank/saturated. LOOK at your PNGs (and 3-4x crops): numeric gates have passed artefacts before (hard cut-outs, white scribbles, clipped glow blobs, moiré, woven-net banding, confetti facets).
- Time: `node agents/mr_ab.mjs <size> <cycles> <params> <mouse> <audio> <HEAD.wgsl> <NEW.wgsl>` (`SRC=img` env for image files; read the script header). ≥4 rounds, ratio of min/p25, include a HEAD-vs-HEAD-copy control. Cap ≤ ~1.3× HEAD; trim if over. Box is shared; coordinator re-times borderline files.
- Gates per file: `python3 scripts/wgsl_precommit_gate.py --files public/shaders/<id>.wgsl`; `node scripts/verify-naga-wasm.mjs --files public/shaders/<id>.wgsl`; `python3 scripts/audit_dead_sliders.py --files <id>` (check its "scanned N" is not 0); `npm run audit:extrabuffer`.

## Do NOT
Commit, push, `git stash`, `checkout`, `reset`; touch another fork's files or shared generated files (shader lists, search index, `reports/`, `src/contracts/*`, ledger) — coordinator does those. If a gate command regenerates `reports/*`, leave it. No new params or ids. Work ONLY in `/root/iv-sonnet-batch-61` and your scratch dir `<scratch>/<fork letter lowercase>/` (shell cwd resets to the main checkout `/root/image_video_effects`, which is on another branch: use absolute paths or `cd /root/iv-sonnet-batch-61 && …` in every call). Other sessions are running on this box: `pkill` only with `"[p]attern"` naming your own scratch files. Do not re-delegate to other agents.

## Report back (≤ 25 lines)
Per shader: ideas (one line each, with formula row if any), rescues (and the proof on HEAD), A packing, diff-vs-HEAD pixel %, meanL before → after, timing ratio, gates N/N, anything unverified and any open call for the user.
