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
