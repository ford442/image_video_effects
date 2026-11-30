# sonnet/batch-62 — NOTES (forks A–E concatenated)

---

# NOTES — fork A (pixel-explode, pixel-sort-glitch)

SwiftShader only. No real-GPU visual QA. Scratch: `<S>/a/`. Briefs: `BRIEFS-forkA.md`.
"px" = % pixels differing > 2/255 in rgb. Measurements are in the block at the end.

## pixel-explode
Kept verbatim: grid from Scale, search radius from Detail, force from Intensity, wobble from Speed, bass radius / mids force,
click detonations, nearest-to-pointer z-order, ideas 1-5 (hashed spin, drop shadow, bevel, throw stretch, corner chip), treble
crackle, navy gap colour, ACES, saved params. A packing: ACES display RGBA, C unread.
Added
- Idea 6, card tumble: out-of-plane flip (hash x strength squared, clamped under pi) about one local axis. Face and shadow
  foreshorten (floor 0.2), past edge-on the tile shows a slate back with faint print-through, a side wall (up to ~0.45 of the
  half size) shows on the receding edge, faces dim as they turn away. Resting tiles have flip = 0 and shade as before.
- Idea 7, torn-socket embers: the gap pixel's own home slot glows along a ragged rim, red to orange to pale with that slot's
  blast strength, per-slot share so it does not read as a grid, flicker from Speed / treble, click craters cool with the ripple
  decay, Intensity 0 gives no heat. Adds coverage alpha.
Rescue
- Depth polarity. HEAD wrote gap = 0 and lifted tiles = larger; app depth is 0 = near, so HEAD put the holes in front of the
  tiles. Now tile = clamp(src*0.8 - lift*0.3), gap = 1. Depth output only; picture unaffected by this item.
JSON: `description` added (the file had none). `params`, features, x-meta untouched.
Open
- The embers fill what was a black hole at the pointer; at default settings it is a loud new focal point.
- Tiles squashed by the tumble leave more gap in the blast core than HEAD.
- Cost is dominated by HEAD's neighbour loop (169 tiles x up to 50 ripples per pixel at default Detail); not touched.
  Added per-tile cost is kept free of new trig (cubic fit for the tumble cosine, shared flutter sine). A `continue` gate for
  far tiles was tried (bit-identical output) and dropped: it was slower on SwiftShader (min 1.15-1.52 vs 0.94-1.18 without).

## pixel-sort-glitch
Kept verbatim: threshold + pointer-y mix + epicentre boost, three direction modes, window 1-32, flowSort branch, ideas 1-3
(anchored span rank sort, FFT-banded span length, span-end R/B slip), click tear, glitch noise, ACES, saved params.
A packing: edgeDir*0.5+0.5, edgeMag, mask (C unread).
Added
- Idea 4, long-stride sort lines: ~30 % of 3-px line bands (more with bass) sample at stride 4 with the same sample count, so
  their intervals run four times longer. Pixels sharing a residue share one span, so each is still a true rank sort.
- Idea 5, melt drips (§12.2B dropout bursts): ~30 % of 2-px lines (more with bass) let protected pixels look back along the axis
  and take the nearest bright texel with an exponential tail; length follows Sort Window Size, FFT band and bass; adds alpha.
- Both new ideas are off / on the base axis in Angular/Edge mode: with the per-pixel axis they hashed into confetti (first
  version, seen on renders). Angular drips run horizontally; Angular has no long-stride lines.
Rescues (both proved on HEAD; R1 changes the default picture)
- R1: `uv = gid/res` sampled texel corners. 1-px checkerboard with sorting off: HEAD flat 0.616 (std 0.000). Now texel centres,
  the whole picture is sharper.
- R2: Angular mode, default Edge Influence 0.5: `normalize(mix((1,0),(-1,0),.5))` = normalize(0). Test card with a red 6x6
  top-left corner: 558 red pixels along right edges of bright shapes on HEAD. Now falls back to (1,0).
