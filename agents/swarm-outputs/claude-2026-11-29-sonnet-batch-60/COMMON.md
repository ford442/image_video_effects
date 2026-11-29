# COMMON — sonnet/batch-60 (crystals, storms, tesseract, quaternion julia)

Worktree: `/root/iv-sonnet-batch-60` (branch `sonnet/batch-60`, from origin/main 8e71c5b4). Law: `docs/SHADER_UPGRADE_BATCH.md` §0–§12. Notes dir: `agents/swarm-outputs/claude-2026-11-29-sonnet-batch-60/` (gitignored; coordinator uses `git add -f`). `node_modules` is symlinked; `agents/mr*.mjs` are gitignored harness copies.

User's message was only the ten ids. All ten already have an `Upgraded:` header (2nd+ pass for every file; KEEP VERBATIM = everything already in the header's Ideas/Upgrade notes).

## HEAD baseline (coordinator; 384x224, 30 frames, defaults, mouse 0.5,0.5 up, audio 0.3,0.2,0.1; image files use the thumbnail scene + synthetic depth; temporal file uses mr_hist 256, 40 frames)

`<scratch>` = `/tmp/claude-0/-root-image-video-effects/407b7d12-de2b-4f3e-a069-9a4f2cbbc685/scratchpad`.
HEAD copies (prelude sits next to them): `<scratch>/headsrc/<id>.wgsl`; renders `<scratch>/head/<id>_t{4,17}.png` (rgb | over-white | alpha panels, storage rows unflipped; hist file: source | rgb | over-white | alpha). Sheets `<scratch>/head_sheet_{1,2}.png` (gen rows flipped as the app shows them).

| fork | id (public/shaders/<id>.wgsl) | harness defaults p1..p4 | meanL / meanA (t=4) | what the coordinator SAW (verify, do not trust) |
|---|---|---|---|---|
| A | gen-cyber-organic-void-mycelium-pulsar | 1.0,1.5,0.5,0.8 | .115/.702 | dark lattice; a hard vertical seam + radial spokes at right (atan2 / repetition seam?); tiny white holes in the over-white panel |
| A | gen-radiant-quantum-crystalline-forge | .5,1,.8,.5 | .313/.164 | a pale cream blob of beads, nearly white, low contrast; alpha looks very low for a solid body |
| B | gen-magnetic-storm | .4,.3,.4,.4 | .35/.294 | busy field-line moiré / aliasing across the frame |
| B | tornado-vortex | .5,.5,.4,.3 | .067/.003 | almost black: one thin ring and a bright dot, NO visible tornado; alpha ~0. Check hard for a defect (many t, sliders) |
| C | crystal-mosaic (image) | .5,.3,.3,.5 | .409/.973 | reads well as a tile mosaic |
| C | tesseract-fold (image; JSON sits in shader_definitions/image/) | .5,.5,.5,.5 | .324/.276 | reads well; dense folded rosette |
| D | crystal-illuminator (image) | .5,.3,.6,.8 | .307/.372 | faceted Voronoi glass, reads well, somewhat dark |
| D | crystal-refraction (image) | .5,.4,.5,.5 | .369/.111 | one stone centred on the photo; facets very faint at defaults |
| E | spec-quaternion-julia | .4,.3,.5,.5 | .007/.151 | tiny fractal in a black frame (default framing) |
| E | temporal-frequency-decomposition (image, history ring) | .25,.6,.17,.8 | .248/.331 | photo with glow on moving parts |

Check each JSON for its real param defaults; use them if they differ from the table.

## Engine facts (verified in earlier batches)
- `plasmaBuffer` gets ONLY index 0. Audio = `plasmaBuffer[0].xyz`; never `config.y` (= rippleCount) / `zoom_config.x` (= time).
- `extraBuffer[0..2]` bass/mid/treble, `[3]` reserved, `[4]` historyHead, `[5..132]` FFT bins (engine-owned, read-only; reading them as parameters is a bug). `[133..255]` is zeroed every frame (full 256-float write), so NO persistent state there — a spring kept there never persists.
- `ripples[i]` = (x, y, startTime, 0); `.w` is always 0; count = `u.config.y`.
- `u.zoom_config` = (time, mouseX, mouseY, mouseDown); mouse y is top-down.
- Generative input mode presents storage row 0 at the screen BOTTOM; harness PNGs are unflipped. For `gen-*` / generative-category shaders view PNGs flipped vertically (PIL `ImageOps.flip`), gravity points to LOW storage rows, and a pointer effect acts at shader row `1 - mouse.y`. Do NOT "fix" a correct y orientation. Image-mode files: no flip, mouse maps directly.
- C is a copy of last frame's A (exact `textureLoad` only).
- App depth is **0 = near, 1 = far**. The harness synthetic depth is the OPPOSITE way round: invert it (private harness copy) before judging fog / DOF / parallax order.
- History ring (binding 13): at most 8 layers, may be 4 or 1; wrap by `textureNumLayers`, age 0 = live frame. The ring holds this shader's own OUTPUTS.

