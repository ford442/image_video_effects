# NOTES — fork f7 (opus/cload-sweep-1)

## gen-fractal-neuro-mycelium-lattice
Kept verbatim: all header Ideas, march/map, sliders, A packing (ACES display RGBA), HEAD alpha/depth (depth near=1, HEAD convention).
In the diff:
- Looming spike afterglow (THE READ, §12.9I per-channel lag): exact textureLoad(dataTextureC) at the flight-advected coord
  ctr + (px - ctr)·(1 - 0.024·FlowSpeed) (clamped in-bounds; the lattice looms out of the screen-centre vanishing point).
  Held only where C is emissive (max(r,g) - b > 0.04..0.16 and bright): out = max(now, C·(0.86, 0.9, 0.7)). Display space.
  Blue fibres, magenta and other foreign colours rejected by the hue mask. FlowSpeed 0 → coord = pixel and max(now, k·now) = now: no smear.
- Volley field-potential haze: inside the existing march loop, fibre proximity × a polynomial volley front travelling along z
  with the runners' constant-rate clock (+ bounded bass offset, same as HEAD's clock); teal-green, × Glow, mids lift.
  (The first try at 0.03 washed the frame teal, meanL +0.07; trimmed to 0.012 with a narrower front. exp(pow()) per step
  was replaced by a polynomial bump after a timing hit.)
Renders 256², 24 fr / 2.4 s, defaults (1, 0.5, 1.5, 1): HEAD meanL 0.222 → 0.235; 55 % px >1/255 (mostly the faint haze).
The read alone moves 1.7 % px (amber/green streaks trailing outward from firing knots: m_readdiff.png); volley alone ~51 % px >4/255, meanL +0.015.
Frame N vs N-1 (128², 40 vs 39 frames): 99 % px differ, as in HEAD (the camera is always flying).
Zero C (1 frame): normal picture, meanL 0.256. SEEDC magenta 3 frames: identical to the zero-C run (0.0 % px).
T0=600, sliders 1,2,5,3, audio 1,1,1: meanL HEAD 0.608 → no-read 0.610 → NEW 0.612. No NaN, no runaway.
Slider sweeps (96², min→max): Density 98 %, Flow 100 %, Glow 100 %, Audio 98 % px >4/255.
Timing (128², 10×2, box load ~46): paired-median 0.99 (HEAD-copy control 1.04). An earlier run with exp(pow()) gave 1.40
(control 1.34), so a coordinator re-time is advised.
Gates: precommit 1/1, naga-wasm valid, dead sliders 0, extraBuffer PASS. rg -c textureLoad(dataTextureC = 1.

## tornado-vortex
Kept verbatim: all header Ideas, Rankine wiring, sliders, A packing (ACES display RGBA), alpha/depth recipe.
In the diff:
- Idea 5, wall-cloud base: a dark rotating cloud deck closes the top of the frame and sags round the axis (more with Intensity).
  Its scud striations drift with the same spin phase as the funnel. Only pixels near/above the deck run the two vnoise calls.
  Alpha coverage += deck·0.8.
- Idea 6, lofted-debris wake (THE READ, §12.9I per-channel lag): exact textureLoad(dataTextureC) one row below (storage row 0 =
  ground; clamped at 0). It runs only in the debris box (h < 0.62, |x| < 0.45) and holds only warm dust/debris hues:
  out = max(now, C·(0.92, 0.9, 0.86)). This gives short brown wisps rising off the dust skirt and grains.
  A first version with a same-pixel motion mask moved 0 % px and was dropped. Dust and debris animate with time at every
  slider value, so there is never a static frame. A stronger channel spread (…, 0.8) looked like flames and was trimmed.
Renders 256², 40 fr / 4 s, defaults: HEAD meanL 0.123 → 0.140, 21 % px (almost all the wall cloud; meanA 0.09 → 0.23).
Wake alone at a 60 fps frame step (60 fr / 1 s): 0.1 % px at defaults, 0.6–1.0 % at Debris 1. Rising wisps are visible in
t_readdiff.png but the idea is small. Honest: weak at defaults.
Zero C 1 frame: normal. SEEDC magenta: 0.0 % px vs zero C. SEEDC warm orange (0.6, 0.3, 0.1): 0.0 % px after 20 frames (⅓ s).
T0=600 + sliders 1,1,1,1 + audio 1,1,1: meanL HEAD 0.183 → 0.189 (deck). No NaN, no runaway.
Slider sweeps (256², 20 fr): Intensity 42 %, Spin 30 %, Debris 10 %, Lightning 0 % px.
Lightning moves 0 % in HEAD too: a random flash (~13 % of 1/6 s slots at max) that the sampled frames missed. This is
pre-existing and not changed (the static dead-slider gate passes).
Timing (256², 8×4): paired-median 1.02 (control 1.07).
Gates: precommit 1/1, naga-wasm valid, dead sliders 0, extraBuffer PASS. rg -c = 1.

## Open calls
- Lattice depth is near = 1 (inverted vs the app's 0 = near). This is HEAD behaviour and is left.
- Both holds decay per frame, so their length scales with frame rate.
- Tornado's Lightning slider only shows on rare random flashes. Not changed.