JSON: description sentence. `params`, features untouched.
Open
- Drips over regularly spaced bright bars (the test scene's diagonal stripes) bridge them into a striped band.
- HEAD behaviour left alone: Angular mode is speckly (per-pixel axis); a held pointer and the 8 FFT columns vary span length
  per pixel, so spans crossing those boundaries are not exact permutations.

## Measurements
Thumbnail scene, defaults, mouse (.5,.5) up, audio .3/.2/.1, one frame at t = 4 (both shaders are stateless).

pixel-explode (384x224)
- HEAD -> new 25.0 % px, meanL .396 -> .379, meanA .920 -> .920.
- Idea 6 alone 24.6 % px; idea 7 alone 0.63 % px (the crater at the pointer; 0.95 % with idea 6 on, because squashed tiles open
  more gap). With both ideas disabled the colour output matches HEAD (0.00 % px), so the depth rescue does not touch the picture.
- Exercised (t = 17, params .85,1,.35,.8, held pointer off-centre, two clicks, audio .9/.7/.8): 56.5 % px, meanL .396 -> .376.
- Depth probe: HEAD gap 0.000 / resting tiles 0.612 / lifted tiles 0.824; new gap 1.000 / 0.410 / 0.118.
- Sliders min -> max (256x144), HEAD in brackets: Intensity 43.1 (43.0), Speed 33.9 (29.4), Scale 74.3 (73.7), Detail 21.7 (22.1).
- NaN 0 / no validation errors at all-0 and all-1 (t = 300, held, corner clicks).

pixel-sort-glitch (768x448)
- HEAD -> new 21.7 % px, meanL .430 -> .433, meanA .884 -> .885. Rescues alone (both ideas disabled) 19.8 % px, meanL .429.
- Idea 4 alone 2.14 % px; idea 5 alone 2.14 % px (small share of this mostly smooth test photo; both obvious in crops at bright
  edges). FFT bins at 1.0 on the textured card: 55.7 % px change vs FFT 0 (HEAD 32.8 %), vertical mode.
- Angular mode exercised (t = 17, held, click, audio .9/.7/.8): 26.5 % px, meanL .433 -> .442.
- Sliders min -> max (384x224), HEAD in brackets: Threshold 21.1 (15.9), Direction 8.2 (7.0), Window 12.0 (7.5), Edge 16.0 (15.3).
- NaN 0 / no validation errors at all-0, all-1 (t = 300, held, clicks) and threshold 1.

Timing (SwiftShader, load average 30-50 from the other forks; HEAD / new / HEAD-copy control alternated per frame)
- pixel-sort: four rounds (384^2 x1, 256^2 x3), min ratio 1.01 / 1.02 / 1.43 / 1.14 (control 0.93 / 0.98 / 1.29 / 1.14), paired
  median 1.02 / 1.26 / 1.02 / 0.87 (control 0.98 / 1.19 / 1.05 / 1.02) -> about 1.0-1.1x.
- pixel-explode (192^2, four rounds, final code): min ratio 1.18 / 1.18 / 1.18 / 0.94 (control 0.97 / 1.02 / 1.19 / 1.04), p25
  1.18 / 1.24 / 1.27 / 1.01 (control 0.93 / 1.06 / 0.99 / 0.94), paired median 1.18 / 1.10 / 1.10 / 1.02 (control 0.88 / 0.97 /
  1.17 / 0.94) -> about 1.1-1.2x. The first version (cos per tile) measured min 1.21 / 1.31 / 1.35 / 1.48, hence the trim.

Gates: precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer audit pass. Saved `params` and features identical to HEAD.

---

# NOTES — fork B (spatio-temporal-3d-conv, hyb-chromatic-circuit). SwiftShader only; no real-GPU or visual-QA claim.
Harness copies: `agents/mr_hist_forkB.mjs` (engine `repeat` u_sampler; env LAMP, LAMPOFF, NOISE, DUMP/RAWDIR), `agents/mr_wide_forkB.mjs`.

## spatio-temporal-3d-conv
Changes: ACES on display RGB + exact per-tap inverse (user request); idea 5 overdrive limiter (§12.2A anti-halo, sharpen mode);
idea 6 light painting (motion blur, domain-native); rescues R1, R2; kernel weights computed once (value-identical).
A packing: ACES display RGBA = writeTexture; ring = own display output, decoded on read. Params byte-exact. `upgraded-rgba` restored.

ACES regrade: 1.0→0.80, 0.5→0.62, 0.05→0.044. meanL (128², frame 39, audio .3/.2/.1) HEAD→new-without-ideas:
NR .2954→.4154, MB .3126→.4384, sharpen .2891→.4051.
Invariant |new(ideas+R2 off) − ACES(HEAD+R1)|, max rgb over moving frames: D=8 NR 1.7e-5, MB 1.9e-7, sharpen 7.9e-5 (alpha ≤1.3e-6);
D=1 ≤1.8e-7; D=4 ≤2.7e-5. Static 200 frames: NR 6.6e-6, MB 2.0e-7, sharpen 6.5e-4 (p99.9 6.4e-5), meanL flat (.4569/.4586/.4545).
(D=4 and static-200 ran before the kernel-once and idea-6 edits, neither of which changes the ideas-off output; D=8, D=1 re-run on the
final file.) The reference is HEAD+R1 because HEAD's edge ring wraps: against raw HEAD the border differs by up to .073.

Rescues, proved on HEAD:
- R1 `repeat` sampler + clamp to [0,1] blended opposite edges: static 60 frames, HEAD repeat vs clamp sampler, border ring mean .040 /
  max .071, two texels in .0004. Fixed by half-texel clamp.
- R2 NR normalised a near-zero weight sum to full trust: at Strength 1 the period-4 blinker latched dark with ghost streaks (seen in
  render). Gate saturate(2·accumW). Default NR with noise .12: changes 4.2 % px (max .182); error vs a clean reference there .029→.007.
  This DOES change the default picture (on top of ACES).

Ideas, % px moved by disabling each (256², moving fixture unless said):
- 5 overdrive limiter: 14.0 % >2/255 (4.9 % >.05, max .37); static .28 % (max .047).
- 6 light painting: moving 5.2 % (max .04); moving lamp 10.0 % (5.3 % >.05, max .18); loud audio 6.8 % (max .16); static .09 % (max .013).
  At Strength 1 + bass 1, lamp removed at frame 24: it fades slowly, max difference .41 at f28 → .25 at f69 (95 % trail weight).
- NEITHER IDEA SHOWS IN THE DEFAULT MODE (Mode 0, denoise). An NR idea (motion-gated spatial fallback) was tried and dropped: faint,
  and it increased error against a clean reference. A rear-curtain flash was tried and dropped (speckle).

vs HEAD: ~100 % of px (ACES); meanL (256², frame 29) .314→.431 NR, .322→.446 MB, .315→.427 sharpen.
Sliders (128², 0→1, % px >2/255) NR p1 23 / p2 2.9 / p4 9.0 (HEAD 29 / 6.8 / 15); noisy static NR p2 2.1, p4 20 (HEAD 3.2, 25) — less
reach because part of HEAD's swing was the R2 latch. MB p1 50 / p2 23 / p4 89. Sharpen 18 / 16 / 16. Mode 0→1: 16. (MB sweep ran
before the final idea-6 edit.) NaN 0 at extremes (MB at strength 1 starts translucent, meanA .32 at frame 23, alpha maths unchanged).
Timing (mr_ab_hist 256², interleaved, HEAD-copy control .95–1.16): ≈1.3× HEAD — AT the cap; single-round ratios 1.2–1.7. Cause: the
required per-tap decode (a variant without it ran 1.05–1.17×). Inverse rewritten in a cheaper exact form (float32 error 1.8e-5).
Unverified: a downstream slot's output in the ring would be decoded as if it were ACES (engine copies the FINAL frame).

