# COMMON — sonnet/batch-59 (tensor flow, warps, mycelium, cosmic web)

Worktree: `/root/iv-sonnet-batch-59` (branch `sonnet/batch-59`, from origin/main ab23d78c). Law: `docs/SHADER_UPGRADE_BATCH.md`
§0–§12. Notes dir: `agents/swarm-outputs/claude-2026-11-29-sonnet-batch-59/` (gitignored; coordinator uses `git add -f`).
`node_modules` is symlinked; `agents/mr*.mjs` are gitignored harness copies.

User's message was only the ten ids. All ten already have an `Ideas:` line (2nd+ pass for every file; KEEP VERBATIM =
everything already on that line and in the header).

## HEAD baseline (coordinator; 384x224, 30 frames, tEnd 4 s, defaults, mouse 0.5,0.5 up, audio 0.3,0.2,0.1; image files use the thumbnail scene + synthetic 0=near depth)

`<scratch>` = `/tmp/claude-0/-root-image-video-effects/35978f90-c7bb-45b8-a733-6fc9ea150267/scratchpad`.
HEAD copies (with `_prelude.wgsl`, `_std/`): `<scratch>/headsrc/<id>.wgsl`; renders (rgb | over-white | alpha panels, storage
rows unflipped): `<scratch>/head/<id>.png`; sheet `<scratch>/head_sheet.png` (generative rows flipped as the app shows them).
Script that made them: `<scratch>/baseline.py`.

| fork | id (public/shaders/<id>.wgsl) | defaults p1..p4 | meanL / meanA / frameMs | what the coordinator SAW (verify, do not trust) |
|---|---|---|---|---|
| A | conv-structure-tensor-flow (image) | .3,.4,.5,.5 | .364/.188/65 | colourful painterly flow; blocky hue patches in the sky; very low alpha |
| A | spec-cooperative-edge-linking (image) | .3,.5,.3,.5 | .340/.362/258 | linked coloured edges over the photo; reads well |
| B | complex-exponent-warp (image) | .2,0,.5,.5 | .354/.856/27 | mirrored warped photo; alpha carries a fractal blob |
| B | vortex (image) | .5,.5,.5,.5 | .481/.995/55 | very subtle at defaults: a faint ring, photo nearly untouched |
| C | cosmic-web-structure (image input) | .5,.5,.5,.5 | .265/.534/135 | filaments over a photo that has hard blocky green/purple speckle and black horizontal bands — looks broken; find the cause |
| C | mycelium-network (generative) | .4,.5,.4,.5 | .049/.132/23 | sparse dashes and flat rectangular slats; does not read as a connected network |
| D | gen-showcase-crystalline-pulse (generative) | .5,.5,.5,.5 | .123/.410/19 | grey pill-shaped blobs in a disc; hardly crystalline |
| D | gen-quantum-resonance-lattice (generative) | 1.5,1,2,.5 | .192/.312/361 | reads well: octahedral lattice flight with chromatic fringes |
| E | gen-fractal-neuro-mycelium-lattice (generative) | 1,.5,1.5,1 | .562/.403/1194 | flat cyan wash — camera seems to be inside the geometry; stair-step bands; by far the slowest |
| E | gen-quantum-mycelial-neural-web (generative) | .5,1,.8,.2 | .051/.065/140 | three crossing fibres on black; reads as an axis cross more than a web |

## Engine facts (verified in earlier batches — re-check in `src/renderer/webgpu/` if one decides an edit)
- `plasmaBuffer` gets ONLY index 0. Audio = `plasmaBuffer[0].xyz`; never `config.y` (= rippleCount) / `zoom_config.x` (= time).
- `extraBuffer[0..2]` bass/mid/treble, `[3]` reserved, `[4]` historyHead, `[5..132]` FFT bins (engine-owned, read-only;
  reading them as parameters is a bug). `[133..255]` is zeroed every frame (full 256-float write), so NO persistent state
  there — a spring kept there never persists.
- `ripples[i]` = (x, y, startTime, 0); `.w` is always 0; count = `u.config.y`.
- `u.zoom_config` = (time, mouseX, mouseY, mouseDown); mouse y is top-down.
- Generative input mode presents storage row 0 at the screen BOTTOM; harness PNGs are unflipped. For `gen-*` / generative
  shaders view PNGs flipped vertically (PIL `ImageOps.flip`), gravity points to LOW storage rows, and a pointer effect
  acts at shader row `1 - mouse.y`. Do NOT "fix" a correct y orientation. Image-mode files: no flip.
- `readDepthTexture` is **0 = near, 1 = far**. The harness copies in this worktree now generate depth that way.
- C is a copy of last frame's A (exact `textureLoad` only).

## Failure checklist (every file, before writing a card)
1. Display ACES present, fed non-negative input; never tone-map stored raw state; never double tone-map.
2. Audio claim true; no dead audio paths.
3. A write / C read consistent; zero-C early return; state texels read as colour.
4. No writes to extraBuffer[0..132]; no state relied on in [133..255]; engine slots not read as parameters.
5. B: do not start using it.
6. `pow(negative, n)`; `ripples[i].w`; `fract(uv.x*resX)` (always 0.5); atan2 seams; camera inside geometry; alpha
   hardcoded 1.0; dead / saturated / shared sliders (sweep each of the four min→max and report % pixels moved);
   `fwidth`/`dpdx`; unconverged ray-march steps shaded as hits (speckle); NaN; hashes fed huge values (blocky speckle);
   per-pixel screen-size offsets; behaviour that changes with resolution (check 512x512 as well as 384x224).
   Slider ranges come from the JSON `params` (several are NOT 0..1) — check how the WGSL maps them.
