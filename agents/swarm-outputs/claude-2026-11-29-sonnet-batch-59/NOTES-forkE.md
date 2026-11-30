# Fork E notes — sonnet/batch-59

SwiftShader harness only; no real-GPU or in-motion visual QA. Nothing committed. A packing on both: ACES display RGBA
(C unused), unchanged. `params` untouched. Pixel % = pixels moving >6/255 on the RGB panel.

## gen-fractal-neuro-mycelium-lattice

HEAD at defaults: flat cyan wash with stair-step bands at every time and slider setting tried (closed Voronoi-wall foam,
bisector distance 2x over-scaled, camera inside it).

Ideas
1. Saltatory conduction — runner phase quantised per internode, flash in each node-of-Ranvier gap. Off: 15.6% (t4), 8.6% (t9).
2. Anastomosis knots — fibres swell toward junctions and discharge amber. Off: 58.4% / 57.7%.
   Changed from the brief: the knot beats on its own spatially continuous phase, not on the arriving fibre spike. Fibre
   phases disagree where edges meet and painted hard wedge-shaped seams across every junction.

Rescues
- Voronoi walls -> true edges (spread of F1..F3, one 27-site pass; HEAD ran 27 + 125).
- Runner/bead phase used wall distance (constant on the surface) -> coordinate along the edge (height over the site triangle).
- Pointer mirrored: the earlier `uv.y = -uv.y` is wrong for generative present. Probe (pull zone coloured): HEAD pointer
  y 0.8 -> zone at screen y 0.03; HEAD 0.38/0.62 -> 0.52/0.50; new 0.38 -> 0.42, 0.62 -> 0.57. Reverses a batch-25 "HEAD fix".
- Near-lens: fibres thin to nothing and knots burn lower close to the camera. Step-exhausted rays are misses.
- Loud audio at high Audio Reactivity washed the frame: audio radius capped, emission saturates.

Rescue tuning beyond the brief (look changes)
- Light z flipped to face the camera; diffuse dimmed (dif^2), rim added; runner/tail/flash gains rebalanced.
- Node spheres (now visible) restyled: violet membrane, warm nucleus, per-node beat.
- Alpha on hits fades with distance; meanA .403 -> .639.
- Fog distance min(30, 7/density); MAX_STEPS 100 -> 64; filament radius clamp(0.012/density, 0.008, 0.028) lattice units.
- Site drift uses a parabolic sine, half HEAD's amplitude, jitter compressed to 0.8 so the 27-cell search stays valid.

Measured (384x224, 30 frames, t4): 100% moved; meanL .562 -> .225; meanA .403 -> .639.
Timing (mr_ab 128, HEAD copy control): quiet box paired 1.05 / 1.10, min 1.18 / 1.19, p25 1.08 / 1.46 (control 0.93-1.31);
loaded box 0.77-0.92. Call it 0.8-1.2x.
Sweep 192x112: all sliders move 97-100%; no NaN, no verr at min/max/loud/t=300/held pointer; 512x512 looked at.

## gen-quantum-mycelial-neural-web

HEAD at defaults: three lone fibres (axis cross). map()'s comment says domain repetition; there was none.

Ideas
1. Calcium waves — slow green front from each crossing along both sides. Off: 4.2% (t4), 5.3% (t9). Subtle but legible.
2. Growth tips — hyphae taper and end in a rounded, breathing amber apex. Off: 1.9% / 2.0% (small on screen).

Rescues
- Bounded colony (radius 2.1) of meandering hyphae around the unchanged central axons; central axons keep HEAD phases.
- Held pointer attractor mirrored: mouse (0.30, 0.20) lands on screen at y 0.80 on HEAD, 0.20 new.
- Rays out of steps shaded as hits: 5.8% of HEAD "hit" pixels at defaults had d > 0.03.

Cost / look changes beyond the brief
- Three `noise` calls for the warp -> one `noise3` lattice pass (same kind of warp, different pattern, so axons bend a
  little differently from HEAD). Displacement noise only near a surface; x0.55 on hyphae.
