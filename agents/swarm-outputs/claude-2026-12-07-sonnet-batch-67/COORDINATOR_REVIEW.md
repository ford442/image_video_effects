# sonnet/batch-67 — ACES (infinite-spiral-zoom, chrono-luma-slit-scan) + plasma (rd-on-video-pass2/3)

User brief (2026-12-06/07): "infinite-spiral-zoom and chrono-luma-slit-scan need ACES. rd-on-video-pass2 and
rd-on-video-pass3 need plasma, and pass2 also writes somewhere other than dataTextureA, so it should check the
pass graph first." Worktree `/root/iv-sonnet-batch-67`, branch `sonnet/batch-67` from origin/main 64e0ff34. Four files, done
by the coordinator alone (no forks). No overlap: not in cursor/batch-67 (#1776), grok batch-67, cursor/batch-69, or any
notes dir. All four were already upgraded, so KEEP VERBATIM = every idea named in each header `Ideas:` line.

Harnesses (scratch, not committed): `mr_chain.mjs` = `shader-minirender` made chain-aware (one slot, C = previous frame's A,
B then A copy order as `getFeedbackCopyOrder`), `mr_hist.mjs` = batch-52's engine-faithful history-ring harness.

## Pass graph for rd-on-video (checked first, as asked)

Verified in `framePlan.ts` `compileChain` + `slotDispatch.ts`, then reproduced with the chain harness:
- `multipassRegistry`: pass1 -> pass2 -> pass3. Selecting pass N runs the chain from N. One slot, shared params
  (pass 2 and 3 see pass 1's sliders when chained).
- Chain `writesDataA` = pass 1 (A), `writesDataB` = pass 2 (B), pass 3 writes neither. Feedback copies run B then A, so
  **A (pass 1 chemistry) wins in C**; pass 2's B never feeds anything in a chain that includes pass 1.
- Every step reads the slot input as `readTexture` and C = previous frame's A (no copy between steps); the last step's
  `writeTexture` is what is shown. So **pass 2's picture is never on screen** in any chain (pass 3 overwrites it), as
  opus/batch-39 found. Rendering `[pass1, pass2]` as a chain (the only way to see it) shows the Turing colour map;
  the full chain shows pass 3's composite.
- Consequence for this batch: pass 2's writes (`dataTextureB`, `writeTexture`, depth) and every C read are **unchanged**.
  Adding an A write to pass 2 would overwrite pass 1's (U, V, luma, activity) state with palette colour and corrupt the sim.

## Idea Cards

### infinite-spiral-zoom (ACES; plasma already read)
IDENTITY: Mobius drift into a log-polar Droste zoom, dark frame on each log wrap, depth chroma, upstream trail.
KEEP VERBATIM: 4 params + roles, Mobius, log-polar, chromatic split, ripple twist, upstream trail load, frame band, seam glow.
ADD: 1. moulded frame bevel (outer lip catches a top-left key light where the ring normal faces it, inner lip on the other side);
2. pole star at the vanishing point, spikes = symmetry folds (`cos(branches * angle)`), treble lifts it.
RESCUES (proved on HEAD): (a) bass multiplied absolute time (`zoomSpeed * (1 + bass*0.2)`) and mids multiplied `u_c`
(which contains time): HEAD's bass response grows with uptime (min-to-max bass 0 vs 0.3: meanAbs 0.2027 at T0=0, 0.2684 at T0=600;
px>8/255 91.0 % -> 98.6 %); new is T0-independent (0.2010 / 0.2033; 88.7 % -> 90.8 %): constant rate + bounded `bass*0.25` offset,
mids twist rides log(r) only. Identical at silence. (b) pointer parks at (-1,-1) off-canvas and was clamped to the top-left
corner: HEAD off-canvas vs centre moves 100 % of pixels, new 0.0 %. (c) the `extraBuffer[133..139]` spring was inert
(engine zeroes it; the racing reads equal the raw values) -> removed, picture-identical. (d) reversed-edge `smoothstep` on the frame
band -> in-order form. (e) `uv` texel-centre.
A PACKING: pre-ACES colour in A (HEAD: soft-ceiled display colour); `writeTexture` = ACES. C is read as pre-ACES so tone mapping does not compound.
MEASURED: ACES alone moves meanL .376 -> .474 (99.8 % px, the expected ACES-on-photo shift: the open call below). Bevel alone 4.4 % px,
pole star alone 9.4 % px (>2/255). Four sliders min->max: 94-100 % px. nan 0 (silence / audio 1,1,1 + off-canvas pointer + T0=600 / held + ripples).
Timing (6 interleaved rounds, median of per-round min): 1.00 (0.90-1.18).

### chrono-luma-slit-scan (ACES)
IDENTITY: luma -> frame age slit-scan with H/V runners, windows onto the oldest frame, shutter, smear, wake, isochrones, long exposure.
KEEP VERBATIM: everything in the header `Ideas:` line, 4 params, alpha formula, ring wrap at `textureNumLayers`.
ADD: 1. hand slit: while the pointer is held a crosshair of slits (0.014 height-units wide) follows it and opens onto the oldest frame;
2. focal-plane curtain: age ramps down the picture (`uv.y * 2.4 * spread`, zero on a 1-2 layer ring), so moving verticals lean.
RESCUE: Original Blend at 0 starved the ring (it only re-reads its own output): HEAD meanL 0.051 (black) at 0 and 0.116 at 0.02 after 60 frames;
floor of 0.04 -> 0.207 at 0 (dim, no longer black). Slider 3 still spans 0.207 .. 0.414.
**ACES and the ring (the finding of this file):** the ring stores the presented frame (`frame.ts` copies `blitReadTex`), i.e. this shader's own
previous ACES output. 150 static frames, meanL / stdL: HEAD .297/.095; plain `aces()` .711/.031 (contrast collapse: the catalog ACES fit
has a stable fixed point at 0.728 and an unstable one at 0.062); ACES + exact inverse on every ring read .416/.094 = `aces(HEAD)` to
0.0009 mean abs, 0 % px > 8/255. `acesInverse` is the closed-form quadratic root (clamped to y <= 0.98); the live frame is never decoded.
Same trap applies to any other history-ring shader that adds ACES (e.g. temporal-slit-scan uses plain aces: not checked here).
**Dropped idea:** a "slit lamp" (HDR core on the runners, to give ACES something to do) was built, then measured: a light injected per frame
is re-read through the ring at ~0.9 gain and piles up, meanL .42 -> .62 on a static scene. Removed; replaced by the curtain.
A PACKING: ACES display RGBA (unchanged in kind; HEAD had no ACES).
MEASURED: hand slit when released 0.0 % px, held 5.1 % px > 8/255 (moving scene). Curtain alone 46.9 % px > 8/255 on a moving scene (zero effect on a static one:
meanL .412 vs .416). Four sliders: 51-100 % px (slider 1 Warp 9.6 % px > 8/255, no ripples). nan 0 over ring depths 1/2/4/8, audio, held, off-canvas pointer, T0=600.
Timing: min 7.3-11.0 vs 8.7-9.8 ms, within noise (about 1.0-1.2).

### rd-on-video-pass2 (plasma; B only, never A)
IDENTITY: Turing colour map of pass 1's chemistry (palette by pattern, isochrone threads, substrate core, young-growth tint, counter-stain objective).
KEEP VERBATIM: palette, 2 isochrones, substrate core, young tint, counter-stain objective, B = pre-ACES palette rgb + pattern, no A write.
ADD: 1. colony halo: the Laplacian front glows (warm HDR rim, only where V is present), treble lifts it; 2. scan thread: a third contour whose level
sweeps 0.1..0.9 (`sin(time * 0.35 + bass * 1.2)`: constant rate + bounded bass offset).
RESCUES: reversed-edge smoothstep on the substrate core; `pow(negative, 2.0)` in the field-stop ring (negative base inside the objective, multiplied
by `held`, so NaN * 0 would still be NaN on a GPU that does not fold pow(x, 2.0)); both rewritten as in-order smoothstep / `q * q` (value-identical; SwiftShader folded
pow so nan was 0 on HEAD too).
MEASURED (chain [p1, p2] at 512, 100 frames, colonies seeded): new vs HEAD 28.1 % px > 8/255 at silence (halo 13.7 %, thread 14.5 %); pass 2's own audio response
24 %. meanL .461 -> .496. Timing alone: 1.08 (0.87-1.17). nan 0.

### rd-on-video-pass3 (plasma)
IDENTITY: composite of the Turing overlay on the video: luma gate, dye take-up, gate meniscus, microscope objective, agar sheen.
KEEP VERBATIM: gate, softness, glow, blend, dye take-up, meniscus, objective + field stop, sheen kernel (exact loads), no A write.
ADD: 1. orbiting lamp: the sheen's key light swings +-0.45 rad on a 28 s period around HEAD's azimuth (zero at t=0) with a bounded bass push; treble sharpens
the glint and lifts its gain; 2. gel shadow: where V is higher one step toward the lamp the video darkens (one more exact C load, 1.8 % of the height, gated by the luma mask and Blend).
RESCUE: same `pow(negative, 2.0)` in the field-stop ring.
MEASURED (full chain at 512, seeded colonies, held pointer): new vs HEAD 1.7 % px > 8/255, max diff .122 (the ideas live on the colony rims); pass 3's own audio response: bass 8.2 % px > 2/255, treble 1.3 %.
Timing alone: median 1.24 (best round 1.04; the first version was 1.37 until two constant-length `normalize`s went). nan 0.

## Gates
Per-file precommit 4/4 (naga, bindgroup, 0 extraBuffer violations, 0 pasted headers); `audit:extrabuffer` and `audit:dead-sliders -- --files` PASS (0 new dead sliders);
`npm run gen` clean; `verify:shaders:fix` 11/11; Vitest 238 files / 2215 passed (1 skipped). Not run on this working tree: `npm run build`, `verify:clean-tree`, `verify:toolchain-foundation`
(the VM's root volume was at 100 % with ~110 MB free, a build needs ~170 MB; see the hand-off) and real-GPU QA.

## Open calls
1. **ACES on a photo moves the picture.** spiral meanL .376 -> .474 (ACES alone). Both files are display-referred photo effects; the catalog's sibling (temporal-slit-scan) applies plain ACES the same way.
   If a lighter touch is wanted, scale the colour by an exposure constant before `aces()` (about 0.8 keeps mid-grey closer) or ACES only the added light. Left at exposure 1 as the brief said "need ACES".
2. **rd-on-video-pass2 is still dead in the app** (pass 3 overwrites it; A -> C beats B). Not changed. Options unchanged from opus/batch-39: fold the palette into pass 3, point pass 1's `nextShader` at pass 3, or make the family a Tier C graph.
   Its new halo / scan thread / audio are only visible when the chain ends at pass 2 (or in a graph).
3. **Pass 1 is outside this batch but unstable at the top of its sliders**: explicit Euler diffusion with D * dt = mix(.45,1.05,z) * mix(.3,1,w) exceeds the 0.25 five-point limit well before the sliders' max (default .72 * .65 = .47), and with dt = 1.0 and diffusion .93 the chain shows a checkerboard / pie pattern. Not touched.
4. **chrono's ring loop is slightly lossy at HEAD**: on a static scene the source is meanL .332 / stdL .123 and HEAD's 150-frame steady state is .297 / .094 (about 10 % dimmer, 24 % less contrast), most likely isochrone darkening re-entering the ring (cause not isolated). ACES lifts it back. Not redesigned.
5. spiral: the bevel and pole star are subtle by design (4 % and 9 % px); `0.45` / `0.9` in the file are the knobs. pass 3's shadow is quiet for the same reason (`0.5`, `0.018`).
6. Thumbnails of all four are now stale (ledger entries recorded); real-GPU look was not checked.