Defect fixes are **rescues**: prove on HEAD (vary the input), list them, state loudly if the default picture changes
(pixel % + meanL). A rescue-only change does not bump `Upgraded:`.

## §12.2 row ownership (a row appears on at most one file; domain-native non-§12.2 ideas need no claim and are preferred)
- A: Wallis, Guided filter, Anti-halo, Density-weighted grain, H&D curve, Structure-tensor orientation (already in conv-…)
- B: Vorticity confinement, Brown–Conrady, Cauchy dispersion, Chroma delay line, Snell, Deep-water dispersion, Surface tension
- C: Rayleigh / blackbody, Henyey–Greenstein, Soft inverse-square, Golden-angle layout, Beer–Lambert
- D: SDF curvature, Fold count, Orbit trap, Airy disc, Lens-flare ghosts, Thin-film (only if already thin-film), Smooth iteration
- E: Step-count AO, Over-relaxed sphere tracing, Energy-conserving bloom, Fresnel–Schlick, Additive domain twist
Rows already in a file at HEAD stay and need no claim. Frame-hash strobing, generic spring/ripple overlays, IQ palettes as
the whole look: rejected. No new springs. Pointer/clicks only where the file already owns them.

## Per fork, in this order
1. Read each of your files + its JSON in full. Look at the HEAD render. Run the checklist; vary sliders / mouse / audio /
   time to find HEAD defects.
2. Write `BRIEFS-fork<X>.md`: Idea Card per shader + §12.1 interrogation answers (tactics 1,2,3,6) + formula admission —
   BEFORE any WGSL edit.
3. Implement 2 (max 3) NEW native ideas per shader in the existing main path, `// ── Idea n: …` comment at each. Ideas
   must be VISIBLE at defaults (report the pixel % each idea moves on its own, by disabling it). Saved `params`
   byte-exact. Keep A packing and state it. Clamp before `aces()`.
4. Header: keep every existing `Ideas:` item, append `, 2026-11-29` to `Upgraded:` and the new idea names to `Ideas:`.
5. JSON: append to `description` only when visible behaviour changed; `features` tags only when true; never touch
   `params`; `x-meta.upgrade.params` additive only.
6. Write `NOTES-fork<X>.md`.

**LOOK at your own output** (full-size and 3–5× crops, HEAD beside NEW, ≥2 times, flipped for generative). Numeric gates
have passed before on ideas that read as artefacts: hard cut-outs, white scribbles, clipped glow blobs, stair-step seams.
If a viewer would call it a glitch, tone it down or replace it.

## Verify (SwiftShader; no visual-QA claim)
- Render: `node agents/mr_wide.mjs <wgsl> <out.png> <WxH> <frames> <tEnd> <p1,p2,p3,p4> <mx,my,down> <bass,mid,treb>`;
  env `SRC=img SCENE=public/fixtures/thumbnail-scene.png` for image files, `T0`, `MPATH`, `RIPPLES='x,y,t,0;…'` (3rd
  value is written as-is into ripple.z = absolute start time), `NODEPTH`, `SHIFT`, `RAW=<file>` (float dump).
  `agents/mrb.mjs` with `AUDX=<fftval>` also writes extraBuffer[0..2] + FFT bins. W*16 must be a multiple of 256
  (384 and 512 work). Give a path under `<scratch>/headsrc/` for HEAD (prelude sits next to it) and `public/shaders/`
  for new. Compare HEAD vs NEW at defaults AND exercised sliders/mouse/audio; check NaN, not blank/saturated.
- Time: `node agents/mr_ab.mjs <size> <cycles> <params> <mouse> <audio> <HEAD.wgsl> <HEADcopy.wgsl> <NEW.wgsl>`
  (`SRC=img` env for image files). Include a byte-identical HEAD copy as a control. ≥4 rounds, ratio of min/p25.
  Cap ≤ ~1.3× HEAD; trim if over. Box is shared by five forks (and possibly other sessions); coordinator re-times
  borderline files on a quieter box.
- Gates per file: `python3 scripts/wgsl_precommit_gate.py --files public/shaders/<id>.wgsl`;
  `node scripts/verify-naga-wasm.mjs --files public/shaders/<id>.wgsl`; `python3 scripts/audit_dead_sliders.py --files <id>`;
  `npm run audit:extrabuffer`. WGSL reserved words (`demote`, `target`, `array`, …) only fail in naga.

## Do NOT
Commit, push, `git stash`, `checkout`, `reset`; touch another fork's files or shared generated files (shader lists,
search index, `reports/`, `src/contracts/*`, ledger) — coordinator does those. If a gate command regenerates `reports/*`,
leave it. No new params or ids. Work ONLY in `/root/iv-sonnet-batch-59` and your scratch dir `<scratch>/<fork letter
lowercase>/` (shell cwd resets to the main checkout `/root/image_video_effects`, which belongs to another session: use
absolute paths or `cd /root/iv-sonnet-batch-59 && …` in every call; never leave the shell cwd inside another directory).
`pkill` only with `"[p]attern"` naming your own scratch files. Do not re-delegate to other agents.

## Report back (≤ 25 lines)
Per shader: ideas (one line each, with formula row if any), rescues (and the proof on HEAD), A packing, diff-vs-HEAD
pixel %, meanL before → after, timing ratio, gates N/N, anything unverified and any open call for the user.
