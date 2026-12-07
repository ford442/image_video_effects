# NOTES — coordinator (perspective-tilt, gen-harmonic-ferrofluid-kinetics)

Renders: SwiftShader, 384 px (256 px for sweeps), `SRC=img` for perspective-tilt, generative (no SRC) for the ferrofluid.
"moved" = % of rgb-panel pixels with a max-channel difference > 3/255 (8-bit PNG compare). Judge the ferrofluid PNGs
flipped vertically. Real-GPU QA: not done.

## perspective-tilt

KEPT VERBATIM: ray / plane intersection and the yaw / pitch maths, Tilt Sensitivity / Distance / Pitch Enable / Plane Scale,
vanishing falloff, grazing Scheimpflug smear (now also footprint-aware), cos^4, card-edge bevel, mount board, cylinder bow,
ACES display RGBA to writeTexture AND dataTextureA (C is unread), depth blend. Saved `params` byte-exact (JSON diff = description + one feature tag).
A PACKING: ACES display RGBA, unchanged.

IDEAS (all marked `Idea n (2026-12-07)` in the WGSL):
1. Glossy-coat glare: Blinn lobe from a softbox (-1.1, 0.95, -1) on the bow-tilted card normal; print only; adds before ACES.
   Flat card: 0.01 % of pixels differ from the no-glare variant (max 4/255). Sweeping the pointer to (0.345, 0.77) / (0.25, 0.7) / (0.4, 0.9) puts the lobe
   centre / upper right / lower left (checked in the PNGs).
2. Catch-light shading: Lambert from the same light, normalised to the flat card under THIS light, weight 0.2. Flat card untouched; the default
   tilt (0.85, 0.25) goes meanL .347 -> .296 (tilted away from the lamp), tilt toward it (0.15, 0.7) is brighter (.389).
   First weight 0.4 darkened the default tilt by a third (.233): halved.
3. Footprint-aware smear: HEAD's two smear taps also reach half the pixel's true footprint beyond one texel, blend weight + 0.3 per texel; no new
   texture load. Visible where the footprint exceeds a texel: Plane Scale 2 (card shrunk) moves 20.8 % of the frame, high-frequency (Laplacian) energy
   on the grating source falls 23.45 -> 22.37 (-5 %); a steep tilt moves 6-7 %. QUIET by nature: a first version with four extra taps moved only 3 % at the default
   tilt and cost +75 % taps, so it was folded into the existing taps.

AUDIO (silence = HEAD + ideas; verified: 3 frames and 40 frames give the same pixels, 0.00 %):
- bass: the card sways on its hanger, at most 0.045 rad on fixed carriers (5.3 / 4.1 rad/s), pitch sway respects Pitch Enable. 24.7 % of the frame at bass .8.
- mids: the softbox swings by at most 0.35 rad (bounded offset) -> the glare moves, the catch-light shifts (81 % of pixels, but max 9/255 where the glare is out of view).
- treble: rougher coat = tight lobe exponent 360 -> 220, paper-tooth sparkle in the lobe (static per texel, amplitude only) and a broad sheen
  (pow 8, weight .14). Off the glare spot 1.9 % (max 6/255); on it 85 % (the sparkle).
  First version (sparkle 2.2, exponent 120) read as snow over the card: reduced.

RESCUES (not ideas, not counted): R1 off-canvas pointer (-1,-1): HEAD yaw 3 rad, the card collapsed to an edge-on sliver (meanL .040, meanA .091);
now flat (meanL .449, meanA .967 = the rest picture). Loud: leaving the canvas snaps the card flat; there is no state to ease it.
R2 back of the card: HEAD at Tilt Sensitivity 1.0, pointer x .97 drew the photo MIRRORED through the card (denom < 0); now the board back
(36 % of the frame differs there). R3 texel-centre uv: 6.9 % of the flat frame (circle edges only), meanL unchanged .448.

SLIDERS (pointer (0.7, 0.35), min -> max): Tilt Sensitivity 95.6 %, Distance 71.8 %, Pitch Enable 83.4 %, Plane Scale 99.95 %. All live.
GATES: precommit gate 1/1 (naga + bindgroup), dead-sliders 0 new, extraBuffer 0 writes. nan 0 in every render.
COST: see COORDINATOR_REVIEW.md (interleaved min timing under load average ~18).

