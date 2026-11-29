# COMMON — sonnet/batch-62 (pixel explode/sort, neuro-lace, fractal surf, phyllotaxis + ACES on the 3D convolution)

Worktree: `/root/iv-sonnet-batch-62` (branch `sonnet/batch-62`, from origin/main 2cc2164c). Law: `docs/SHADER_UPGRADE_BATCH.md`
§0–§12. Notes dir: `agents/swarm-outputs/claude-2026-11-29-sonnet-batch-62/` (gitignored; coordinator uses `git add -f`).
`node_modules` is symlinked; `agents/mr*.mjs` are gitignored harness copies.

User's message: the ten ids, "(pixel explode and sort, neuro-lace, fractal surf, phyllotaxis; spatio-temporal-3d-conv also needs
ACES)". All ten already have an `Upgraded:` header (2nd+ pass; KEEP VERBATIM = everything already in the header's Ideas notes).

## Forks
| fork | files | scratch dir | §12.2 rows reserved (use at most 2 per file; domain-native non-§12.2 ideas need no claim and are preferred) |
|---|---|---|---|
| A | pixel-explode, pixel-sort-glitch | `<S>/a/` | Dropout bursts, Schmitt-trigger lock, Sync-pulse timing, Block DCT quantization, Field interlace, Semi-Lagrangian smudge |
| B | spatio-temporal-3d-conv, hyb-chromatic-circuit | `<S>/b/` | Guided filter, Wallis, Photon shot noise, Fresnel–Schlick, Energy-conserving bloom, Halation, Anti-halo |
| C | gen-sentient-holographic-neuro-lace-matrix, gen-neuro-kinetic-bloom | `<S>/c/` | Henyey–Greenstein, Beer–Lambert, Over-relaxed sphere tracing, Step-count AO, Additive domain twist, Soft inverse-square |
| D | gen-raptor-mini-flow, fractal-image-surf | `<S>/d/` | Smooth iteration count, Snell, Cauchy dispersion, Brown–Conrady, cos⁴ vignetting |
| E | gen-acoustic-obsidian-resonator, gen-phyllotaxis-galaxy-spiral | `<S>/e/` | Airy disc, Rayleigh / blackbody, Golden-angle layout, Fold count as material, Lens-flare ghosts |

`<S>` = `/tmp/claude-0/-root-image-video-effects/e1242d6b-6b9d-4030-b52e-6f69b6e0fea3/scratchpad`.
HEAD copies (prelude sits next to them): `<S>/headsrc/<id>.wgsl`. HEAD renders `<S>/head/<id>_t{4,17}.png` (rgb | over-white |
alpha panels; storage rows unflipped; history file `_m{0,0.5,0.8}.png`: source | rgb | over-white | alpha).
Sheets `<S>/head_sheet_{1,2,3}.png` (generative rows flipped as the app shows them).

## HEAD baseline (coordinator; 384x224, 30 frames, mouse 0.5,0.5 up, audio 0.3,0.2,0.1; image files use the thumbnail scene +
## 0=near synthetic depth; history file mr_hist 256, 40 frames)
| id | params p1..p4 | meanL / meanA (t=4) | what the coordinator SAW (verify, do not trust) |
|---|---|---|---|
| pixel-explode | .5,.5,.5,.5 | .396/.92 | shards burst round the pointer; a hard black hole at the exact centre; navy grid gaps over the WHOLE frame |
| pixel-sort-glitch | .5,0,.3,.5 | .431/.885 | nearly the untouched photo at defaults; tearing is very faint |
| gen-raptor-mini-flow (image input) | .5,.5,.5,.7 | .24/.374 | dense dash/dot noise, near-binary alpha, the photo is unreadable. Check HARD for a defect |
| fractal-image-surf | .3,.5,.5,.5 | .584/.989 | washed-out photo, fractal foam only at the right edge |
| hyb-chromatic-circuit | .35,.4,.3,.75 | .513/1.0 | hex circuit traces over the photo, reads well |
| spatio-temporal-3d-conv | .4,.5,{0,.5,.8},.7 | .295/.312/.289 | reads as designed in all three modes |
| neuro-lace | .5,.5,1,1 | .246/.896 | large smooth teal surfaces, a spiral; little reads as "lace"; scan lines |
| obsidian-resonator | .5,2,1,1.5 | .343/.923 | gold sheets and speckled black cavities; solid alpha-0 bands (misses or holes?) |
| neuro-kinetic-bloom | 1,3,1,0 | .118/.40 | heavy repetition aliasing/moiré, checkerboard on the tendrils |
| phyllotaxis | .5,.5,.3,.5 | .036/.022 | small dim galaxy in a black frame, faint dashed red rings |

Check each JSON for its real param defaults; use them if they differ.

## Engine facts (verified in earlier batches)
- `plasmaBuffer` gets ONLY index 0. Audio = `plasmaBuffer[0].xyz`; never `config.y` (= rippleCount) / `zoom_config.x` (= time).
- `extraBuffer[0..2]` bass/mid/treble, `[3]` reserved, `[4]` historyHead, `[5..132]` FFT bins (engine-owned, read-only; reading
  them as parameters is a bug). `[133..255]` is zeroed every frame (full 256-float write), so NO persistent state there.
