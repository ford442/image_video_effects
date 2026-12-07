# COMMON — opus/batch-43 ("the densest shaders missing the read")

Worktree: `/root/iv-opus-batch-43` (branch `opus/batch-43`, from origin/main 64e0ff34). Law: `docs/SHADER_UPGRADE_BATCH.md`
§0–§12 (read §0, §2, §3b, §8, §12.8, §12.9 I). Notes dir: `agents/swarm-outputs/claude-2026-12-06-opus-batch-43/` (gitignored;
coordinator uses `git add -f`). `node_modules` is symlinked; `agents/mr*.mjs` are gitignored harness copies.

User's message: "opus/batch-43 … These are the 10 densest shaders missing the read. The multipass caution stays in its prompt",
plus "the three ACES leftovers: aurora-rift-pass1, aurora-rift-2-pass1, digital-glitch-pass1" (fork F, own rules below).
The ten (forks A–E) are dense (430–452 lines), ALREADY upgraded 3–4 times (KEEP VERBATIM = everything in the header `Ideas:`
line), already read `plasmaBuffer[0]`, and NONE reads `dataTextureC` (mantis-shrine only mentions C in a rescue comment). Two are
IMAGE-input (gemstone-fractures = distortion, parallax_depth_layers = artistic: `SRC=img`, no y flip); the rest are generative.
Each of the ten has TWO jobs:
 (a) THE READ: add an exact `textureLoad(dataTextureC, coord, 0)` (or at a native advected/offset coord, clamped in-bounds,
     still textureLoad) that drives something NATIVE to this subject: e.g. phosphor/afterglow persistence of emissive parts,
     motion-smear along the subject's own motion (moth wing flaps, manta wakes, neural spikes travelling), dust/light echo
     decay, slow cooling of hot metal, a §12.9 I row (chroma-preserving decay, motion mask, neighbourhood-clamped history,
     per-channel lag). The C read must be part of a named idea, not a generic full-frame `mix(cur, prev, 0.9)` blur.
     It must not smear the whole static frame, must not strobe, must start correctly when C is all zeros (first frame /
     slot switch: no zero-C early return, no fade-in from black longer than ~0.5 s), and must not run away (bounded gain < 1,
     clamp, no exponential brightening at t=600 or under sustained loud audio).
     PACKING: these files write ACES display RGBA into A (check each header's `A packing:`). C is therefore DISPLAY colour.
     Mix history in display space (after aces) or decode exactly; never feed C back into HDR before aces (compounds tone
     mapping). Alpha: decide what alpha in A means and whether the C alpha is usable; keep the alpha semantics HEAD had.
     Depth stays geometry.
 (b) IDEAS: 2 (max 3) NEW native ideas per §0 in total, of which the C-read idea counts as ONE (it must be a real visual
     idea with a name). So: the read-idea + 1–2 more subject-native ideas. Audio is already wired; reuse it where native.
If `temporal` is missing from JSON `features`, add it when the C read is visible.

## Forks
| fork | files | scratch dir |
|---|---|---|
| A | gemstone-fractures (image, `shader_definitions/distortion/`), gen-brutalist-monument | `<S>/a/` |
| B | gen-prismatic-cyber-chrono-void-tortoise, gen-biomechanical-neural-mycelium | `<S>/b/` |
| C | gen-chromodynamic-glass-labyrinth, gen-symbiotic-bismuth-crystal-dragon-core | `<S>/c/` |
| D | gen-ethereal-cyber-aurora-mantis-shrine, parallax_depth_layers (image, `shader_definitions/artistic/`) | `<S>/d/` |
| E | gen-quantum-mycelial-neural-web, gen-sentient-quantum-chrono-leviathan-moth | `<S>/e/` |
| F | aurora-rift-pass1, aurora-rift-2-pass1, digital-glitch-pass1 (MULTIPASS — see "Fork F" below) | `<S>/f/` |

## Fork F — the three ACES leftovers (MULTIPASS CAUTION)
These are pass 1 of JSON `multipass` pairs (`nextShader` → `*-pass2`; HEAD copies of the pass2 files are in `<S>/headsrc/`).
They already read C; they were flagged as "ACES leftovers" because they apply no ACES. Pass 1's A is a RAW DATA FIELD for pass 2
(aurora: RGB colour + A density; glitch: displacedUV.xy, intensity, blockSeed), so ACES on pass1's A would CORRUPT pass 2:
never tone-map it. First establish, from `src/` (framePlan.ts compileChain / multipass handling — verify, do not assume; batch-39
found a Tier B chain runs all steps in ONE slot, C = previous frame's A with no copy between steps, last step's writeTexture
wins, shared params) and from the pass2 source: which texture pass 2 actually reads pass 1's field from (and whether pass 2's own
A write clobbers it before pass 1 reads C next frame), whether pass 1's writeTexture is ever visible (alone in a slot? when
selected directly from the catalog?), and where ACES belongs (pass 2, which already applies it?). Then decide per file:
  - ACES: if pass1's writeTexture is visible when pass1 is used alone, a display-path ACES (+ semantic alpha) on writeTexture only
    is the fix; if it is never visible, document "no ACES by design" in the header and change nothing. Do not touch pass2 unless a
    real defect makes pass1's field unreachable (then it is a rescue + open call).
  - IDEAS: 2 (max 3) NEW native ideas in pass 1's field generation that are VISIBLE in the composed pass1→pass2 output, keeping the
    A packing byte-compatible with pass 2. Verify by rendering the chain (write a private `agents/mr_chain_forkF.mjs` that runs
    pass1 then pass2 with the engine's real texture routing) — a pass1 render alone proves nothing.
Timing cap applies to the pair.

## FRAME GRAPH FIRST
Before changing ANY textureStore or adding the C read, write the file's frame graph in your BRIEFS: what A stores per texel,
whether A is display/ACES, alpha meaning, depth meaning, and that no other shader chains into/out of it (none is in a
`nextShader` chain or JSON multipass as of 64e0ff34; re-check `grep -rn <id> shader_definitions`). C = previous frame's A
in the same slot. Remember the app may switch slots / resize: C may hold another effect's picture for one frame — the read
must converge fast and not latch onto it.

`<S>` = `/tmp/claude-0/s/560075958127/scratchpad`.
HEAD copies (prelude next to them): `<S>/headsrc/<file>.wgsl`. Each fork renders its own HEAD baseline first.
JSONs: `shader_definitions/generative/<id>.json`.
§12.2/§12.9 formula rows: max 2 per file; run `npm run upgrades:idea-usage` and avoid SATURATED rows; domain-native ideas
from the subject itself are preferred. Do not reuse an overlay another fork is likely to use (no generic spring cursor /
ripple rings / IQ palette / generic "trails").
COST: these are the densest files; cap is ≤ ~1.3x HEAD frame time. A C read is one textureLoad; keep extra work cheap.
Temporal verification: the harness runs N frames with the A→C copy, so render ≥40 frames and compare frame N vs N-1 behaviour;
also render with only 1–2 frames to prove the zero-C start is fine.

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
7. (mantis-shrine) its header lists a rescue about a bogus HEAD C read: the new read must be a real one.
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
params or ids. Work ONLY in `/root/iv-opus-batch-43` and your scratch dir (shell cwd resets to the main checkout
`/root/image_video_effects`, which belongs to another session: use absolute paths or `cd /root/iv-opus-batch-43 && …` in every
call). `pkill` only with a `"[p]attern"` naming your own scratch files. Do not re-delegate to other agents.

## Report back (≤ 25 lines)
Per shader: ideas (one line each, with formula row if any), rescues (and the proof on HEAD), A packing, diff-vs-HEAD pixel %,
meanL before → after, timing ratio, gates N/N, anything unverified and any open call for the user.