## Failure checklist (every file, before writing a card)
1. Display ACES present, fed non-negative input; never tone-map stored raw state; never double tone-map.
2. Audio claim true; no dead audio paths.
3. A write / C read consistent; zero-C early return; state texels read as colour.
4. No writes to extraBuffer[0..132]; no state relied on in [133..255]; engine slots not read as parameters.
5. B: do not start using it.
6. `pow(negative, n)`; `ripples[i].w`; `fract(uv.x*resX)` (always 0.5); atan2 seams; camera inside geometry; alpha hardcoded 1.0; dead / saturated / shared sliders (sweep each of the four across its JSON min→max and report % pixels moved); `fwidth`/`dpdx`; unconverged ray-march steps shaded as hits (speckle); NaN.
Defect fixes are **rescues**: prove on HEAD (vary the input), list them, state loudly if the default picture changes (pixel % + meanL). A rescue-only change does not bump `Upgraded:`.

## §12.2 row ownership (a row appears on at most one file; domain-native non-§12.2 ideas need no claim and are preferred)
- A: Over-relaxed sphere tracing, SDF curvature, Additive domain twist, Golden-angle layout
- B: Rayleigh / blackbody, Henyey–Greenstein, Soft inverse-square, Boussinesq buoyancy
- C: Structure-tensor orientation, Anti-halo, cos⁴ vignetting, Paper granulation, Brown–Conrady
- D: Cauchy dispersion, Airy disc, Lens-flare ghosts, Snell, Fresnel–Schlick, Thin-film (only if already thin-film), Energy-conserving bloom
- E: Smooth iteration count, Step-count AO, Orbit trap, Guided filter, Wallis, Schmitt lock
Rows already in a file at HEAD stay and need no claim. Frame-hash strobing, generic spring/ripple overlays, IQ palettes as the whole look: rejected. No new springs. Pointer/clicks only where the file already owns them.

## Per fork, in this order
1. Read each of your files + its JSON in full. Look at the HEAD render. Run the checklist; vary sliders / mouse / audio / time to find HEAD defects.
2. Write `BRIEFS-fork<X>.md`: Idea Card per shader + §12.1 interrogation answers (tactics 1,2,3,6) + formula admission — BEFORE any WGSL edit.
3. Implement 2 (max 3) NEW native ideas per shader in the existing main path, `// ── Idea n: …` comment at each (continue the file's numbering). Ideas must be VISIBLE at defaults (report the pixel % each idea moves on its own, by disabling it). Saved `params` byte-exact. Keep A packing and state it. Clamp before `aces()`.
4. Header: keep every existing `Ideas:` item, append `, 2026-11-29` to `Upgraded:` and the new idea names to `Ideas:` (add an `Ideas:` line if the file has only the dated variant).
5. JSON: append to `description` only when visible behaviour changed; `features` tags only when true; never touch `params`; `x-meta.upgrade.params` additive only.
6. Write `NOTES-fork<X>.md`.

## Verify (SwiftShader; no visual-QA claim)
- Render: `node agents/mr_wide.mjs <wgsl> <out.png> <WxH> <frames> <tEnd> <p1,p2,p3,p4> <mx,my,down> <bass,mid,treb>`; env `SRC=img SCENE=public/fixtures/thumbnail-scene.png` for image files, `T0`, `MPATH`, `RIPPLES='x,y,t,0;…'` (3rd value is written as-is into ripple.z = absolute start time), `NODEPTH`, `SHIFT`, `RAW=<file>` (float dump). `agents/mrb.mjs` with `AUDX=<fftval>` also writes extraBuffer[0..2] + FFT bins. `agents/mr_hist.mjs` (see its header) for the history-ring file, `agents/mr_ab_hist.mjs` to time it. W*16 must be a multiple of 256 (384 and 512 work). Give a path under `<scratch>/headsrc/` for HEAD and `public/shaders/` for new. Compare HEAD vs NEW side by side at defaults AND exercised sliders/mouse/audio, ≥2 times; check NaN, not blank/saturated. LOOK at your PNGs (and 3-4x crops): numeric gates have passed artefacts before (hard cut-outs, white scribbles, clipped glow blobs, moiré).
- Time: `node agents/mr_ab.mjs <size> <cycles> <params> <mouse> <audio> <HEAD.wgsl> <NEW.wgsl>` (`SRC=img` env for image files). ≥4 rounds, ratio of min/p25, include a HEAD-vs-HEAD-copy control. Cap ≤ ~1.3× HEAD; trim if over. Box is shared; coordinator re-times borderline files.
- Gates per file: `python3 scripts/wgsl_precommit_gate.py --files public/shaders/<id>.wgsl`; `node scripts/verify-naga-wasm.mjs --files public/shaders/<id>.wgsl`; `python3 scripts/audit_dead_sliders.py --files <id>`; `npm run audit:extrabuffer`.

## Do NOT
Commit, push, `git stash`, `checkout`, `reset`; touch another fork's files or shared generated files (shader lists, search index, `reports/`, `src/contracts/*`, ledger) — coordinator does those. If a gate command regenerates `reports/*`, leave it. No new params or ids. Work ONLY in `/root/iv-sonnet-batch-60` and your scratch dir `<scratch>/<fork letter lowercase>/` (shell cwd resets to the main checkout `/root/image_video_effects`, which belongs to another session with uncommitted work: use absolute paths or `cd /root/iv-sonnet-batch-60 && …` in every call). Other sessions are running on this box: `pkill` only with `"[p]attern"` naming your own scratch files. Do not re-delegate to other agents.

## Report back (≤ 25 lines)
Per shader: ideas (one line each, with formula row if any), rescues (and the proof on HEAD), A packing, diff-vs-HEAD pixel %, meanL before → after, timing ratio, gates N/N, anything unverified and any open call for the user.
