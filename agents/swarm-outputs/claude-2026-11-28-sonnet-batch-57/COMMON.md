# COMMON — sonnet/batch-57 (bismuth, ferrofluid, lotus, neural swarm and friends)

Worktree: `/root/iv-sonnet-batch-57` (branch `sonnet/batch-57`, from origin/main 82770e57). Law: `docs/SHADER_UPGRADE_BATCH.md` §0–§12. Notes dir: `agents/swarm-outputs/claude-2026-11-28-sonnet-batch-57/` (gitignored; coordinator uses `git add -f`). `node_modules` is symlinked; `agents/mr*.mjs` are gitignored harness copies.

User's message was only the ten ids; the one note was "gen-live-studio-tab (the ACES one)". Coordinator measurement: it is the ONLY one of the ten with no tone map in WGSL (header claims `upgraded-rgba` anyway; JSON `features` is `[]`). The other nine already have ACES, `plasmaBuffer` reads and A writes. All ten already have an `Ideas:` line (2nd+ pass for every file; KEEP VERBATIM = everything already on that line and in the header).

## HEAD baseline (coordinator; 384x224, 30 frames, tEnd 4 s, defaults, mouse 0.5,0.5 up, audio 0.3,0.2,0.1; image files use the thumbnail scene)

HEAD copies (with prelude): `<scratch>/headsrc/<id>.wgsl`; renders: `<scratch>/head/<id>.png`; sheet `<scratch>/head_sheet.png`. `<scratch>` = `/tmp/claude-0/-root-image-video-effects/68ac2eb4-cf72-4706-b425-a0efea807da2/scratchpad`.

| fork | id (public/shaders/<id>.wgsl) | defaults p1..p4 | meanL / meanA / frameMs | what the coordinator SAW (verify, do not trust) |
|---|---|---|---|---|
| A | gen-hyperdimensional-bismuth-lattice | .5,.5,.5,.5 | .204/.603/209 | crystal reads well |
| A | gen-symbiotic-bismuth-crystal-dragon-core | 1,3,.5,0 | .487/.843/120 | a huge flat cream/yellow capsule covers the middle of the frame |
| B | gen-aethereal-ferrofluid-chrono-core | .5,.6,.5,.8 | .157/.371/375 | confetti speckle round the silhouette; a hard white bar at left |
| B | gen-auroral-ferrofluid-monolith | .5,.8,.3,.9 | .344/.428/707 | monolith reads as white static noise |
| C | interactive_neural_swarm | .3,.5,.3,.5 | .082/.471/1291 | barely visible; neurons nearly absent; concentric rings dominate; reads `plasmaBuffer[1+i%8]` (never uploaded) and keeps a spring in zeroed `extraBuffer[133..137]` |
| C | gen-vitreous-quantum-lotus-singularity | 5,1.5,1.33,1 | .183/.218/86 | blocky square-edged petals |
| D | gemstone-fractures (image) | .4,.4,.1,.3 | .462/.496/28 | very busy dot field over the photo |
| D | gen-live-studio-tab (image) | .33,.67,.75,.15 | .285/.419/34 | no ACES; LIVE tally / waveform hard to find; JSON features empty |
| E | gen-brutalist-monument | .2,.5,.5,.5 | .091/.346/61 | nearly black; architecture invisible |
| E | gen-prismatic-cyber-chrono-void-tortoise | 1,1,1,1 | .159/.314/83 | reads reasonably |

Engine facts verified this session: `plasmaBuffer` gets ONLY index 0 (`audioDepth.ts` writePlasmaBuffer); `extraBuffer[0..2]` bass/mid/treble, `[3]` reserved, `[4]` historyHead, `[5..132]` FFT bins (read-only for shaders); `[133..255]` is zeroed every frame (full 256-float write), so no persistent state there. `ripples[i]` = (x, y, startTime, 0). Audio = `plasmaBuffer[0].xyz`; never `config.y` / `zoom_config.x`.

## Failure checklist (every file, before writing a card)
1. Display ACES present, fed non-negative input; never tone-map stored raw state; never double tone-map.
2. Audio claim true; no dead audio paths.
3. A write / C read consistent; zero-C early return; state texels read as colour.
4. No writes to extraBuffer[0..132]; no state relied on in [133..255]; engine slots not read as parameters.
5. B: do not start using it.
6. `pow(negative, n)`; `ripples[i].w`; `fract(uv.x*resX)`; upside-down uv / camera inside geometry; mouse y is top-down; alpha hardcoded 1.0; dead / shared sliders; `fwidth`/`dpdx`; unconverged ray-march steps shaded as hits (speckle); NaN.
Defect fixes are **rescues**: prove on HEAD (vary the input), list them, state loudly if the default picture changes (pixel % + meanL). A rescue-only change does not bump `Upgraded:`.

