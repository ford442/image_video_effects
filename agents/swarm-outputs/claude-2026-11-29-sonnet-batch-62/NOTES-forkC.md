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