## hyb-chromatic-circuit (revision 2, after coordinator review of the renders; supersedes the first circuit numbers)
Ideas (domain-native, no §12.2 row): 3 directed nets; 4 ground pour under solder mask; 5 series AC-coupling chip capacitors.
Revision: idea 4's per-cell moat + hatch (read as hex blocks / mesh, muddied the photo) replaced by a distance field to the real
copper (own traces, six neighbour-ring traces, populated pads), clearance .31 lattice units, flat green cast + thin lip. Idea 5's
black-bodied resistor (read as dirt at 1x) replaced by a tan capacitor with silver end caps, fillet, lit shoulder and contact
shadow, squared to the trace in pixels; selector now fract(sum²·29.7) <= .12.
Looked at HEAD vs new at 1x and 3x, defaults and loud audio; pour shape also checked as an amplified (new − pour off) image, and
Density 0 / 1. No hex-cell outline from the pour. Loud frames still show hex-shaped tint steps: HEAD's per-cell chroma offset and
glow hue (visible on the HEAD side too).
Pour contrast vs first version (defaults): mean |diff| on touched px .071 → .036, std of luma diff .021 → .011, px >.05 24.4 → 2.4 %.
It reaches more pixels (30 → 43 %) because it now runs up to the nets instead of filling only empty cells.
Field continuity (GPU readback, Trace Width .4 and 1): 0 steps larger than the pixel pitch among values < .40.
Chip placement (numpy): share .12; next collinear chip given a chip .09–.13; runs of three .0008–.0022 (independent ≈.0017). The
linear selector had .0039 on the 60° diagonal.
Own footprint at defaults (768×432, t=4 / 17, % px >2/255): idea 3 11.7 / 13.0; idea 4 42.6 / 42.6 (max .089); idea 5 1.8 / 1.8
(max .77).
Rescues, proved on HEAD:
- R1 upward neighbour ids floored into the row below → half traces: GPU trace-mask readback 25 of 317 drawn edges one-sided → 0 of 297.
  Changes which traces exist (26.6 % px >.05 against the same file without the fix).
