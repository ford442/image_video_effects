# COMMON — sonnet/batch-58 (nebula forge, parallax, mycelium, gabor, vignette bloom, VHS, accretion, lotus, glass labyrinth, supernova)

Worktree: `/root/iv-sonnet-batch-58` (branch `sonnet/batch-58`, from origin/main 01729b40). Law: `docs/SHADER_UPGRADE_BATCH.md` §0–§12. Notes dir: `agents/swarm-outputs/claude-2026-11-28-sonnet-batch-58/` (gitignored; coordinator uses `git add -f`). `node_modules` is symlinked; `agents/mr*.mjs` are gitignored harness copies.

User's message was only the ten ids. All ten already have an `Ideas:` line (2nd+ pass for every file; KEEP VERBATIM = everything already on that line and in the header).

## HEAD baseline (coordinator; 384x224, 30 frames, tEnd 4 s, defaults, mouse 0.5,0.5 up, audio 0.3,0.2,0.1; image files use the thumbnail scene + synthetic depth)

`<scratch>` = `/tmp/claude-0/-root-image-video-effects/cd1e35b9-dcb4-486b-98a6-07aabc40708f/scratchpad`.
HEAD copies (with prelude): `<scratch>/headsrc/<id>.wgsl`; renders (rgb | over-white | alpha panels, storage rows unflipped): `<scratch>/head/<id>.png`; sheet `<scratch>/head_sheet.png` (gen rows flipped as the app shows them).

| fork | id (public/shaders/<id>.wgsl) | defaults p1..p4 | meanL / meanA / frameMs | what the coordinator SAW (verify, do not trust) |
|---|---|---|---|---|
| A | gen-crystalline-nebula-weaver-forge | .5,.5,.5,.5 | .169/.243/370 | reads as a cloud of tiny beads; small bright core disc |
| A | gen-chromodynamic-glass-labyrinth | 2,1.5,.05,0 | .251/.732/362 | reads well; some speckle in deep holes |
| B | gen-biomechanical-neural-mycelium | .5,.5,.5,0 | .152/.362/411 | thin strands look aliased / broken (unconverged steps?) |
| B | neural-raymarcher-gabor (image) | .5,.5,.5,0 | .331/.341/414 | photo-like with Gabor colouring; two thin ellipse outlines (synthetic depth discs?) |
| C | gen-astral-plasma-accretion-forge | .5,.3,.5,.7 | .036/.039/141 | almost black; the whole disk sits at the screen edge, only half visible. Mouse (0.5,0.5, up) path uses an auto orbit at t=4 — check framing over many t |
| C | supernova-core | .3,.5,.4,.2 | .078/.121/243 | grey/monochrome; rectangular discontinuity at left (atan2 seam?); keeps a spring in `extraBuffer[133..134]` which the engine zeroes every frame |
| D | parallax_depth_layers (image) | .5,.5,.3,.2 | .336/.486/149 | reads as the photo in layers |
| D | soft-vignette-bloom (image) | .5,.4,.3,.6 | .140/1.0/229 | default vignette blacks out most of the frame; alpha mean 1.0 |
| E | vhs-chroma-bleed (image) | .5,.2,.3,1 | .373/1.0/23 | heavy line noise at default; params are raw ranges (Chroma 0..2, Noise 0..0.8, Bleed 0..3) |
| E | gen-neon-lotus | .4,.5,.3,.4 | .080/.143/83 | a small flat green disc; petals barely read as a lotus |

## Engine facts (verified in earlier batches)
- `plasmaBuffer` gets ONLY index 0. Audio = `plasmaBuffer[0].xyz`; never `config.y` (= rippleCount) / `zoom_config.x` (= time).
- `extraBuffer[0..2]` bass/mid/treble, `[3]` reserved, `[4]` historyHead, `[5..132]` FFT bins (engine-owned, read-only; reading them as parameters is a bug). `[133..255]` is zeroed every frame (full 256-float write), so NO persistent state there — a spring kept there never persists.
- `ripples[i]` = (x, y, startTime, 0); `.w` is always 0; count = `u.config.y`.
- `u.zoom_config` = (time, mouseX, mouseY, mouseDown); mouse y is top-down.
- Generative input mode presents storage row 0 at the screen BOTTOM; harness PNGs are unflipped. For `gen-*` / generative shaders view PNGs flipped vertically (PIL `ImageOps.flip`), gravity points to LOW storage rows, and a pointer effect acts at shader row `1 - mouse.y`. Do NOT "fix" a correct y orientation. Image-mode files: no flip.
- C is a copy of last frame's A (exact `textureLoad` only).

