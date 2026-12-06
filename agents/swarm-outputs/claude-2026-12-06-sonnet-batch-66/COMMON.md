# COMMON — sonnet/batch-66 (edge-glow-mouse-em, ascii-decode, quantized-ripples, chronos-brush-explosion, cursor-aura-explosion, chroma-threads-gabor, impasto-swirl)

Worktree: `/root/iv-sonnet-batch-66` (branch `sonnet/batch-66`, from origin/main d982e0ef = #1776). Law: `docs/SHADER_UPGRADE_BATCH.md`
§0–§12 as updated 2026-12-06 (§3b engine facts + rescues + render proof, §12.8 later passes, §12.9 second-wave library).
Notes dir: `agents/swarm-outputs/claude-2026-12-06-sonnet-batch-66/` (gitignored; coordinator uses `git add -f`).
`node_modules` is symlinked; `agents/mr*.mjs` are gitignored harness copies from batch-65.

User's message: "another batch of shaders to upgrade: sonnet/batch-66: <seven ids>". All seven are SECOND or THIRD pass (last upgraded
27 Oct – 15 Nov 2026; every file has an `Ideas:` line). Checked: none was touched by #1773 (cursor/batch-66), #1776 (cursor/batch-67),
#1774 or #1775, none is claimed by another worktree or notes dir. KEEP VERBATIM = every idea already named in the header. A later pass
ADDS to them; it does not re-tune, rename or replace them. A broken earlier idea is a rescue, not a redo.

## Forks
| fork | files | scratch dir | note |
|---|---|---|---|
| A | edge-glow-mouse-em, chroma-threads-gabor | `<S>/a/` | image-input. edge-glow header already claims Laplacian corona / field-line advection / soft inverse-square / leading-edge glow; chroma-threads claims grain-following nudge / filament core |
| B | ascii-decode, quantized-ripples | `<S>/b/` | image-input. ascii-decode claims falling column head / cell gutter / decode rim; quantized-ripples claims deep-water dispersion / crest posterization |
| C | chronos-brush-explosion, cursor-aura-explosion | `<S>/c/` | TWINS: both carry the same pasted `prismDisplace` + ripple-shockwave block. Give them DIFFERENT second-pass ideas; do not stamp one idea on both. chronos claims rim prism / rim thaw; aura claims limb dispersion / core spends the photo |
| coordinator | impasto-swirl | `<S>/d/` | done by the coordinator |

`<S>` = `/tmp/claude-0/s/994189572733/scratchpad`.
HEAD copies (prelude sits next to them): `<S>/headsrc/<id>.wgsl`. HEAD baselines `<S>/head/<id>_t4.png` and `_t600.png`
(+ `.json` stats line) — three panels: rgb | over-white | alpha; storage rows UNFLIPPED (all seven are image-input, so no flip);
384x224, 40 frames, tEnd 4.0, JSON default params, mouse (0.5, 0.5) up, audio 0.3 / 0.2 / 0.1,
`SRC=img SCENE=public/fixtures/thumbnail-scene.png`. The script that made them is `<S>/head_all.sh`. Treat them as starting points:
re-render and LOOK yourself. IMPORTANT: chronos-brush-explosion (paints only with the button held), quantized-ripples and any
click-driven path show little or nothing at "mouse up, no ripples": drive them with `MPATH='[[x0,y0,1],[x1,y1,1]]'` and
`RIPPLES='x,y,age;…'` (see the header of `scripts/shader-minirender.mjs`), and say what you drove.

All params are 0..1 in every JSON here, mapped by order to `zoom_params.xyzw` (ids differ from the WGSL names: ascii-decode
x=gridSize y=radius z=speed w=mix; quantized-ripples x=stiffness y=damping z=texture(roughness) w=decay_mode). Sweep each slider
min→max and report the % of pixels that move.