- R2 packet clock = absolute time × live treble: t=100, treble .10→.11 moved 19.4 % px → 0.00 %. Treble now stretches the packet.
- R3 offset taps wrapped on the `repeat` sampler: repeat vs clamp, 57.6 % of the 3-px border band differed → 0.
Net checks: numpy float32, 12 902 nets consistent from both ends; GPU 297 edges, 0 with both ends in the same role (run before
revision 2; the direction code is unchanged).
Packet steps across trace midpoints 4.6 % → 0.7 % (inspected remainder = comet peak between samples).
A packing: ACES display RGBA (unchanged, C unread). Params byte-exact.
vs HEAD: defaults 77.5 % px (29.4 % >.05, was 48 %), meanL .510→.500; loud audio/other sliders 82.3 %, .514→.507.
Sliders 0→1: p1 95.5, p2 65.7, p3 77.3, p4 98.5 %. Extremes finite, no blank/saturated frame.
Timing (mr_ab 512², 6 rounds, HEAD-copy control .91–1.05): ≈1.3× HEAD, AT the cap: pooled min 1.28, per-round medians of min /
p25 / paired 1.31 / 1.29 / 1.33 (single rounds 1.20–1.47). To pay for the pour, its trace distance sits outside the loop and the
chip shadow is computed in the chip's own frame.
HEAD's stretched hex lattice and shared A/B cell ids are left as they were.

Gates (both): wgsl precommit PASS, naga-wasm PASS, dead sliders 0 new, audit:extrabuffer PASS.

---

# NOTES — fork C (gen-sentient-holographic-neuro-lace-matrix, gen-neuro-kinetic-bloom)

SwiftShader only. No real-GPU visual QA. Scratch: `<S>/c/`. Briefs: `BRIEFS-forkC.md`.
"px" = % pixels differing > 2/255 in rgb (harness picture, before the app's present gamma). Measurements are at the end.

## gen-sentient-holographic-neuro-lace-matrix
Kept verbatim: gyroid sheet, scale and channel offset, breathing wave, camera flight, march limits, fog, pointer pull node +
held bloom + vortex loops, saltatory bead timing, scan line + wake, glitch, 4 param roles, alpha / depth rules, ACES display A
(C unread), saved params. `map` is split into `laceQ` / `laceThick` / `map` with the same maths.
Added
- Idea 10, neurite filigree: the zero set of a 3x gyroid, read on the membrane at the hit, draws a thread network; the bead
  trains light it. Fades out by pixel footprint and grazing angle before it can alias.
- Idea 11, fenestrated membrane (§12.2F Beer-Lambert): cells between threads transmit exp(-0.8 * thick / |n.v|) and show the
  next lace layer. DEVIATION from the brief: not a second sphere trace (tried: ~1.85x cost) but 3 fixed samples of the sheet
  behind, composited front to back with soft coverage (no hit / miss, so no cut-out edges).
Rescues (proved on HEAD; both change the picture only where the pointer acts)
- R1 pointer vertically mirrored in Generative present.
- R2 dotted ring at the pull sphere's edge: HEAD's finite-difference normal straddled the jump of the 1 / lip factor there.
  The normal is now the analytic gradient (with the warp Jacobian), which has no jump. March and step counts are HEAD's.
Cost: the analytic normal replaces three `map` calls (within 0.4 % px of the finite-difference version with the same ideas),
the threads come from triple-angle identities on the lattice sine / cosine, and the march keeps the hit distance for the
bead strand mask. The see-through block written as a loop with a break measured 1.34-1.49x on SwiftShader; the same three
samples written flat render 0.0 % px different and measure about 1.1x.
JSON: one sentence appended to `description`; additive `x-meta.upgrade.params` mirroring the unchanged `params`.

## gen-neuro-kinetic-bloom
Kept verbatim: domain repetition, twist, mouse rotation, trunk / branch / fork / bouton layout, veins and displacement,
saltatory front and spacing, vesicle shell, march, fog, astrocyte haze, click ring shape, 4 param roles, ACES display A
(C unread), saved params. `map` now returns a struct.
Added
- Idea 7, myelin sheath and nodes of Ranvier (domain-native): pale lipid sleeves between multiples of `nodeSpacing`, bare
  narrow gaps where the spike lands; the sleeve mutes the vein glow. Changes the trunk radius (0.24-0.34 -> 0.17 at nodes,
  0.30-0.39 on sleeves).
- Idea 8, synaptic flash light (§12.2F soft inverse-square): 0.35 / (d^2 + 0.35) from the nearest bouton, timed to the release,
  on surfaces (screen-style add, so lit areas keep colour) and on the haze each ray crosses (capped). It is a pulse: clear
  when a near bouton fires, faint between. Raised once (first version moved 0.4-0.6 % at several times), then tamed twice.
- Seen on renders: in frames where a near terminal releases, large foreground branches go near-white. That also happens with
  both ideas disabled: it is HEAD's own spike / vesicle flash, now in the per-flora phase R1 and R4 restore.
Rescues (all five change the default picture or alpha)
- R1 cell id used floor() while the repetition uses round(): per-cell phases flipped half way through each flora.
- R2 pointer repulsion centre vertically mirrored and mostly off screen; now under the cursor on the z = 0 plane.
- R3 click rings vertically mirrored.
- R4 bass multiplied absolute time (pearling, release, conduction phase), so the picture jumped with bass, worse over time.
  Rates are now constant (equal to HEAD at silence); bass drives pearl depth and flash brightness.
- R5 alpha ignored fog: invisible tissue carried 0.25-1.0 coverage. LOUD: default meanA drops to roughly 23-39 % of HEAD.
  The single-slot present forces alpha 1 so the screen does not change from this; stacked slots will see the difference.
Also: the new sleeve / node / flash light fades out for hits closer than 0.6, because the orbiting camera sometimes starts
inside the tissue (e.g. t = 0). Such a frame is flat near-black on HEAD and flat very dim blue now (different capsule normal).
JSON: one sentence appended to `description`; features `+myelin-nodes-of-ranvier`, `+synaptic-flash-light`, and the untrue
`sprung-mouse-repulsion` renamed `mouse-repulsion` (no spring exists). `params` untouched.

## Open / not changed
- Bloom depth output is near = 1 (`1 - t/50`, background 0); the app convention is 0 = near. Left as is.
- Bloom: many far rays run out of steps and are shaded as hits (about 30 % of pixels, 1-2 % of those nearer than t = 12).
- Lace: whether the windows and threads stay calm in motion on a real GPU is unverified; judged from stills only.
- Lace: a specular glint that falls in a window dims with the membrane, so some HEAD highlights are fainter.
- Bloom: HEAD's floor / round seam is shown by an id-colour debug render of HEAD (two ids inside one flora; one id per
  repetition cell with round), not by a visible seam in a shaded frame.