## §12.2 row ownership (a row appears on at most one file; domain-native non-§12.2 ideas need no claim and are preferred)
- A: SDF curvature, Over-relaxed sphere tracing, Orbit trap, Additive domain twist, Blackbody (dragon furnace only)
- B: Surface tension, Fresnel–Schlick, Soft inverse-square
- C: Golden-angle layout, Snell, Energy-conserving bloom, Airy disc
- D: Cauchy dispersion, Brown–Conrady, Chroma delay line, Field interlace, Schmitt lock, Sync-pulse timing, Beer–Lambert (gemstone only)
- E: Henyey–Greenstein, Rayleigh, Fold count as material, Smooth iteration
Rows already in a file at HEAD stay. Frame-hash strobing, generic spring/ripple overlays, IQ palettes as the whole look: rejected. No new springs. Pointer/clicks only where the file already owns them.

## Per fork, in this order
1. Read each of your files + its JSON in full. Look at HEAD render. Run the checklist; vary sliders / mouse / audio / time to find HEAD defects.
2. Write `BRIEFS-fork<X>.md`: Idea Card per shader + §12.1 interrogation answers (tactics 1,2,3,6) + formula admission — BEFORE any WGSL edit.
3. Implement 2 (max 3) NEW native ideas per shader in the existing main path, `// ── Idea n: …` comment at each. Saved `params` byte-exact. Keep A packing and state it. Clamp before `aces()`.
4. Header: keep every existing `Ideas:` item, append `, 2026-11-28` to `Upgraded:` and the new idea names to `Ideas:`.
5. JSON: append to `description` only when visible behaviour changed; `features` tags only when true; never touch `params`; `x-meta.upgrade.params` additive only.
6. Write `NOTES-fork<X>.md`.

## Verify (SwiftShader; no visual-QA claim)
- Render: `node agents/mr_wide.mjs <wgsl> <out.png> <WxH> <frames> <tEnd> <p1,p2,p3,p4> <mx,my,down> <bass,mid,treb>`; env `SRC=img SCENE=public/fixtures/thumbnail-scene.png` for image files, `T0`, `MPATH`, `RIPPLES='x,y,v,0;…'` (3rd value is written as-is into ripple.z; use `agents/mr_c_abs.mjs` semantics note below), `NODEPTH`, `SHIFT`, `RAW=<file>` (float dump). `agents/mrb.mjs` with `AUDX=<fftval>` also writes extraBuffer[0..2] + FFT bins. W*16 must be a multiple of 256 (384 and 512 work). Give a path under `<scratch>/headsrc/` for HEAD (prelude sits next to it) and `public/shaders/` for new. Compare HEAD vs NEW side by side at defaults AND exercised sliders/mouse/audio, ≥2 times; check NaN, not blank/saturated.
- Time: `node agents/mr_ab.mjs <size> <cycles> <params> <mouse> <audio> <HEAD.wgsl> <NEW.wgsl>` (`SRC=img` env for image files). ≥4 rounds, ratio of min/p25. Cap ≤ ~1.3× HEAD; trim if over. Box is shared; coordinator re-times borderline files.
- Gates per file: `python3 scripts/wgsl_precommit_gate.py --files public/shaders/<id>.wgsl`; `node scripts/verify-naga-wasm.mjs --files public/shaders/<id>.wgsl`; `python3 scripts/audit_dead_sliders.py --files <id>`; `npm run audit:extrabuffer`.

## Do NOT
Commit, push, `git stash`, `checkout`, `reset`; touch another fork's files or shared generated files (shader lists, search index, `reports/`, `src/contracts/*`, ledger) — coordinator does those. No new params or ids. Work ONLY in `/root/iv-sonnet-batch-57` and your scratch dir `<scratch>/<fork letter lowercase>/`. `pkill` only with `"[p]attern"` naming your own scratch files. Do not re-delegate to other agents.

## Report back (≤ 25 lines)
Per shader: ideas (one line each, with formula row if any), rescues (and the proof on HEAD), A packing, diff-vs-HEAD pixel %, meanL before → after, timing ratio, gates N/N, anything unverified and any open call for the user.