- Warp eased at high density x entanglement; cell size shrinks only above density 0.5.
- March (after review): starts at t=1, step (0.9 - 0.4*ent) at defaults, x0.82 near hyphae (longer steps there tore
  combs into them), exit once leaving the colony and receding from the axons. Tetrahedral normals. Volumetric glow
  .02 -> .014. Alpha adds calcium and tips.

Measured (final): 16.0% moved vs HEAD; meanL .051 -> .107; meanA .065 -> .127.
Timing at defaults (final file; mr_ab 256, 32 cycles, 7 rounds, load 3-8): paired median per round 1.16 / 1.42 / 1.21 /
1.35 / 1.28 / 1.20 / 1.22 (median 1.22), p25 1.15-1.43 (median 1.23), min 1.06-1.35. HEAD-copy control paired
0.99-1.09. Under the 1.3x cap by median, but single rounds exceed it: borderline, re-time on a quiet box / real GPU.
Sweep 192x112 (final): no NaN / verr at default (meanL .107), density .1 (.051) / 2 (.229), entanglement .5 (.112) /
1 (.139), density 2 + ent 1 (.438), max (.538), min (.026), t=300 (.104). Slider response (first round): 16-41%;
held pointer 5-6% (local attractor).

### Review round (web only)

1. Flat tan block. Cause was the world-space bounding ball slicing warp-carried bulbs flat (not the nearest-branch id).
   Fix: each hypha also ends radially, in its own rounded cap, before the ball. Two real hard seams found on the way:
   per-fibre breathe seed (now a spatial phase) and calcium switching between near-equal fibres (now x `apart`). Tip
   tint is a continuous field. Count of >0.35 jumps between adjacent hit pixels, 12 frames: tip 4 -> 1, calcium
   565 -> 19 (counted before the march trim; shading unchanged since). T0 = 0, 5, 9, 13, 19 looked at.
2. Static at high settings. Cause: march overshoot (a 800-step fine march renders smooth ribbons). Fix: `stress` =
   max(ent / spacing - 0.3, 0), zero at defaults; it shortens steps and raises iterations 64 -> at most 184.
   At params 1.715,4.265,1.7,0.85, held (.72,.3), audio .8/.6/.5, T0=8, 512x288 — grain (|px - 3x3 median| > 25):
   HEAD 1.25% (only 6.4% lit), before fix 7.35%, final 1.74%, fine reference 1.31%; isolated speckle .48 / 1.44 /
   .34 / .29%.

Default cost: the review fix measured about 1.4x HEAD, so trimmed — step 0.82 -> 0.9 at zero stress (back to 0.82 by
stress .25, high settings pixel-identical), outbound exit radius R+.45 -> R+.35 and gate t>4.5 -> 3.8, tighter far-field
noise bound (.12 -> .05, noise never exceeds .47). Mean steps (max over 4-pixel groups, 256x256, t4 / t30): HEAD
23.2 / 21.4, final 23.4 / 22.1. Default look vs pre-review: 2.9-3.9% moved (rounded ends), the trim adds 0.4-0.7%.
Low-entanglement check (ent 0-.4, density .5-2): error vs fine march up at most 0.7 points; no new combs by grain.
Tried and dropped: splitting hit classification out of map(), distance-only march function, forward-difference normals,
cheaper trig — no measurable gain.

High-setting cost: 4.5x and 5.6x HEAD in two runs at the settings above (pre-review 1.8x). Capping iterations lower saves
10-20% and brings grain back to about 2.6%.

## Gates (each file 4/4)
wgsl_precommit_gate, verify-naga-wasm, audit_dead_sliders, audit:extrabuffer — all pass.

## Open calls
- Both default pictures change completely or substantially (rescues).
- Lattice: pointer pull zone is barely visible near screen edges (HEAD moves the camera with the pointer).
- Lattice: Audio Reactivity 3 with loud audio is very bright cyan, structure still reads.
- Web: high-setting frame cost (4.5-5.6x HEAD) is the price of the static fix; some grain remains above the fine march.
- Web: JSON lists `subsurface-scattering`; no such term in the shader (pre-existing, left alone).
- Web: miss pixels pass readDepthTexture through (HEAD behaviour, left alone).