## Rules that changed since the last batch (read §3b and §12.8 in full)
- `extraBuffer[133..255]` is rewritten to ZERO every frame. Any file that stores a spring / envelope / pointer-history there has an
  INERT state AND, when one thread writes it while others read it, a data race across workgroups: that is a rescue (replace with a
  stateless formula, or A→C state only if the packing has a free channel). Never add new state there.
- `plasmaBuffer` has only index 0 (`.xyz` = bass / mids / treble). `plasmaBuffer[1..]` reads are dead. Per-band audio = FFT bins
  (`extraBuffer[5..132]`, read-only, engine-owned; `fftBin`/`fftAt`/`fftBand` in `_std_audio.wgsl`).
- `time * (rate + audio)` or `time * slider` jumps with uptime. Keep the rate constant: `time * rate + k * audio`. Render T0=600.
  (A speed slider that IS the documented role of the parameter is a catalog-wide pattern: prove the jump, then judge whether a
  stateless fix is possible; if not, say so and leave it as an open call. Do not invent state.)
- Depth: app depth is **0 = near, 1 = far**; the depth texture is canvas-sized, working textures may be smaller: sample with the
  non-filtering sampler at `uv`, not `textureLoad(depth, workingCoord)`.
- `ripples[i]` = (x, y, startTime, 0): `.w` is always 0; a zero startTime means empty.
- The present blit applies `pow(rgb, 1/2.2)` and ignores alpha. A second gamma encode inside a shader is a defect; do NOT
  compensate globally.
- C is a copy of last frame's A (exact `textureLoad`). A holding ACES display colour that is re-read as HDR compounds tone mapping;
  a multiplicative grade stored and re-fed compounds too. RUN MORE THAN 40 FRAMES (e.g. 300) on any file that reads C as colour.
- Saturated §12.2 rows (named on 30+ files — choose one only when the card says why nothing else fits, never both ideas on a
  file): Cauchy dispersion, Beer–Lambert, lens-flare ghosts, Fresnel–Schlick, soft inverse-square, SDF curvature, step-count AO,
  thin-film phase, additive domain twist, orbit trap; plus the overlays ripple-front and spring. PREFER an idea from the effect's
  OWN SUBJECT (research the organism / device / phenomenon in the name — §12.8 rule 2) and the thin §12.9 families (this batch's
  fit: H artistic/stylize incl. glyph coverage ramp, tonal hatching, Kubelka–Munk, LIC; I feedback incl. neighbourhood-clamped
  history, motion mask; M emissive incl. tube core and halo, grating equation; D liquid incl. damped wave, shallow water).
  `npm run upgrades:idea-usage` on 2026-12-06: Cauchy/Beer–Lambert/ghosts/Fresnel/inverse-square are the over-used ones.
- Pick ideas that are VISIBLE at the JSON default params (report the % of pixels each idea moves when you disable it).
- Cost: report `frameMs` for HEAD and the edit. Cap about 1.3x HEAD. chroma-threads-gabor already spends 3 x 81 texture loads per pixel.

## Engine facts (also in §3b)
- `u.zoom_config` = (time, mouseX, mouseY, mouseDown); mouse y is top-down. All seven files are image-input: the pointer maps
  directly, nothing is flipped. Do NOT "fix" a correct y.
- Never write `extraBuffer[0..132]`. B: do not start using it.

## UNVERIFIED LEADS from the coordinator's read-through (prove or discard on HEAD; do not assume)
- edge-glow-mouse-em: `prevMouse` lives in `extraBuffer[133..134]`, written by thread (0,0), read by every thread: if the engine zeroes
  it, `mouseVel` is `mousePos * 60` (never the real velocity) and the read races the write. `bField` (hue rotation) and Idea 2
  `lead` both depend on it. `streamUV` uses `hash12(uv*100 + time*0.5)` (continuous in time: shimmer?). `uv = gid / res`.
  Slider x/y/z each drive two roles (edgeThreshold+chargeStrength, glowRadius+fieldVis, glowIntensity+distortionStrength).
- chroma-threads-gabor: 3 x 81 taps per pixel; the kernel is truncated at 4 px (`maxRadius`), so `sigma` above ~1.4 is cut inside
  its Gaussian; `orient` averages 0/45/90 deg as if they were not cyclic (135 deg never sampled).
