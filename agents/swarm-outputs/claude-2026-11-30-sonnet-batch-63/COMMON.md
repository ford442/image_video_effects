# COMMON — sonnet/batch-63 (nebula moth, parallax layers, alien flora, kimi nebula, supernova, neural swarm, bismuth, ferrofluid, mycelium, gemstone)

Worktree: `/root/iv-sonnet-batch-63` (branch `sonnet/batch-63`, from origin/main c062124f). Law: `docs/SHADER_UPGRADE_BATCH.md`
§0–§12 (read §12 yourself). Notes dir: `agents/swarm-outputs/claude-2026-11-30-sonnet-batch-63/` (gitignored; coordinator uses
`git add -f`). `node_modules` is symlinked; `agents/mr*.mjs` are gitignored harness copies.

User's message: the ten ids, no extra requests. All ten already have an `Upgraded:` header and `Ideas:` line, most from
2026-11-28 (2nd+ pass; KEEP VERBATIM = everything already named in the header's Ideas / Rescue / Fix notes). Read the earlier
notes for your files (`grep -l <id> agents/swarm-outputs/*2026-11-2*/*.md`) so you do not repeat a rejected idea or undo a fix.

## Forks
| fork | files | scratch dir | §12.2 rows reserved (use at most 1 per file; domain-native non-§12.2 ideas need no claim and are preferred) |
|---|---|---|---|
| A | gen-sentient-aether-plasma-nebula-moth, parallax_depth_layers | `<S>/a/` | Henyey–Greenstein, cos⁴ vignetting, Brown–Conrady, Soft inverse-square |
| B | gen-alien-flora-ecosystem, gen-kimi-nebula (file `gen_kimi_nebula.wgsl`) | `<S>/b/` | Golden-angle layout, Beer–Lambert, SDF curvature, Boussinesq buoyancy |
| C | supernova-core, interactive_neural_swarm | `<S>/c/` | Rayleigh / blackbody, Lens-flare ghosts, Damped wave equation, Schmitt-trigger lock |
| D | gen-hyperdimensional-bismuth-lattice, gemstone-fractures | `<S>/d/` | Thin-film phase, Cauchy dispersion, Snell, Fold count as material |
| E | gen-auroral-ferrofluid-monolith, gen-biomechanical-neural-mycelium | `<S>/e/` | Fresnel–Schlick, Orbit trap, Step-count AO, Over-relaxed sphere tracing |

`<S>` = `/tmp/claude-0/-root-image-video-effects/ef22107d-74a1-4fdd-aed6-41624ed11a1e/scratchpad`.
HEAD copies (prelude sits next to them): `<S>/headsrc/<file>.wgsl`. HEAD renders `<S>/head/<id>_t{4,17}.png` (rgb | over-white |
alpha panels; storage rows unflipped). Sheets `<S>/head_sheet_{1,2}.png` (generative rows flipped as the app shows them).

## HEAD baseline (coordinator; 384x224, 30 frames, JSON default params, mouse 0.5,0.5 up, audio 0.3,0.2,0.1; the two image files
use the thumbnail scene + 0=near synthetic depth)
| id | meanL / meanA (t=4) | SwiftShader ms | what the coordinator SAW (a guess from small PNGs; verify, do not trust) |
|---|---|---|---|
| moth | .092/.833 | 346 | small moth in a black frame; wings flat lilac; alpha ~0.8 over the empty background |
| parallax | .39/.48 | 48 | soft, washed photo; hard white arcs along synthetic-depth edges; stair-stepped silhouettes |
| alien flora | .134/.99 | 60 | in the app (flipped) view the mushrooms look UPSIDE DOWN (caps low, stems rising out of them, rays at stem top). Check the camera/up convention carefully; prove it before touching |
| kimi nebula | .572/.39 | 36 | pale, low-contrast pink/purple wash; stars read as small crosses |
| supernova | .154/.23 | 82 | busy concentric rings + blotchy lattice; central cross seams at t=17 |
| neural swarm | .079/.565 | 890 (slow) | sparse stars + large soft bullseye; flat 0.55 alpha over background |
| bismuth | .203/.606 | 175 | reads well; horizon edge in the background |
| ferrofluid | .319/.43 | 654 (slow) | column with speckly surface noise, horizontal banding in the aurora |
| mycelium | .156/.36 | 265 | dense, aliased fibre net; near-binary alpha. Batch-58 left it AT the 1.3x cost cap |
| gemstone | .459/.50 | 22 | reads as designed; many white dot sparkles |

Check each JSON for its real param defaults.

## Engine facts (verified in earlier batches)
- `plasmaBuffer` gets ONLY index 0. Audio = `plasmaBuffer[0].xyz`; never `config.y` (= rippleCount) / `zoom_config.x` (= time).
- `extraBuffer[0..2]` bass/mid/treble, `[3]` reserved, `[4]` historyHead, `[5..132]` FFT bins (engine-owned, read-only; reading
  them as parameters is a bug). `[133..255]` is zeroed every frame (full 256-float write), so NO persistent state there.
- `ripples[i]` = (x, y, startTime, 0); `.w` is always 0; count = `u.config.y`.
- `u.zoom_config` = (time, mouseX, mouseY, mouseDown); mouse y is top-down.
- Generative input mode presents storage row 0 at the screen BOTTOM; harness PNGs are unflipped. For `gen-*` generative-category
  shaders view PNGs flipped vertically (PIL `ImageOps.flip`), gravity points to LOW storage rows, and a pointer effect acts at
  shader row `1 - mouse.y`. Do NOT "fix" a correct y orientation. Image-input files (parallax, gemstone; also check whether a
  `gen-*` file samples readTexture): no flip, mouse maps directly — decide from what the shader samples and state your reasoning.