## gen-harmonic-ferrofluid-kinetics

KEPT VERBATIM: the whole of map() (warp, inverted-Voronoi spikes with the 1.75 pinch, labyrinth troughs, held mound `exp(-d*2)*1.5`), the four params
(Spike Density, Flow Speed, Glossiness, Subsurface Intensity), Rosensweig pinch, crest glint, three-tap AO, tip transmission, fog, ACES display RGBA in A,
depth = d0 / MAX_DIST. `params` byte-exact. A PACKING: ACES display RGBA, unchanged. Generative file: pointer acts at 1 - zoom_config.z (kept).

IDEAS:
6. Studio-strip reflection: the reflected view ray (smooth normal, eps .012) looks up a dim horizon gradient + one softbox strip at the existing light direction;
   reflectance `0.22 + 0.38 (1 - n.v)^4`, added before the AO multiply. Default frame vs HEAD: 24.7 % moved, meanL .069 -> .074, stdL .030 -> .046.
   Three attempts were needed and are recorded because they teach: (a) Schlick-like `0.03 + .97 f^4` with a narrow strip gave single-pixel white sparkle on silhouettes
   (13 px above 200/255 where HEAD has 0) and nothing on the flanks; (b) a wider strip made it worse (21 px); (c) a smoother normal did not change it (16 px). The cause was
   the reflectance: ferrofluid is a mirror-black liquid, so the base reflectance is raised to .22 (flanks now show soft white-lavender strips) and the silhouette term is capped (3 px above 200).
7. Magnet lean and growth, HELD only: the spike field's cross-section at height y is displaced toward the magnet by `0.2 * y * exp(-d^2 / 2.2)` (tips lean, feet stay),
   and spike amplitude grows by `1 + 0.35 * exp(-d^2 / 2.2)`. Hover changes nothing. First values (0.25, 0.5) made a spire to the horizon with a dotted tip: reduced.

AUDIO (silence = HEAD + idea 6; T0 = 600 identical to T0 = 0: meanL .074 / stdL .047 both):
- bass = field strength B: spikes x (1 + 0.4 bass), pinch exponent 1.75 + 0.5 bass. 14.4 % of the frame at bass .8.
- mids = Faraday standing pattern in the troughs (three plane waves 0/60/120 deg, k = 26, fixed carrier cos(6.5 t), amplitude 0.05 * mids). 14.4 % at mids .8.
- treble = gloss only: spec power x (1 + 0.6 treble), crest glint + 0.4 treble. 2.9 % at treble .8 (max 31/255). A deliberately small, light-only response.
  Note the family overlap with perspective-tilt / impasto / aura / threads (treble -> glint) is flagged in COORDINATOR_REVIEW.md.

RESCUES: R1 the held mound. HEAD's world mapping `((mx-.5)*10, (my'-.5)*10)` treats the camera as looking straight down; with the camera at (0,3,-5) looking along +z
a pointer held at the screen top-left (0.2, 0.2) raised its mound at about (0.30, 0.61) = the horizon, one held at the centre at ~66 % down, never under the cursor.
Now the pointer's own camera ray is cast onto the sheet (y = 0.35, horizontal reach capped at 12), computed once per pixel in main() and shared through `var<private>`.
Only held pictures move. R2 texel-centre uv.
OPEN CALL (not changed): the sheet fills only the bottom ~35 % of the frame; the rest is the flat background colour because the fog `1 - exp(-0.02 d^2)` is total beyond ~10 units
and the camera looks straight ahead from y = 3. A pitched camera would double the visible sheet but changes the whole default picture.

SLIDERS (256 px, pointer centred, min -> max, % of the whole frame; the sheet is only its lower third): Spike Density 36.5 %, Flow Speed 33.3 %, Glossiness 15.7 %, Subsurface 36.4 %.
GATES: precommit 1/1, dead-sliders 0 new, extraBuffer 0 writes, nan 0.
COST: see COORDINATOR_REVIEW.md.