- ascii-decode: `time = config.x * (1 + speed*5)` (slider x absolute time); `character()` builds seven shapes with hard `step` edges;
  C holds "a little matrix green" read as `prev.g * (1 - prev.r)` from DISPLAY colour (does the photo's own green leak in, does it
  compound?); `uv = gid / res`.
- quantized-ripples: `roughNoise = hash12(floor((uv + (i*0.071, age)) * mix(8,48,rough)*32))` has `age` inside the floor (a
  per-frame re-rolled hash?), and `localFreq`/phase use it even at Touch Texture 0; `uv = gid / res`; the no-ripple branch drives
  the ring from the held pointer.
- chronos-brush-explosion / cursor-aura-explosion: `prismDisplace` measures distance and the perpendicular in UNCORRECTED uv, while
  mask / brush / ring / core use aspect-corrected distance (aspect applied in one place only?); `deflection = k/max(dist,0.02)`
  can reach ~10 uv near the cursor (clamped smear); chronos only shows its effect after a click-drag.
- impasto-swirl (coordinator's): the stored A rgb carries the thickness grade, ridge shading and specular, and C is mixed back in
  (compounding?).

## Failure checklist (every file, before writing its card — §3b rescues, ordered by how often they were found)
1. Seams: `atan2` branch cut (on SwiftShader `atan2(-0.0, +x)` returns pi), domain-repetition borders, `fract()` wraps of hue /
   phase, mirrored uv at the frame edge.
2. Strobe and pop: per-frame re-rolled hashes, `sin(time * fast)` on a full-frame term, `select` between two states without a
   crossfade, a value that jumps when a slider passes a threshold. Full-frame luma swings above ~3 Hz are not a style.
3. NaN / undefined math: `pow(negative, n)`, `normalize(vec2(0))`, `sqrt`/`log`/division without a guard, negative into ACES.
4. Pointer mapping: mirrored y, no aspect correction, aspect applied twice.
5. Ray-march exhaustion shaded as hits (speckle); camera inside geometry.
6. Time: audio / slider multiplying absolute time; offsets that grow without bound.
7. Dead or lying inputs: state in `extraBuffer[133..255]`, `plasmaBuffer[1..]`, `ripples[i].w`, `config.y` or `zoom_config.x` used
   as audio; a slider that moves < 1 % of pixels across its JSON range, or saturates in the first tenth of it.
8. Sampling: `uv = gid / res` without `+ 0.5`; depth read with working-size coords; filtered reads of raw state in C.
9. Tone and alpha: tone-mapped stored state, double tone mapping through C, alpha hardcoded 1.0, a blank / pure-white frame.
Defect fixes are **rescues**: prove on HEAD (vary the input that exposes it), list them apart from ideas, state loudly if the
default picture changes (pixel % + meanL before → after). A rescue-only change does not bump `Upgraded:` (record `--event=fixed`).
Read `git log -3 -p -- public/shaders/<id>.wgsl` first: if an earlier working behaviour exists, restore it rather than invent one.
If the only honest fix changes the look a lot, do the minimum and flag an OPEN CALL for the user.

## Per fork, in this order
1. Read each of your files + its JSON in full, plus `git log -3 -p` for the header ideas. LOOK at the HEAD render; run the
   checklist; vary sliders / mouse / audio / time / frame count to find HEAD defects.
2. Write `BRIEFS-fork<X>.md` BEFORE any WGSL edit: per shader the Idea Card of §2 (IDENTITY / KEEP VERBATIM incl. every header
   idea / ADD (2, max 3) / RESCUES / FORBID / A PACKING) + the §12.1 interrogation answers (tactics 1, 2, 3, 6 at least) +
   formula admission (§12.4) when a §12 row is used.
3. Implement the 2 (max 3) NEW native ideas in the existing main path, `// ── Idea n: …` comment at each (continue the file's
   numbering). Saved `params` byte-exact; A packing kept and stated; clamp before `aces()`.
4. Header: keep every existing `Ideas:` item, append `, 2026-12-06` to `Upgraded:` and the new idea names to `Ideas:` (and a
   `REPAIR:` clause if you rescued something). A file whose only change is a rescue: do NOT bump `Upgraded:`.
5. JSON (`shader_definitions/<cat>/<id>.json`): append to `description` only when visible behaviour changed; `features` tags only
   when true; never touch `params`; `x-meta.upgrade.params` additive only.
6. Write `NOTES-fork<X>.md`.

## Verify (SwiftShader; no visual-QA claim)
- Canonical: `npm run shader:render -- public/shaders/<id>.wgsl <out>.png 384 40 4.0 <p1,p2,p3,p4> 0.5,0.5,0 0.3,0.2,0.1`
  (header of `scripts/shader-minirender.mjs` lists the switches). The batch's richer private copy is
  `node agents/mr_wide.mjs <wgsl> <out.png> <WxH> <frames> <tEnd> <p1,p2,p3,p4> <mx,my,down> <bass,mid,treb>`; env
  `SRC=img SCENE=public/fixtures/thumbnail-scene.png` for image files, `T0`, `MPATH`, `RIPPLES='x,y,t,0;…'`, `NODEPTH`, `INVD`
  (synthetic depth inverted to 0 = near; default on), `SEEDC`, `RAW=<file>`. `agents/mrb.mjs` with `AUDX=<fftval>` also fills FFT
  bins (square only). W*16 must be a multiple of 256 (384 and 512 work). HEAD renders use `<S>/headsrc/`, new renders
  `public/shaders/`. Compare HEAD vs NEW at defaults AND at exercised sliders / mouse / audio, at t≈4 and T0=600; check NaN and not
  blank / saturated. LOOK at your PNGs (3–4x crops): numeric gates have passed artefacts before (hard cut-outs, clipped glow blobs,
  moiré, confetti, argyle nets, woven-net bands, stickers). The harness has no history ring and does not swap depth.
- Private harness changes go in a copy named `agents/mr_*_fork<X>.mjs`; do not edit the shared ones.
- Time: `node agents/mr_ab.mjs <size> <cycles> <params> <mouse> <audio> <HEAD.wgsl> <NEW.wgsl>` (`SRC=img` for image files;
  `agents/mr_ab_coord.mjs` also takes `T0`). ≥4 rounds, alternate order, min / p25 ratio, include a HEAD-vs-HEAD-copy control.
  Cap ≤ ~1.3× HEAD; trim if over. The box is shared by four agents: the coordinator re-times borderline files on a quiet box.
- Gates per file: `python3 scripts/wgsl_precommit_gate.py --files public/shaders/<id>.wgsl`;
  `node scripts/verify-naga-wasm.mjs --files public/shaders/<id>.wgsl`; `python3 scripts/audit_dead_sliders.py --files <id>`;
  `npm run audit:extrabuffer`. (`demote` is a reserved WGSL word.)

## Do NOT
Commit, push, `git stash`, `checkout`, `reset`; touch another fork's files or shared generated files (shader lists, search index,
`reports/`, `src/contracts/*`, ledger) — the coordinator does those. If a gate command regenerates `reports/*`, leave it. No new
params or ids. Work ONLY in `/root/iv-sonnet-batch-66` and your scratch dir (shell cwd resets to the main checkout
`/root/image_video_effects`: use absolute paths or `cd /root/iv-sonnet-batch-66 && …` in every call). `pkill` only with a
`"[p]attern"` naming your own scratch files. Do not re-delegate to other agents.

## Report back (≤ 25 lines)
Per shader: ideas (one line each, with formula row if any), rescues (and the proof on HEAD), A packing, diff-vs-HEAD pixel %,
meanL before → after, timing ratio, gates N/N, anything unverified and any open call for the user. If you judge that a file is
already strong and no native idea beyond a saturated row fits, SAY SO instead of padding: a rescue-only result is acceptable.