## Failure checklist (every file, before writing a card)
1. Display ACES present, fed non-negative input; never tone-map stored raw state; never double tone-map.
2. Audio claim true; no dead audio paths.
3. A write / C read consistent; zero-C early return; state texels read as colour.
4. No writes to extraBuffer[0..132]; no state relied on in [133..255]; engine slots not read as parameters.
5. B: do not start using it.
6. `pow(negative, n)`; `ripples[i].w`; `fract(uv.x*resX)` (always 0.5); atan2 seams; camera inside geometry; alpha hardcoded 1.0; dead / saturated / shared sliders (sweep each of the four 0→max and report % pixels moved); `fwidth`/`dpdx`; unconverged ray-march steps shaded as hits (speckle); NaN.
Defect fixes are **rescues**: prove on HEAD (vary the input), list them, state loudly if the default picture changes (pixel % + meanL). A rescue-only change does not bump `Upgraded:`.

## §12.2 row ownership (a row appears on at most one file; domain-native non-§12.2 ideas need no claim and are preferred)
- A: Over-relaxed sphere tracing, SDF curvature, Orbit trap, Thin-film (only if already thin-film), Snell
- B: Additive domain twist, Structure-tensor orientation, Golden-angle layout
- C: Rayleigh / blackbody, Henyey–Greenstein, Soft inverse-square
- D: cos⁴ vignetting, Airy disc, Lens-flare ghosts, Energy-conserving bloom, Wallis, Guided filter, Brown–Conrady, Anti-halo
- E: Dropout bursts, Sync-pulse timing, Field interlace, Chroma delay line, Schmitt lock, Surface tension, Fresnel–Schlick, Thin-film is NOT for E
Rows already in a file at HEAD stay and need no claim. Frame-hash strobing, generic spring/ripple overlays, IQ palettes as the whole look: rejected. No new springs. Pointer/clicks only where the file already owns them.

## Per fork, in this order
1. Read each of your files + its JSON in full. Look at the HEAD render. Run the checklist; vary sliders / mouse / audio / time to find HEAD defects.
2. Write `BRIEFS-fork<X>.md`: Idea Card per shader + §12.1 interrogation answers (tactics 1,2,3,6) + formula admission — BEFORE any WGSL edit.
3. Implement 2 (max 3) NEW native ideas per shader in the existing main path, `// ── Idea n: …` comment at each. Ideas must be VISIBLE at defaults (report the pixel % each idea moves on its own, by disabling it). Saved `params` byte-exact. Keep A packing and state it. Clamp before `aces()`.
4. Header: keep every existing `Ideas:` item, append `, 2026-11-28` to `Upgraded:` and the new idea names to `Ideas:`.
5. JSON: append to `description` only when visible behaviour changed; `features` tags only when true; never touch `params`; `x-meta.upgrade.params` additive only.
6. Write `NOTES-fork<X>.md`.

## Verify (SwiftShader; no visual-QA claim)
- Render: `node agents/mr_wide.mjs <wgsl> <out.png> <WxH> <frames> <tEnd> <p1,p2,p3,p4> <mx,my,down> <bass,mid,treb>`; env `SRC=img SCENE=public/fixtures/thumbnail-scene.png` for image files, `T0`, `MPATH`, `RIPPLES='x,y,t,0;…'` (3rd value is written as-is into ripple.z = absolute start time), `NODEPTH`, `SHIFT`, `RAW=<file>` (float dump). `agents/mrb.mjs` with `AUDX=<fftval>` also writes extraBuffer[0..2] + FFT bins. W*16 must be a multiple of 256 (384 and 512 work). Give a path under `<scratch>/headsrc/` for HEAD (prelude sits next to it) and `public/shaders/` for new. Compare HEAD vs NEW side by side at defaults AND exercised sliders/mouse/audio, ≥2 times; check NaN, not blank/saturated.
- Time: `node agents/mr_ab.mjs <size> <cycles> <params> <mouse> <audio> <HEAD.wgsl> <NEW.wgsl>` (`SRC=img` env for image files). ≥4 rounds, ratio of min/p25. Cap ≤ ~1.3× HEAD; trim if over. Box is shared (load ~8-10 before this batch started); coordinator re-times borderline files.
- Gates per file: `python3 scripts/wgsl_precommit_gate.py --files public/shaders/<id>.wgsl`; `node scripts/verify-naga-wasm.mjs --files public/shaders/<id>.wgsl`; `python3 scripts/audit_dead_sliders.py --files <id>`; `npm run audit:extrabuffer`.

## Do NOT
Commit, push, `git stash`, `checkout`, `reset`; touch another fork's files or shared generated files (shader lists, search index, `reports/`, `src/contracts/*`, ledger) — coordinator does those. If a gate command regenerates `reports/*`, leave it. No new params or ids. Work ONLY in `/root/iv-sonnet-batch-58` and your scratch dir `<scratch>/<fork letter lowercase>/` (shell cwd resets to the main checkout `/root/image_video_effects`, which belongs to another session: use absolute paths or `cd /root/iv-sonnet-batch-58 && …` in every call). `pkill` only with `"[p]attern"` naming your own scratch files. Do not re-delegate to other agents.

## Report back (≤ 25 lines)
Per shader: ideas (one line each, with formula row if any), rescues (and the proof on HEAD), A packing, diff-vs-HEAD pixel %, meanL before → after, timing ratio, gates N/N, anything unverified and any open call for the user.
