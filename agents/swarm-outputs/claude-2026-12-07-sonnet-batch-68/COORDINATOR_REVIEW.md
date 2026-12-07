# COORDINATOR_REVIEW — sonnet/batch-68

Request (2026-12-07): "plasma: interactive-pixel-wind-structure, quantized-ripples, gen-harmonic-ferrofluid-kinetics, chronos-brush-explosion,
cursor-aura-explosion, perspective-tilt, impasto-swirl, chroma-threads-gabor / rd-on-video-pass2, which still writes somewhere other than
dataTextureA, so it should check the pass graph first".
Base: origin/main acb0cb29 (#1785). Worktree `/dev/shm/iv-sonnet-batch-68` (tmpfs, volatile: nothing was committed when this was written).
Real-GPU visual QA: NOT done (SwiftShader only). Everything below is SwiftShader numbers.

## Verdict per file

| id | ideas added (2026-12-07) | audio (bass / mid / treble) | vs HEAD at silence | audio vs silence (frame %) | cost new/HEAD (min-of-mins, median) |
|---|---|---|---|---|---|
| interactive-pixel-wind-structure | dashed saltation; eddy cascade | gust cells / eddy depth / grit lift | 44.7 % | 38.7 / 30.4 / 48.6 | 1.02, 1.06 |
| quantized-ripples | wall reflection; shoaling | speaker swell / ring-down / capillary wavelets | 48.3 % (two taps) | 52.3 / 35.6 / 29.0 | 1.12, 1.21 (2 taps); 1.26, 1.24 (6 taps + audio) |
| gen-harmonic-ferrofluid-kinetics | studio-strip reflection; magnet lean and growth (held) | field strength / Faraday pattern / gloss | 24.7 % | 14.4 / 14.4 / 2.9 | 1.23, 1.21 (default); 0.96, 1.00 (held + audio) |
| chronos-brush-explosion | fracture shards; stale-frame chill | thaw hold / meniscus slosh / shard shiver + seam flare | 0.69 % (stroke), 7.5 % inside the stroke | 7.2 (bass, after) / 1.9 (mids) / 0.3-0.7 (treble) | 1.07, 1.24 |
| cursor-aura-explosion | parhelic circle; upper tangent arc | halo swell / second bow / ice glitter | 3.81 % | 33.6 / 4.4 / 2.5 (fork A's numbers) | 0.87, 0.88 |
| perspective-tilt | glossy-coat glare; catch-light shading; footprint-aware smear | hanger sway / softbox swing / coat roughness | 7.6 % at rest (mostly the texel-centre rescue) | 24.7 / 81 (max 9/255) / 1.9 off-spot, 85 on-spot | 1.16, 1.12 |
| impasto-swirl | dry-brush tooth catch; craquelure | knife pressure / hand speed / wet glint | 13.0 % (rgb > .02) | 12.7 / 0.8 / 14.0 | 1.18, 1.27 |
| chroma-threads-gabor | pointer-lit silk sheen; slub | pluck / ply twist / sympathetic shimmer | 44.8 % (density .5) | 12.9 / 59.1 / 42.2 | 0.95, 1.02 |
| rd-on-video-pass2 | UNCHANGED (verified) | already has bass + treble plasma from #1784 | – | – | – |

Cost: all eight are under the 1.3x cap in min-of-mins AND in median (largest: ferrofluid default 1.23, perspective-tilt 1.16, impasto 1.18,
quantized-ripples 1.26 at six taps with audio). Measured with the interleaved min method (`/dev/shm/r68/timeall.sh`, 6 rounds x 10 frames, 256 px) at
load average ~3 after the forks had finished. Earlier numbers in the fork notes (taken at load 25-48) are noise and are superseded by this table.
Ferrofluid is the closest to the cap; the earlier loaded run (load ~13) gave 1.26 min-of-mins / 1.15 median, consistent.

## rd-on-video-pass2 (the user's pass-graph question)
Checked against `src/renderer/webgpu/framePlan.ts` and `slotDispatch.ts`: a Tier B `nextShader` chain is ONE slot; the feedback copy runs once after
the chain, B -> C first then A -> C, so A wins. Pass 1 writes A; pass 2 writes B + writeTexture; pass 3 writes writeTexture last. So pass 2's B write is
overwritten in C by pass 1's A and its writeTexture by pass 3: it is dead in the app on purpose. Moving the write to A would overwrite pass 1's
chemistry (pass 2 runs after pass 1). It already reads plasma (bass, treble) since sonnet/batch-67. File left exactly as it is, no commit touches it.

## Mechanical checks (re-run by the coordinator on the final tree)
- `wgsl_precommit_gate` 8/8 (naga OK, bindgroup compatible, 0 pasted headers, 0 extraBuffer violations); `verify:naga-wasm` 8 valid / 0 invalid.
- `audit:dead-sliders` 0 new (1428 defs scanned); `audit:extrabuffer` 0 new, 0 out-of-range.
- `npm run verify:shaders:fix`: all 11 shader gates pass. `npm run test:ci`: 238 files, 2215 passed, 1 skipped.
- `vite build --outDir` to tmpfs: built in 37 s. `npm run verify:toolchain-foundation`: 13/13 gates (the 2 naga-wasm failures are the known ratcheted
  optical-flow-advect / optical-flow-grade).
- `verify:clean-tree` could NOT be run as written because it needs a committed tree. Equivalent run instead: `wasm_renderer/prebuild.sh` + `npm run gen` on the
  edited tree left `git diff` + `git status` byte-identical (hash before == after), i.e. prebuild is idempotent over the regenerated search index, lists and
  source hashes. Re-run `verify:clean-tree` after the commit.
- `plasmaBuffer[0].x/.y/.z` reads exist in all eight; no `time * audio`; no extraBuffer state; every idea marker is in the WGSL and in the header `Ideas:`.
  No SATURATED formula (cauchy, beer-lambert, flare-ghosts, fresnel, ripple-front, inverse-square, spring, sdf-curvature, domain-twist, step-ao,
  thin-film, orbit-trap) appears in any added comment. JSON: `params` untouched in all eight; wind got additive `x-meta.upgrade.params`.
- Read in full by me: the chronos, quantized-ripples and pixel-wind diffs; the rest were checked mechanically and from the fork notes.
  The risky-math grep over the added lines (pow / normalize / sqrt / log) found nothing unguarded: `toLight.z` in chroma-threads is the constant 0.25;
  chronos `sqrt(f2) - sqrt(f1)` takes squared distances; quantized-ripples guards `distI > 0.0001`.
- Ledger: `upgrades:record --ids=<8>` recorded 8 changed, 0 new. The report files regenerated by the gates (dead_sliders, extrabuffer, wgsl_precommit,
  workgroup, catalog_drift, orphan, naga_wasm) were restored; only `reports/shader-upgrade-ledger.json` is kept.

## Rescues (listed apart from ideas)
- perspective-tilt: off-canvas pointer no longer collapses the card to a sliver (HEAD meanA .091 -> .967); the back of the card draws the board
  instead of the photo mirrored; texel-centre uv. LOUD: leaving the canvas snaps the card flat, there is no state to ease it.
- gen-harmonic-ferrofluid-kinetics: the held mound is placed where the pointer's camera ray meets the sheet (HEAD put it near the horizon, never under the
  cursor); texel-centre uv. Only held pictures move.
- quantized-ripples: the per-frame grain re-roll (27 % of pixels changed between frames 16 ms apart; 3.5 % with the grain frozen). At silence with no
  click the picture is pixel-identical to HEAD.
- the other five: none needed.

## Open calls (needs a human look or a real GPU)
1. **Ferrofluid framing**: the sheet fills only the bottom ~35 % of the frame (fog is total beyond ~10 units, camera looks straight ahead). Not changed;
   a pitched camera changes the whole default picture.
2. **perspective-tilt leaving-canvas snap** (above) and glare strength: the glossy-coat glare is a print-only addition before ACES.
3. **quantized-ripples shoaling 0.35** is a taste call: halve it if bent rings read as damage on photos with a hard-edged depth map. If cost ever
   matters, drop the per-ripple depth read first (global 0.5 reference) and keep the wall. The default picture after a tap is busy (carried from
   batch 66) and these ideas add a little. With one click ever made, `rippleCount > 0` stays true and the held-pointer fallback never runs again.
4. **chronos stale-frame chill (0.45)** is invisible on a still by construction (frozen == live); only video shows it, and it was proven only with a
   seeded mismatched C. Strength may want halving after real-footage QA. A held loud bass keeps strokes standing longer than the Decay slider says (cap +0.30).
   The shard shift is a fraction of frame height (2.5 px at 384, 7 px at 1080), so its look scales with resolution.
5. **aura bass swell** moves the radius by up to 0.04 (16 % of the default 0.25) at kick rate, and HEAD's interior channel scramble re-forms as the radius
   moves, so on a real GPU at beat rate the disc interior may boil: halve the 0.04 if so. The treble glitter cells are hard-edged squares (~2 px at 384).
   Parhelic circle weight 0.40 was judged from SwiftShader PNGs only.
6. **impasto idea 7** reshapes the stroke at the default Canvas Texture 0.2 (13 % of pixels); lower the `3.0` in `skipAmt` if it is too much (slider 0 stays
   HEAD). Mid is nearly invisible on a photo (the stir is subtle). Craquelure reads as polygon cell walls, not branching cracks.
7. **chroma-threads slub** moves ~41 % of pixels at defaults (lower the `0.14`); the sheen is a quiet +0.008 meanL and shows more on darker photos;
   HEAD's pointer highlight blob is not aspect-corrected while the new sheen is. The Gabor kernel is not zero-mean (constant pi/4 orient on flat grey,
   whole-frame pastel wash is the HEAD look): carried over, a user decision, not touched.
