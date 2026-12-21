# Idea Card: gen-growing-wreath-lights (2026-12-21, written before the WGSL edit)

HEAD render (SwiftShader, 384 px, 100 frames to t = 10, defaults, silent): meanL 0.111, nan 0, no validation error. The wreath has grown, the bulbs are lit bow-to-top, needles are flat green herringbone with a handful of frosted tips, red bow, rainbow halos, soft wall bokeh. Healthy. §3b check: ring seam sits under the bow; sprig tilt `normalize` has a non-zero tangent; `pow(max(..),24)` is guarded; the frost glint re-rolls at 6 Hz but only on single pixels (not a full-frame term). RESCUES: none.

```
SHADER: gen-growing-wreath-lights
IDENTITY (one sentence): a Christmas wreath that grows itself from a red bow (fir sprigs, berries), then a wire of C9 bulbs switches on one by one from the bow and twinkles, lighting the needles and the wall behind.
KEEP VERBATIM: 4 saved params and roles (Growth Speed = regrow rate, Light Density = bulb count, Twinkle = per-bulb dim depth, Glow = halo / spill / wall bokeh); growth state in A texel (0,0) = (growth, time, newest ripple, SENT) with click-regrow; three sprig layers with herringbone needles, frosted sprigs and treble glitter; berries; bow; wire; C9 bulb egg + socket; bulbs light from the bow upward; mids chase + bass lift; hover brightens a bulb; generated depth; semantic alpha.
MECHANISM INTERROGATION:
  tactic 2 (physics one step further): a fir needle is a thin cylinder, so a bulb lights it with an anisotropic (Kajiya-Kay) highlight that runs along the needle, not an isotropic tint (HEAD has only `light * rgb`). A C9 is an incandescent filament: a cold filament overshoots on switch-on (inrush), heats and cools with thermal lag, and goes amber when it cools. HEAD bulbs are instant-on LEDs of constant colour.
  tactic 3 (promote an intermediate): the bulb loop already holds each bulb's centre, distance and brightness, so a brightness-weighted direction to the light costs one accumulate; `hover` is already computed for the star.
  tactic 6 (use the clock the shader owns): `lightPhase * 1.08 - f` is already a closed-form "time since this bulb switched on", so inrush needs no state; a click resets growth, so it replays on click.
ADD (3 native ideas):
  1. Kajiya-Kay needle glint: each herringbone needle gets a highlight where its axis is perpendicular to the half-vector toward the nearby lit bulbs (`sqrt(1-(T.H)^2)^n`, T from the herringbone angle). Frosted sprigs glint white and tighter; treble adds a bounded gain. Invisible until the lights are on.
  2. Filament heat: (a) inrush, each bulb flares ~2.4x and rolls back as its switch-on front passes, travelling bow-to-top, replayed by a click regrow; (b) the mids chase becomes a three-harmonic travelling wave (bass 1st, mids 2nd, treble 3rd), thermally lagged (3 time taps), and a cooling bulb droops toward amber. Chase terms are audio-gated, so a silent steady wreath is unchanged.
  3. Hand through the boughs: the pointer pushes the needles away (backward warp with a small flutter) and swings the free ribbon tails harder than the knot; the hovered bulb throws a warm four-point cross-filter star. Footprint is 0.1 of the frame height, so the idle pointer at (0.5, 0.5) is clear of the ring.
FORBID on this file: IQ palettes, springs / extraBuffer state (zeroed every frame), ripple shockwaves, new params, Cauchy / flare-ghost chains (saturated), changing growth, berry, bow or bulb geometry, LED look.
A PACKING: unchanged. A(0,0) state texel; every other texel HDR display RGB (pre-ACES, clamped 16) + coverage alpha.
PARAMS: no new params. The uniform exposes only zoom_params.xyzw and all four are saved (src/contracts/uniforms_layout.json). Idea 1 is always on once lit; 2a plays once per growth or click; 2b is audio-gated; 3 acts only near the pointer.
```
