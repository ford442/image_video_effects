# COMMON — sonnet/batch-64 (relay, oil slick, cosmic web, cloud nebula, diatoms, dragonfly, ferrofluid, liquid warp, liquid crystal, phase weave)

Worktree: `/root/iv-sonnet-batch-64` (branch `sonnet/batch-64`, from origin/main b1b6373a). Law: `docs/SHADER_UPGRADE_BATCH.md`
§0–§12. Notes dir: `agents/swarm-outputs/claude-2026-11-30-sonnet-batch-64/` (gitignored; coordinator uses `git add -f`).
`node_modules` is symlinked; `agents/mr*.mjs` are gitignored harness copies.

User's message: asked for a batch-64 of ten ids that had all just been upgraded (28–29 Nov); the user then chose "ten fresh ones",
last touched 17–19 Oct. All ten already have an `Upgraded:` header or Ideas (2nd+ pass; KEEP VERBATIM = everything already named
in the header notes).

## Forks
| fork | files | scratch dir | §12.2 rows reserved (use at most 2 per file; domain-native non-§12.2 ideas need no claim and are preferred) |
|---|---|---|---|
| A | gen-relay-psychedelia, iridescent-oil-slick | `<S>/a/` | Thin-film phase (oil slick only), Surface tension, Boussinesq buoyancy, Isotropic 9-point Laplacian |
| B | gen-cosmic-web-filament, volumetric-cloud-nebula | `<S>/b/` | Henyey–Greenstein, Beer–Lambert, Soft inverse-square, Rayleigh / blackbody, Golden-angle layout, Energy-conserving bloom |
| C | gen-luminescent-silica-diatom-swarm, gen-celestial-quantum-glass-dragonfly | `<S>/c/` | Step-count AO, Over-relaxed sphere tracing, SDF curvature, Fresnel–Schlick, Additive domain twist, Cauchy dispersion, Fold count as material |
| D | ferrofluid-spikes, liquid-warp | `<S>/d/` | Vorticity confinement, MacCormack advection, Damped wave equation, Deep-water dispersion, Shallow-water continuity, Speed-thinning, Semi-Lagrangian smudge |
| E | liquid_crystal_birefringence, gen-topological-phase-weave | `<S>/e/` | Snell vector refraction, Airy disc, Orbit trap, Lens-flare ghosts |

`<S>` = `/tmp/claude-0/-root-image-video-effects/801633d6-7c60-4951-a5a6-d0e72d2a1b44/scratchpad`.
HEAD copies (prelude sits next to them): `<S>/headsrc/<id>.wgsl`. HEAD renders `<S>/head/<id>_t{4,17}.png` (three panels:
rgb | over-white | alpha; storage rows unflipped). Sheets `<S>/head_sheet_{1,2}.png` (non-image rows flipped) and
`<S>/head_appview.png` (t=4 as the app presents it: gamma 1/2.2). `python3 <S>/appview.py <out> <png…>` builds the same view for
your renders (384x224 panels; it flips every file whose name does not start with `liquid-warp` / `liquid_crystal_birefringence`).

## HEAD baseline (coordinator; 384x224, 40 frames, JSON default params, mouse 0.5,0.5 up, audio 0.3,0.2,0.1; the two image files use
## the thumbnail scene + 0=near synthetic depth)
| id | params p1..p4 | meanL / meanA (t=4) | what the coordinator SAW (verify, do not trust) |
|---|---|---|---|
| gen-relay-psychedelia | .55,.75,.35,.4 | .553/.727 | pale pastel washes, very low contrast (stdL .06) |
| iridescent-oil-slick | .5,.3,.5,0 | .507/.998 | dense high-frequency marbling, heavy aliasing |
| gen-cosmic-web-filament | .33,.4,.35,.4 | .165/.061 | concentric rings + confetti speckle; alpha nearly zero everywhere; ~300 ms/frame |
| volumetric-cloud-nebula | .5,.5,.5,.5 | .955/.855 | THE FRAME IS PURE WHITE (stdL .004). ~800 ms/frame. Broken |
| gen-luminescent-silica-diatom-swarm | 1.0,1.5,1.33,1.0 | .362/.515 | repeated teal pods; hard dark vertical seam at screen centre and a horizontal band; ~470 ms/frame |
| gen-celestial-quantum-glass-dragonfly | 1.5,3,1.45,2 | .266/.184 | flat cyan discs with two ribbon wings; reads weakly as a dragonfly; ~280 ms/frame |
| ferrofluid-spikes | .5,.5,.5,.5 | .020/.53 | nearly black, small star at the pointer |
| liquid-warp | .5,.5,.9,.2 | .514/.999 | photo washed to violet, blocky patches, confetti speckle |
| liquid_crystal_birefringence | .5,.5,.3,.2 | .539/.682 | photo almost lost under grey wash; hard magenta blobs at the pointer and left edge |
| gen-topological-phase-weave | .5,.5,.3,.7 | .345/.701 | rainbow rings cut by hard black dash patches (alpha 0) |

Param ranges are NOT all 0..1 (diatom, dragonfly). Check each JSON.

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
4. Header: keep every existing `Ideas:` item, append `, 2026-11-30` to `Upgraded:` and the new idea names to `Ideas:`.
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
params or ids. Work ONLY in `/root/iv-sonnet-batch-64` and your scratch dir (shell cwd resets to the main checkout
`/root/image_video_effects`, which belongs to another session: use absolute paths or `cd /root/iv-sonnet-batch-64 && …` in every
call). `pkill` only with a `"[p]attern"` naming your own scratch files. Do not re-delegate to other agents.

## Report back (≤ 25 lines)
Per shader: ideas (one line each, with formula row if any), rescues (and the proof on HEAD), A packing, diff-vs-HEAD pixel %,
meanL before → after, timing ratio, gates N/N, anything unverified and any open call for the user.