8. **pixel-wind**: `eigenvec` is the gradient direction, so the LIC streaks smear across edges although the header says "along the flow". Left as the
   file's look; flipping it would be a reimagining.

## Process flags (read these before trusting the batch)
- **Treble maps to a glint / gloss family on five of eight files** (perspective-tilt coat sparkle, ferrofluid spec power + crest glint, aura ice glitter,
  impasto wet glint, chronos seam flare). It is each effect's own noun (coat, liquid, ice, wet paint, ice seams), the other three differ (capillary
  wavelets, grit lift, thread shimmer), but the family overlap is real and the contract asked for no two identical mappings.
- **The briefs cannot prove cards-first**: BRIEFS mtimes are 05:21 (coordinator), 05:42 (A), 05:55 (C), 06:03 (B) against WGSL mtimes 05:24-06:01, and fork
  A's BRIEFS and NOTES share an mtime to the millisecond. The forks amended their briefs after measuring (fork C records its amendments inside the file).
  The coordinator's own briefs were written before the WGSL; I cannot show that for the forks and do not claim it.
- Two files name the same §12.9G row (Voronoi cell walls): chronos fracture shards and impasto craquelure. That is the allowed maximum of two.
- Forks measured cost at load 25-48: their ratios are noise. Only the table above is trusted.
- The summary-level claim for ferrofluid "rest vs HEAD 24.7 %" is mostly idea 6 (the reflection), which is by design the visible part of the idea.
- Nothing was viewed on a real GPU or a real video source; chronos idea 6 and every audio mapping were checked against constant synthetic audio only.