- `ripples[i]` = (x, y, startTime, 0); `.w` is always 0; count = `u.config.y`.
- `u.zoom_config` = (time, mouseX, mouseY, mouseDown); mouse y is top-down.
- Generative input mode presents storage row 0 at the screen BOTTOM; harness PNGs are unflipped. For `gen-*` generative-category
  shaders view PNGs flipped vertically (PIL `ImageOps.flip`), gravity points to LOW storage rows, and a pointer effect acts at
  shader row `1 - mouse.y`. Do NOT "fix" a correct y orientation. Image-input files (including gen-raptor-mini-flow, which paints
  the photo): no flip, mouse maps directly — decide from what the shader samples and state your reasoning.
- C is a copy of last frame's A (exact `textureLoad` only).
- App depth is **0 = near, 1 = far**. `agents/mr_wide.mjs` in THIS worktree already inverts its synthetic depth (env `INVD`,
  default on; `NODEPTH=1` leaves depth zero). `mrb.mjs` / `mr_ab*.mjs` do not.
- History ring (binding 13): at most 8 layers, may be 4 or 1; wrap by `textureNumLayers`, age 0 = live frame. The renderer copies
  the frame's FINAL output (`blitReadTex`) into the ring (`src/renderer/webgpu/frame.ts:219-247`) — this shader's own output
  when it is the only/last slot, a downstream slot's output otherwise.

## ACES task (fork B, spatio-temporal-3d-conv) — user-requested
- Apply the catalog ACES fit to the DISPLAY output. This knowingly reverses the 2026-11-22 "no ACES" tag note: it regrades every
  image. State the before→after numbers (meanL, white/mid-grey/black mapping) so the coordinator can tell the user.
- The ring holds the shader's OUTPUT, so history taps must be decoded with the exact inverse of that ACES curve (per tap, before
  any averaging / similarity / statistics) so tone mapping never compounds and every HEAD threshold keeps working in HEAD's space.
  Clamp the tap to [0,1] before inverting; guard the sqrt and the division.
- Prove it: with new ideas disabled, new output == ACES(HEAD output) over a multi-frame moving sequence in all three modes (report
  max abs error), plus a static scene that does not drift over 200 frames. Also check the 1-layer and 4-layer ring.
- Do ACES + decode first, then the ideas. Restore `upgraded-rgba` in the JSON features and replace the header's tag note truthfully.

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
4. Header: keep every existing `Ideas:` item, append `, 2026-11-29` to `Upgraded:` and the new idea names to `Ideas:`.
5. JSON: append to `description` only when visible behaviour changed; `features` tags only when true; never touch `params`;
   `x-meta.upgrade.params` additive only.
6. Write `NOTES-fork<X>.md`.

## Verify (SwiftShader; no visual-QA claim)
- Render: `node agents/mr_wide.mjs <wgsl> <out.png> <WxH> <frames> <tEnd> <p1,p2,p3,p4> <mx,my,down> <bass,mid,treb>`; env
  `SRC=img SCENE=public/fixtures/thumbnail-scene.png` for image files, `T0`, `MPATH`, `RIPPLES='x,y,t,0;…'` (3rd value is written
  as-is into ripple.z = absolute start time), `NODEPTH`, `INVD`, `SHIFT`, `RAW=<file>` (float32 RGBA dump). `agents/mrb.mjs` with
  `AUDX=<fftval>` also writes extraBuffer[0..2] + FFT bins (square only). `agents/mr_hist.mjs` (see its header) for the
  history-ring file; `agents/mr_ab_hist.mjs` to time it. W*16 must be a multiple of 256 (384 and 512 work). HEAD renders must use
  the `<S>/headsrc/` path; new renders `public/shaders/`. Compare HEAD vs NEW side by side at defaults AND exercised
  sliders/mouse/audio, ≥2 times; check NaN, not blank/saturated. LOOK at your PNGs (and 3-4x crops): numeric gates have passed
  artefacts before (hard cut-outs, white scribbles, clipped glow blobs, moiré, confetti, argyle nets).
- Private harness changes go in a copy named `agents/mr_*_fork<X>.mjs`; do not edit the shared ones.
- Time: `node agents/mr_ab.mjs <size> <cycles> <params> <mouse> <audio> <HEAD.wgsl> <NEW.wgsl>` (`SRC=img` env for image files).
  ≥4 rounds, ratio of min/p25, include a HEAD-vs-HEAD-copy control. Cap ≤ ~1.3× HEAD; trim if over. Box is shared by five forks;
  coordinator re-times borderline files.
- Gates per file: `python3 scripts/wgsl_precommit_gate.py --files public/shaders/<id>.wgsl`;
  `node scripts/verify-naga-wasm.mjs --files public/shaders/<id>.wgsl`; `python3 scripts/audit_dead_sliders.py --files <id>`;
  `npm run audit:extrabuffer`.

## Do NOT
Commit, push, `git stash`, `checkout`, `reset`; touch another fork's files or shared generated files (shader lists, search index,
`reports/`, `src/contracts/*`, ledger) — coordinator does those. If a gate command regenerates `reports/*`, leave it. No new
params or ids. Work ONLY in `/root/iv-sonnet-batch-62` and your scratch dir (shell cwd resets to the main checkout
`/root/image_video_effects`, which belongs to another session: use absolute paths or `cd /root/iv-sonnet-batch-62 && …` in every
call). `pkill` only with a `"[p]attern"` naming your own scratch files. Do not re-delegate to other agents.

## Report back (≤ 25 lines)
Per shader: ideas (one line each, with formula row if any), rescues (and the proof on HEAD), A packing, diff-vs-HEAD pixel %,
meanL before → after, timing ratio, gates N/N, anything unverified and any open call for the user.