- Outside my files: the present pass applies gamma 1/2.2 and writes alpha 1, so the app is brighter than harness PNGs.

## Measurements
SwiftShader, 384x224 unless said; defaults, mouse centre unheld, audio .3,.2,.1. meanL / meanA from the harness.

Timing (mr_ab, 256^2, median over rounds of per-round ratios, min / p25 / median):
| case | new / HEAD | HEAD copy / HEAD | rounds |
|---|---|---|---|
| lace defaults | 1.10 / 1.10 / 1.11 | 0.98 / 0.96 / 1.00 | 12 |
| lace held, complexity 1, loud | 1.10 / 1.10 / 1.15 | 0.97 / 0.98 / 0.99 | 6 |
| bloom defaults | 1.12 / 1.18 / 1.19 | 1.06 / 1.00 / 0.92 | 6 |

Lace, HEAD -> new
| view | px | meanL |
|---|---|---|
| t=4 | 78.4 | .246 -> .227 |
| t=17 | 79.1 | .244 -> .235 |
| held, loud | 84.5 | .260 -> .242 |
| params 1,0,5,2 t=9 | 85.3 | .176 -> .188 |
| params .1,1,.1,0 silent t=9 | 74.2 | .230 -> .212 |
| t=300 | 78.0 | .240 -> .223 |
meanA unchanged. Rescues only (both ideas disabled), t=4 / 17 with centred pointer: 0.1 / 0.0 %.
Idea 10 alone: 15.4 / 14.7 %. Idea 11 alone: 63.0 / 64.3 %.
R1: held-vs-hover change centroid (screen y) for pointer y .15 / .85: HEAD .70 / .44, new .39 / .73.
R2: dotted arc visible on HEAD in the held and t=300 views, absent with the ideas disabled and in the final renders.
Sliders min->max px (new, HEAD in brackets): 98.1 (89.6), 87.7 (67.5), 95.6 (80.5), 8.9 (9.8). NaN 0, incl. t=0 / 1000 extremes.

Bloom, HEAD -> new
| view | px | meanL | meanA |
|---|---|---|---|
| t=4 | 36.0 | .118 -> .126 | .400 -> .114 |
| t=6 | 41.5 | .108 -> .111 | .335 -> .097 |
| t=9 | 49.0 | .111 -> .114 | .428 -> .098 |
| t=17 (near release) | 67.2 | .140 -> .171 | .482 -> .189 |
| held, loud | 75.6 | .188 -> .233 | .515 -> .245 |
| params 5,10,5,10 t=9 | 69.6 | .296 -> .333 | .681 -> .291 |
| params 0,0,0,-10 silent t=9 | 27.3 | .035 -> .047 | .324 -> .226 |
| t=300 | 60.1 | .136 -> .173 | .458 -> .178 |
Rescues only (both ideas disabled), t=4/6/9/17: 33.6 / 36.8 / 45.0 / 36.7 %, meanL .121 / .104 / .109 / .140.
Idea 7 alone: 32.7 / 34.7 / 45.4 / 42.6 % (held t=4: 58.8). Idea 8 alone: 0.7 / 10.0 / 1.5 / 33.4 % (held t=4: 32.1,
t=300: 18.0). It is a pulse, so it is under 2 % at some times.
R2: repulsion radius 0 vs 3, change centroid y for pointer .15 / .85: HEAD .97 / .06, new .21 / .73 (0.4-2.3 % px: the push
is a small effect either way).
R3: click at (.3,.15) draws at HEAD (.31,.82), new (.30,.19).
R4: bass .30 vs .31, HEAD 10.4 % (t=4) -> 43.1 % (t=300); new 7.0 -> 7.4 % (bass still shapes twist and amplitudes).
Sliders min->max px (held; HEAD in brackets): 94.8 (94.8), 53.2 (52.8), 98.6 (98.6), 96.0 (96.6). NaN 0, incl. extremes.