- Depth texture is canvas-sized while working textures are scaled; prefer `textureSampleLevel` with uv over `textureLoad(readDepthTexture, coord)` for new reads.
- C is a copy of last frame's A (exact `textureLoad` only).
- App depth is **0 = near, 1 = far**. `agents/mr_wide.mjs` in THIS worktree already inverts its synthetic depth (env `INVD`,
  default on; `NODEPTH=1` leaves depth zero). `mrb.mjs` / `mr_ab*.mjs` do not.

## Failure checklist (every file, before writing a card)
1. Display ACES present, fed non-negative input; never tone-map stored raw state; never double tone-map.
2. Audio claim true; no dead audio paths.
3. A write / C read consistent; zero-C early return; state texels read as colour.
4. No writes to extraBuffer[0..132]; no state relied on in [133..255]; engine slots not read as parameters.
5. B: do not start using it.
6. `pow(negative, n)`; `ripples[i].w`; `fract(uv.x*resX)` (always 0.5); atan2 seams; camera inside geometry; alpha hardcoded 1.0;
   dead / saturated / shared sliders (sweep each of the four across its JSON min→max and report % pixels moved); `fwidth`/`dpdx`;
   unconverged ray-march steps shaded as hits (speckle); absolute `time * audioRate` phase jumps; NaN.
Defect fixes are **rescues**: prove on HEAD (vary the input), list them, state loudly if the default picture changes (pixel % +
meanL). A rescue-only change does not bump `Upgraded:`.

## Per fork, in this order
1. Read each of your files + its JSON in full. Look at the HEAD render. Run the checklist; vary sliders / mouse / audio / time to
   find HEAD defects.
2. Write `BRIEFS-fork<X>.md`: Idea Card per shader + §12.1 interrogation answers (tactics 1,2,3,6) + formula admission — BEFORE
   any WGSL edit.
3. Implement 2 (max 3) NEW native ideas per shader in the existing main path, `// ── Idea n: …` comment at each (continue the
   file's numbering). Ideas must be VISIBLE at defaults (report the pixel % each idea moves on its own, by disabling it). Saved
   `params` byte-exact. Keep A packing and state it. Clamp before `aces()`.
4. Header: keep every existing `Ideas:` item, append `, 2026-11-30` to `Upgraded:` and the new idea names to `Ideas:`.
5. JSON: append to `description` only when visible behaviour changed; `features` tags only when true; never touch `params`;
   `x-meta.upgrade.params` additive only.
6. Write `NOTES-fork<X>.md`.

## Verify (SwiftShader; no visual-QA claim)
- Render: `node agents/mr_wide.mjs <wgsl> <out.png> <WxH> <frames> <tEnd> <p1,p2,p3,p4> <mx,my,down> <bass,mid,treb>`; env
  `SRC=img SCENE=public/fixtures/thumbnail-scene.png` for image files, `T0`, `MPATH`, `RIPPLES='x,y,t,0;…'` (3rd value is written
  as-is into ripple.z = absolute start time), `NODEPTH`, `INVD`, `SHIFT`, `RAW=<file>` (float32 RGBA dump). `agents/mrb.mjs` with
  `AUDX=<fftval>` also writes extraBuffer[0..2] + FFT bins (square only).  W*16 must be a multiple of 256 (384 and 512 work). HEAD renders must use
  the `<S>/headsrc/` path; new renders `public/shaders/`. Compare HEAD vs NEW side by side at defaults AND exercised
  sliders/mouse/audio, ≥2 times; check NaN, not blank/saturated. LOOK at your PNGs (and 3-4x crops): numeric gates have passed
  artefacts before (hard cut-outs, white scribbles, clipped glow blobs, moiré, confetti, argyle nets).
- Private harness changes go in a copy named `agents/mr_*_fork<X>.mjs`; do not edit the shared ones.
- Time: `node agents/mr_ab.mjs <size> <cycles> <params> <mouse> <audio> <HEAD.wgsl> <NEW.wgsl>` (`SRC=img` env for image files).
  ≥4 rounds, ratio of min/p25, include a HEAD-vs-HEAD-copy control. Cap ≤ ~1.3× HEAD; trim if over. Box has 8 cores shared by five forks;
  coordinator re-times borderline files.
- Gates per file: `python3 scripts/wgsl_precommit_gate.py --files public/shaders/<id>.wgsl`;
  `node scripts/verify-naga-wasm.mjs --files public/shaders/<id>.wgsl`; `python3 scripts/audit_dead_sliders.py --files <id>`;
  `npm run audit:extrabuffer`.

## Do NOT
Commit, push, `git stash`, `checkout`, `reset`; touch another fork's files or shared generated files (shader lists, search index,
`reports/`, `src/contracts/*`, ledger) — coordinator does those. If a gate command regenerates `reports/*`, leave it. No new
params or ids. Work ONLY in `/root/iv-sonnet-batch-63` and your scratch dir (shell cwd resets to the main checkout
`/root/image_video_effects`, which belongs to another session: use absolute paths or `cd /root/iv-sonnet-batch-63 && …` in every
call). `pkill` only with a `"[p]attern"` naming your own scratch files. Do not re-delegate to other agents.

## Report back (≤ 25 lines)
Per shader: ideas (one line each, with formula row if any), rescues (and the proof on HEAD), A packing, diff-vs-HEAD pixel %,
meanL before → after, timing ratio, gates N/N, anything unverified and any open call for the user.
