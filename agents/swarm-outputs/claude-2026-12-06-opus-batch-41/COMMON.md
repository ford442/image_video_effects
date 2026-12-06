# COMMON — opus/batch-41 (missing plasmaBuffer audio ten)

Worktree: `/root/iv-opus-batch-41` (branch `opus/batch-41`, from origin/main 75d42167). Law: `docs/SHADER_UPGRADE_BATCH.md`
§0–§12. Notes dir: `agents/swarm-outputs/claude-2026-12-06-opus-batch-41/` (gitignored; coordinator uses `git add -f`).
`node_modules` is symlinked; `agents/mr*.mjs` are gitignored harness copies.

User's message: "a batch of shaders for upgrading: opus/batch-41 (missing plasmaBuffer audio)". All ten are ALREADY upgraded
(1st–3rd pass; KEEP VERBATIM = everything named in the header `Ideas:` line) and none reads `plasmaBuffer[0]`.
So this batch has TWO jobs per file:
 (a) AUDIO: wire `plasmaBuffer[0].xyz` (bass/mid/treble) into something native and visible, as part of an idea (never
     `param * (1 + bass)` sprinkled everywhere; never change the picture at silence beyond the new ideas). Audio must be
     bounded and must not create absolute `time * audio` phase jumps. EXCEPTION: if a file already gets live audio from extraBuffer[0..2] / FFT bins (P6 bridge), keep it and say so.
 (b) IDEAS: 2 (max 3) NEW native ideas per §0. The audio hookup alone is not an idea.
If `audio-reactive` is missing from JSON `features`, add it only when (a) is visible.

## Forks
| fork | files | scratch dir |
|---|---|---|
| A | mouse-electromagnetic-aurora, block-distort-em | `<S>/a/` |
| B | nebulous-dream, gen-neural-fractal-hdr | `<S>/b/` |
| C | fluid-grid-rgba-fluid, spec-temporal-path-tracer | `<S>/c/` |
| D | hybrid-sdf-plasma, ink-dispersion-guided | `<S>/d/` |
| E | selective-color, blueprint-reveal-guided | `<S>/e/` |

## MULTIPASS GRAPH FIRST (user's explicit instruction)
Before changing ANY textureStore (writeTexture, dataTextureA, writeDepthTexture) or any dataTextureC read, write down the
file's frame graph in your BRIEFS: what A stores (per texel, incl. state texels like (0,0)/(1,0)), who reads C and how
(exact textureLoad, which texels, which channels), whether A is display/ACES or raw state, alpha meaning, and whether any
other shader chains into/out of it (none of the ten is in a `nextShader` chain or JSON multipass as of 75d42167 — re-check
with `grep -rn <id> shader_definitions`). A one-slot Tier B chain shares params and C = previous frame's A. Never ACES a
stored sim/accumulation field; never change A packing a C read depends on; state texels must not be overwritten by colour.
"Missing ACES": add it only on the display write, fed clamp >= 0, and only where the output is HDR — a deliberately
display-referred file (e.g. print/halftone output <= 1) needs a reasoned yes/no in the brief, not a reflexive aces().
"Missing the read": check whether readTexture / dataTextureC / depth is genuinely unused where the identity needs it, then
justify any new read in the graph.

`<S>` = `/tmp/claude-0/s/286406584143/scratchpad`.
HEAD copies (prelude next to them): `<S>/headsrc/<id>.wgsl`. Each fork renders its own HEAD baseline first.
JSONs: `shader_definitions/<category>/<id>.json` (find them with `find shader_definitions -name '<id>.json'`).
§12.2 formula rows: max 2 per file; domain-native non-§12.2 ideas are preferred. Do not reuse an overlay another fork is likely
to use (no generic spring cursor / ripple rings / IQ palette).

## Engine facts (verified in earlier batches)
- `plasmaBuffer` gets ONLY index 0. Audio = `plasmaBuffer[0].xyz`; never `config.y` (= rippleCount) / `zoom_config.x` (= time).
  Any `plasmaBuffer[1..n]` "per-band" read is dead.