Gates, per file: precommit, naga-wasm, dead sliders, extrabuffer: all pass (4/4).

---

# NOTES — fork D (gen-raptor-mini-flow, fractal-image-surf)

SwiftShader only. No real-GPU visual QA. "px" = % pixels differing > 2/255 in rgb at 384x224, thumbnail scene, 0=near
synthetic depth, mouse .5,.5 up, audio .3/.2/.1, t=4. Scratch `<S>/d/`. Briefs: `BRIEFS-forkD.md`.
Private harness: `agents/mr_multi_forkD.mjs` (many jobs, one browser).

## gen-raptor-mini-flow
**Kept verbatim:** 4 slider roles; 20 cells per screen height; per-pixel 3x3-smoothed Sobel tensor for the ground (now
unrolled from the 25 distinct taps, same maths); turn/flow direction blend; bass rage (radius, red); axis hue (same values,
computed without trig); scale rings; ideas 1 (streamlined body) and 2 (inverse-square wake); glow colours; ACES; A = display
RGBA; depth passthrough. Image input: no y flip, mouse maps directly.
**Rescues (LOUD: the default picture changes, 95 % px)**
- R1 `st -= dir * time * speed` with a per-pixel `dir` sheared the lattice without bound. HEAD proof `<S>/d/rh_sheet.png`:
  raptors at t=0, moire at t=12, per-pixel noise at t=300. Now each animal is anchored to its cell, takes one heading from a
  9-tap tensor at the cell centre, and travels along it in a loop; the 2x2 block per pixel covers its reach (soft window).
  Overlapping animals composite in fixed cell order.
- R2 pointer mapped at double scale. HEAD with pointer (.75,.25) centres the hunting glow at (1.00, 0.00) of the frame; new
  at (0.752, 0.251).
- Consequences: motion is a loop rather than an endless scroll (an endless scroll along a spatially varying field is what
  tore it); wake may now reach .73 cell during a lunge; AA body edge; speed 0 = resting, centred.
**Added**
- Idea 3 lane sense toward the prey: 48 % px alone.
- Idea 4 stalk-and-pounce gait (creep, lunge, velocity-dependent body and wake, longer near the cursor): 85 % px alone
  (moves bodies).
- Idea 5 eyeshine (eyes + dark socket, flare when facing the cursor): 17 % px alone. At 1080p the eyes are ~4 px.
**Numbers:** HEAD→new px 95.3, meanL .240→.240, meanA .374→.326. t=17 95.1 %, t=300 95.6 %. Sliders min→max px: turn 94
(HEAD 92), speed 95 (92), rage 96 (86), flow 91 (91). NaN 0 at all-min/t=0 and all-max/held/loud/t=300. (Sheets/percentages
rendered before a small speed-up: cheaper hunger/eye falloffs, which shift positions slightly; final default meanL .238,
HEAD→final 95.3 % px, NaN 0 at extremes re-checked.)
**Cost** (mr_ab 256², HEAD-copy control, load 30-45): first version 1.7-2.0x (indexed arrays); unrolled/trig-free final:
paired median 0.96 / 0.87 / 0.83 (control 1.10 / 0.95 / 0.94) → about parity.

## fractal-image-surf
**Kept verbatim:** three iterations and bailout, smooth count, morph weights, z displacement, fbm warp/jacobian, crest lift,
lake mix .82, spec, veins, foam shape, glint, grain, ACES, depth, alpha recipe, 4 slider roles, A = display RGBA.
With ideas 6-8 disabled the output equals HEAD-with-pixel-centres exactly (0 px, max diff 0). One idea-6 change to a HEAD
term: foam is now ×(0.75 + 0.9·crest), so it dips between crests and surges on them.
**Rescue**
- R1 `uv = gid / res` sampled texel corners, so the "still" lake was a 2x2 blur. Pixel centres: alone moves 64 % px slightly.
**Added**
- Idea 6 shoreward swell (crests on the escape count, photo bent along the exterior normal from dz, lit faces, crest line,
  foam surge): 6.2 % px at defaults (exterior only, the right strip); much larger at Zoom / Offset settings.
