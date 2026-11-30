# NOTES — fork C (supernova-core, interactive_neural_swarm)

All renders and timings are SwiftShader (`agents/mr_wide.mjs`, `mr_ab.mjs`, private `agents/mr_multi_forkC.mjs`: one frame per
job, valid because neither file reads C). No real-GPU visual QA. Evidence in `<scratch>/c/`. "moved" = share of pixels whose RGB
differs by more than 2/255; supernova at 384x224, defaults, audio .3/.2/.1, mouse centre.

## supernova-core

Kept: every HEAD line (additions only): epoch, shells, RT fingers, ideas 1–5, rays, click rings, fog, ACES + gamma + dither,
premultiplied alpha, slider roles. A = premultiplied display RGBA, C unread.

Ideas (domain-native, no §12.2 row)
- Idea 6, circumstellar string of pearls: tilted fixed ring (radius .43, 19 knots), faint teal until `blastRadius` reaches it,
  then knots ignite on hashed delays. Alone: 4.3 % (t .4), 6.3 % (t 2), 11.5 % (t 4), 13.0 % (t 17).
- Idea 7, ejecta bullets: 7 clumps (const table) at 1.12–1.31 x blast radius with parabolic bow shocks and wakes, added after
  the fog, with their own coverage in alpha and depth. Alone: 4.6 % (t 1), 4.1 % (t 4), 2.2 % (t 7), 0.3 % (t 10), 0 (t 17):
  by design they leave the frame; they return every 25 s epoch.

Rescues: none.

Whole diff vs HEAD: 8.3 % (t 1), 15.5 % (t 4), 14.5 % (t 7), 13.0 % (t 17). meanL .154 -> .171 (t 4), .186 -> .202 (t 17);
meanA .234 -> .252.
Sweep NEW (t 4): Expansion 87.6, Ray Count 4.4, Shockwave 78.7, Chromatic 14.4 % (HEAD 86.4 / 4.5 / 76.7 / 14.4).
Cost: 1.26–1.27x (p25 and paired median, HEAD-copy control 0.94–1.01); one earlier run before the last trim read 1.32–1.35x.

Fixed during review, before report: first bullets read as a ring of identical outlined petals; cull box cut a visible line
through the pulsar beam (now windowed, light added after fog); per-pixel clump hashes replaced by a table.

## interactive_neural_swarm

Kept: placement, drift, topology, threshold gate, slider roles, signal ring, wavefronts, ideas 1–5, A = display RGB + max
activation in A.a, C unread.

Ideas (domain-native, no §12.2 row)
- Idea 6, growth cones: each soma's nearest partner (j > i) that is not yet wired gets a wavy neurite from both ends with three
  filopodia; reach grows as the gap closes; fades when the nearest partner changes. Alone: 2.0–2.4 % (t 2–17).
- Idea 7, back-propagating action potential: after an excitatory arrival a tapered streak in the neuron's own hue runs
  soma -> tip on each spine, narrowing and fading with distance, each branch with a hashed lag. Alone: 0.42 % (t 4),
  0.33 % (t 10) at 384x224; readable at 768x448, subtle in the pixel count.
Coordinator review round: the first version (round cream beads, 1.4–1.9 %) read as ornaments around each soma and was
replaced. Same round: growth-cone tip halos were cut at the pair midline (visible diagonal edge); now faded there.

Rescue
- R9 `maxActivation` (one number for the whole frame) was part of `signalField`: HEAD empty corners had alpha .22 (quiet, pointer
  in a corner), .48 (quiet, centre), .53 (default), .65 (loud), and depth ~.41 over nothing. Now per-pixel activation
  (activation x soma glow) plus a visible-brightness coverage term. Corner alpha .15, corner depth = input depth.
  Default: meanA .565 -> .237 (RGB untouched by this fix). Alpha by HEAD brightness band: dark .54 -> .16, mid .69 -> .65,
  bright .88 -> .91. The present blit ignores alpha, so only slot-chain compositing changes.

Also: `smoothFalloff` now squares instead of `pow(k, 2.0)` (same curve, cheaper).

Whole diff vs HEAD (RGB): 2.45 % (t 4), 2.46 % (t 10). meanL .079 -> .082 (t 4), meanA .565 -> .236.
Sweep NEW (256x144, t 6): Threshold 5.6, Signal Speed 18.3, Glow Radius 62.2, Density 87.9 % (HEAD 3.0 / 18.1 / 62.2 / 87.9).
Cost after the review rework: paired median 1.26x (HEAD-copy control 1.01); p25 1.34x with the control at 1.14 (loaded box).
First two versions were 2.2x (a neurite for every near pair) and ~1.35x; both discarded.

## Extremes (both)
Sliders all 0 / all 1, loud audio + FFT, held pointer, ripples, t = 0 / 600 / 3601, input depth 1, supernova epoch wrap
(t 24.9 / 25.05): 0 non-finite values, 0 validation errors.

## Gates (per file)
precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer audit pass. Saved `params` identical; JSON: description only.

## Open calls
1. Supernova depth write rises with ejecta density (empty sky = 0 = "near" under the app convention). HEAD behaviour, unchanged.
2. Supernova still applies gamma after ACES (present blit applies gamma again) and the per-frame ray shimmer hash. Unchanged.
3. Supernova bullets are only on screen for roughly the first 8–9 s of each 25 s epoch at default sliders.
4. Swarm background mist is a 24x24 block grid, faint squares visible on the dark field. HEAD behaviour, unchanged.
5. Swarm growth cones jump when a pair crosses the wiring gate (axon replaces the two neurites in one frame).