- `extraBuffer[0..2]` bass/mid/treble, `[3]` reserved, `[4]` historyHead, `[5..132]` FFT bins (engine-owned, read-only; reading
  them as parameters is a bug). `[133..255]` is zeroed every frame (full 256-float write), so NO persistent state there: any
  spring / envelope stored there is dead. Rescue with a stateless formula, or state in A/C only if the packing truly allows it
  (grep HEAD's A packing; never corrupt a sim field).
- `ripples[i]` = (x, y, startTime, 0); `.w` is always 0; count = `u.config.y`.
- `u.zoom_config` = (time, mouseX, mouseY, mouseDown); mouse y is top-down.
- Generative input mode presents storage row 0 at the screen BOTTOM; harness PNGs are unflipped. For `gen-*` /
  `volumetric-cloud-nebula` view PNGs flipped vertically, gravity points to LOW storage rows, and a pointer effect acts at shader
  row `1 - mouse.y`. Image-input files (liquid-warp, liquid_crystal_birefringence): no flip, mouse maps directly. For
  ferrofluid-spikes / iridescent-oil-slick (non-generative category, no source sample) keep HEAD's pointer mapping and treat as
  image mode (no flip). Do NOT "fix" a correct y orientation.
- The present blit ignores alpha (opaque canvas) and applies `pow(rgb, 1/2.2)`, so the app is brighter than the harness PNG.
  That is engine behaviour: do not compensate globally. A SECOND gamma encode inside a shader is a shader fact to judge and
  report. Alpha still matters for slot chaining.
- C is a copy of last frame's A (exact `textureLoad` only). If A holds display (ACES) colour and C is read back as HDR, tone
  mapping compounds (decode with the exact inverse, or mix in display space).
- App depth is **0 = near, 1 = far**. `agents/mr_wide.mjs` already inverts its synthetic depth (env `INVD`, default on;
  `NODEPTH=1` leaves depth zero). `mrb.mjs` / `mr_ab.mjs` do not.
- Depth texture is canvas-sized while working textures may be scaled.

## Failure checklist (every file, before writing a card)
1. Display ACES present, fed non-negative input; never tone-map stored raw state; never double tone-map.
2. Audio claim true; no dead audio paths.
3. A write / C read consistent; zero-C early return; state texels read as colour.
4. No writes to extraBuffer[0..132]; no state relied on in [133..255]; engine slots not read as parameters.
5. B: do not start using it.
6. `pow(negative, n)`; `ripples[i].w`; `fract(uv.x*resX)` (always 0.5); atan2 seams; domain-repetition seams; camera inside
   geometry; alpha hardcoded 1.0; dead / saturated / shared sliders (sweep each of the four across its JSON min→max and report %
   pixels moved); `fwidth`/`dpdx`; unconverged ray-march steps shaded as hits (speckle); absolute `time * audioRate` phase jumps;
   offsets that grow without bound with time (render t≈600 too); NaN.
Defect fixes are **rescues**: prove on HEAD (vary the input), list them, state loudly if the default picture changes (pixel % +
meanL). A rescue-only change does not bump `Upgraded:`. Before rescuing, read `git log -p` / an older revision of the file: if a
working earlier version exists, restore its behaviour rather than invent a new one. Keep the effect's identity: a rescue repairs
the intended picture, it does not design a new one. If the only honest fix changes the look a lot, do it minimally and flag it as
an open call.

## Per fork, in this order
1. Read each of your files + its JSON in full. Look at the HEAD render. Run the checklist; vary sliders / mouse / audio / time to
   find HEAD defects.
2. Write `BRIEFS-fork<X>.md`: Idea Card per shader + §12.1 interrogation answers (tactics 1,2,3,6) + formula admission — BEFORE
   any WGSL edit.
3. Implement 2 (max 3) NEW native ideas per shader in the existing main path, `// ── Idea n: …` comment at each (continue the
   file's numbering). Ideas must be VISIBLE at defaults (report the pixel % each idea moves on its own, by disabling it). Saved
   `params` byte-exact. Keep A packing and state it. Clamp before `aces()`.
4. Header: keep every existing `Ideas:` item, append `, 2026-12-06` to `Upgraded:` and the new idea names to `Ideas:`.
5. JSON: append to `description` only when visible behaviour changed; `features` tags only when true; never touch `params`;
   `x-meta.upgrade.params` additive only.
6. Write `NOTES-fork<X>.md`.

## Verify (SwiftShader; no visual-QA claim)
- Render: `node agents/mr_wide.mjs <wgsl> <out.png> <WxH> <frames> <tEnd> <p1,p2,p3,p4> <mx,my,down> <bass,mid,treb>`; env
  `SRC=img SCENE=public/fixtures/thumbnail-scene.png` for image files, `T0`, `MPATH`, `RIPPLES='x,y,t,0;…'` (3rd value is written
  as-is into ripple.z = absolute start time), `NODEPTH`, `INVD`, `SHIFT`, `RAW=<file>` (float32 RGBA dump). `agents/mrb.mjs` with
  `AUDX=<fftval>` also writes extraBuffer[0..2] + FFT bins (square only). W*16 must be a multiple of 256 (384 and 512 work).
  HEAD renders must use the `<S>/headsrc/` path; new renders `public/shaders/`. Compare HEAD vs NEW side by side at defaults AND
  exercised sliders/mouse/audio, ≥2 times; check NaN, not blank/saturated. LOOK at your PNGs (app view and 3–4x crops): numeric
  gates have passed artefacts before (hard cut-outs, white scribbles, clipped glow blobs, moiré, confetti, argyle nets).
  The harness writes no history ring and does not swap depth.
- Private harness changes go in a copy named `agents/mr_*_fork<X>.mjs`; do not edit the shared ones.
- Time: `node agents/mr_ab.mjs <size> <cycles> <params> <mouse> <audio> <HEAD.wgsl> <NEW.wgsl>` (`SRC=img` env for image files;
  `agents/mr_ab_coord.mjs` also takes `T0`). ≥4 rounds, ratio of min/p25, include a HEAD-vs-HEAD-copy control. Cap ≤ ~1.3× HEAD;
  trim if over. Box is shared by five forks; coordinator re-times borderline files.
- Gates per file: `python3 scripts/wgsl_precommit_gate.py --files public/shaders/<id>.wgsl`;
  `node scripts/verify-naga-wasm.mjs --files public/shaders/<id>.wgsl`; `python3 scripts/audit_dead_sliders.py --files <id>`;
  `npm run audit:extrabuffer`.

## Do NOT
Commit, push, `git stash`, `checkout`, `reset`; touch another fork's files or shared generated files (shader lists, search index,
`reports/`, `src/contracts/*`, ledger) — coordinator does those. If a gate command regenerates `reports/*`, leave it. No new
params or ids. Work ONLY in `/root/iv-opus-batch-41` and your scratch dir (shell cwd resets to the main checkout
`/root/image_video_effects`, which belongs to another session: use absolute paths or `cd /root/iv-opus-batch-41 && …` in every
call). `pkill` only with a `"[p]attern"` naming your own scratch files. Do not re-delegate to other agents.

## Report back (≤ 25 lines)
Per shader: ideas (one line each, with formula row if any), rescues (and the proof on HEAD), A packing, diff-vs-HEAD pixel %,
meanL before → after, timing ratio, gates N/N, anything unverified and any open call for the user.