- Idea 7 Cauchy spray prism (§12.2F, spread opened to .62/1/1.7; refraction taps + red/blue crest fringes toward the lip):
  1.4 % px at defaults. SUBTLE at default framing; clear on high-contrast detail (Offset X = 1).
- Idea 8 lake ripples (level sets of the interior orbit's last step; light only; Julia/Mandelbrot weights): 52 % px.
**Revisions after looking:** broad per-channel crest glint made saturated rainbow bands at loud/all-max (narrowed to lip
fringes); Burning Ship interior drew scattered bubbles (rings now J/M only); 32 iterations drew rounding-noise speckle
(fade now on the raw step).
**Numbers:** HEAD→new 80.4 % px, meanL .584→.599, meanA .989→.988. t=17 74.5 %, t=300 76.4 %, loud 72 % (measured one
tuning step earlier). Sliders min→max px: iterations 79 (HEAD 40), zoom 99 (99), offset x 95 (93), offset y 94 (91).
NaN 0 at all-min and all-max/held/loud/t=300.
**Cost:** first version 2.8-3.6x (Orbit struct mutated inside the loops, nested loop in the escape branch). Final loops keep
locals. Paired median 0.91-1.18, p25 0.90-1.18 (HEAD-copy control 1.01-1.06), three runs at load 35-42.

## Formula rows used
§12.2F Cauchy dispersion (fractal-image-surf). Others domain-native. Existing §12.2A/E/F rows on the files unchanged.

## Open calls
1. Raptor default picture is different by necessity (HEAD's is noise after a few seconds). Motion character is now loops.
2. Lake rings are the most visible new element at defaults; intensity .16 is a taste call. They vanish when bass pushes the
   morph to Burning Ship, and at very low Zoom.
3. Swell is modest and spray is subtle at default framing because most of the frame is the calm lake.
4. HEAD behaviour left alone: raptor never paints the photo; fractal framing is not aspect-corrected; the orbit-trap "veins"
   read mostly as a soft central glow.

---

# NOTES — fork E (gen-acoustic-obsidian-resonator, gen-phyllotaxis-galaxy-spiral)

SwiftShader only. No real-GPU visual QA. Scratch: `<S>/e/`. Briefs: `BRIEFS-forkE.md`.
"px" = % pixels differing > 2/255. Both shaders are stateless; one frame per time. Measurements are in the block at the end.

## gen-acoustic-obsidian-resonator
Kept verbatim: box-minus-octahedron SDF, domain repetition + rotation, camera dolly, step-count shading and gold emissive,
tetrahedron normal / curvature taps, soft-box reflection, ideas 1-2 (conchoidal scars, schiller + edge wear), pull formula,
four param roles, ACES, depth, saved params. A packing: ACES display RGBA, C unread (unchanged).
Added
- Idea 3, molten golden core (§12.2F blackbody): a Planckian bead at every cell centre, found analytically per z slab (4
  slabs ahead, no extra map() calls), occluded by the march hit distance, spilling onto the inner cavity walls. Bass swells
  and heats it. The catalog description already promised "molten golden cores" and none was drawn.
- Idea 4, Chladni resonance figures (domain-native): square-plate nodal lines on the flat monolith faces, mode pair climbs
  with time and mids, treble brightens the dust, lines widen with distance instead of aliasing.
- Coverage alpha is raised where a core shows (max with HEAD alpha).
Rescue
- R1: held-pointer pull was mirrored vertically in Generative present. Proof on HEAD: pointer displayed (.8,.15), shock 10,
  changed pixels centred at displayed (.69,.71). Now y = 1 - mouse.y. Idle picture unaffected by this item.
JSON: description sentence. `params`, features, x-meta untouched.
Open (not fixed)
- HEAD boxes are taller than the repetition cell (4 > spacing/2 = 3.75): 4-10 % of rays end inside geometry (flat cut faces),
  0.6-7.6 % miss. Fixing it changes the whole picture.
- The soft-box "sky" lights from below in Generative present.
- Shockwave Force only does anything while the pointer is held (same as HEAD).
- Cores are only drawn within 4 cell layers ahead (about 30 units at default spacing, 10 at the minimum).
- Cost is near the cap and was measured on a box at load 20-42 (see below). Re-time on a quiet machine.

## gen-phyllotaxis-galaxy-spiral
Kept verbatim: 350-floret loop (formula moved into `floretPos`, same maths), shear, density wave, colours, bracts, rim,
Sersic bulge / disk, dust lane, parastichy sheen shape, shock rings, four param roles, twinkle / hover glow, tint, ACES,
base alpha terms, depth, saved params. A packing: ACES display RGBA, C unread (unchanged).
Added
- Idea 7, golden-angle globular-cluster halo (§12.2E golden-angle layout): 34 old clusters on a Fibonacci sphere at the
  disk's inclination, turning with Disk Rotation, far side dimmed behind the disk, near / far parallax under a held pointer.
- Idea 8, supernova light echo (§12.2F Airy disc): two staggered 7 s cycles pick a floret; flash with Airy rings and four
  camera-fixed spikes, then an expanding ring that only returns light where the lanes and arm crests are, blue to amber.
- Alpha adds echo and halo coverage.
Rescues (R1 and R2 change the default picture)
- R1 atan2 seam: HEAD parastichy ran 2.618 / 4.236 turns per turn and HII cells 9 per radian: hard horizontal break on HEAD
  (debug render of the parastichy term). Now 3 and 5 arms, 56 knot cells; no break in the same render.
- R2: HII knot cells reached the frame corners as dashed red rings outside the galaxy. Faded past 1.15-1.8 disk radii.
- R3: click shock fronts were mirrored vertically (click displayed y .15 changed pixels centred at y .65; now y .36, pulled
  toward the galaxy because the ring only shows on content).
- R4: held-pointer pan rotated with time and was vertically inconsistent (pointer right: galaxy centroid (.24,.45) at t=2,
  (.55,.24) at t=22). Now applied in screen space before rotation: (.23,.49) and (.24,.50). Both axes move the galaxy
  opposite to the pointer, HEAD's horizontal sense at t = 0.
JSON: description sentence. `params`, features, x-meta untouched.
Open (not fixed)
- The "chromatic aberration" term is a constant warm tint (exp of about 0).
- Globular clusters and supernova flashes are new bright points around a mostly black frame; their size is a taste call.

## Measurements
Defaults: obsidian .5,2,1,1.5; phyllotaxis .5,.5,.3,.5; mouse (.5,.5) up; audio .3/.2/.1; 384x224.

gen-acoustic-obsidian-resonator
- HEAD -> new: t=4 95.1 % px, meanL .343 -> .365; t=17 65.6 %, .337 -> .369; t=30 72.6 %, .277 -> .305.
- Idea 3 alone 80.1 % (t=4, mostly cavity-wall spill) / 6.3 % (t=17). Idea 4 alone 15.2 % / 59.9 %.
- Held pointer, displayed (.8,.15), shock 10: 27.1 % px, centroid (.72,.39); HEAD centroid (.69,.71).
- Sliders min -> max, t=6, HEAD in brackets: Rotation 97.6 (96.6), Fracture 89.0 (88.2), Spacing 100 (98.5), Shockwave held 38.1
  (34.9). (Measured before the last dust-brightness tweak.)
- NaN 0, no validation errors: all-min, all-max (t=300), loud (meanL HEAD .429 -> .458), defaults at t=300. Spacing 5 is near
  black on HEAD too (meanL .008).
- Cost, mr_ab 192², 150 cycles, final code (before a constant-only colour tweak): p25 1.23x, paired median 1.17x; HEAD-copy
  control .86 / .97. Earlier runs of the trimmed loop: p25 1.23-1.48, paired 1.13-1.30. First version was about 1.9x.

gen-phyllotaxis-galaxy-spiral
- HEAD -> new: t=4 15.7 % px, meanL .036 -> .041; t=17 18.1 %, .039 -> .045; t=30 16.8 %, .037 -> .042 (frame is mostly black).
- Idea 7 alone 6.0 % / 6.3 % (t=4 / 17). Idea 8 alone 2.6 % / 2.5 %.
- Sliders min -> max, HEAD in brackets: Star Spread 21.1 (15.3), Star Size 17.5 (12.0), Disk Rotation 31.4 (32.8), Wave Density
  31.1 (32.9).
- NaN 0, no validation errors across all probes including all-min and all-max with held pointer.
- Cost, two runs (256² and 192²): paired median .77 and .92, p25 .81 and .82; HEAD-copy control 1.02 and .93. Not above HEAD;
  the apparent speed-up was not investigated.

Gates (both files): wgsl_precommit_gate 2/2, naga-wasm 2/2, dead sliders 2/2 pass, extrabuffer audit pass.

---

## Coordinator trim (2026-11-29, fractal-image-surf, idea 8)
Lake ring light lowered from 0.16 + treble 0.14 to 0.10 + treble 0.09: at defaults the rings read as a loud overlay across a lake
whose job is to stay calm. HEAD→new at defaults is now 71.5 / 67.6 % px (t = 4 / 17), meanL .593 / .592. Percentages for idea 8 in
the fork D block above predate this trim.
