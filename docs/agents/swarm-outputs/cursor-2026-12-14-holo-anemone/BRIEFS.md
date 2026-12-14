# cursor/reupgrade-holo-anemone — idea cards

Written before WGSL edits. Each file keeps its existing ideas, kernel, and saved slider ids, names, defaults, and ranges. New ideas are shade-only (no extra `map()` calls inside the march). No new saturated formula (thin-film, Fresnel, Beer–Lambert, step-count AO stay as already present).

```
SHADER: gen-holographic-data-core
IDENTITY (one sentence): an infinite lattice of glowing data nodes and bus circuits, flown through on a hologram plate.
KEEP VERBATIM: box/cylinder lattice, mat ids 1/2/3, photon packets, hex cage, moiré, corner-cube bevels, junction nodes, Bragg strata, Pepper's-ghost mix, A = linear HDR, ACES on writeTexture. Params nodeDensity 1, travelSpeed 2, dataPulseRate 1, glitchIntensity 0.2.
ADD:
  1. Parity LED — one corner lamp per cell, green or magenta from the even/odd cell address, so the lattice reads as indexed hardware.
  2. Address ticks — short bright marks along the existing cage wire, spaced in z, so each cell has a readable bus address.
RESCUES:
  - Travel Speed and Data Pulse Rate no longer multiply absolute time. Default travel 2 and pulse 1 keep cam_z = time*4, glitch band time*13, packet phase time*0.51, packet clock time*8, cell pulse time*5, Bragg time*2. The slider is a bounded phase.
  - projectionFlicker was sin(time*377) (~60 Hz full-frame alpha). Slowed to sin(time*2.4).
FORBID: another thin-film term; extra map() inside the 80-step march; extraBuffer state.
A PACKING: linear HDR display RGBA history (ACES on writeTexture)
```

```
SHADER: gen-holographic-membrane
IDENTITY (one sentence): a soap-film sheet whose thickness paints rainbow interference, peaks opaque and troughs open.
KEEP VERBATIM: four-wave height, FBM detail, mouse bulge, click impulses, Newton islets, Plateau veins, two-layer interference already in the file, A = raw [height, normal.xy, alpha], ACES display-only. Params all default 0.5.
ADD:
  1. Contact meniscus — a raised ring in the height field where the pointer meets the film, plus a white rim in the display color (not a new interference formula).
  2. Gravity drainage streaks — vertical thickness ribs in the height field, so the film thins in streaks the way a real soap film drains.
RESCUES:
  - env_smooth is a stateless mix toward a constant, not extraBuffer. At silence it rests at mids 0.47 and treble 0.276, so the historical wave rate is time*2.91, the vibration rate is time*14.7, and iridescence 0.5 gives iridTime = time*0.914. Audio and the iridescence slider become phase on those clocks.
  - The finite-difference normal used time*1.5 while wave1 used the audio-scaled clock. Both now share waveClock, so the shading follows the sheet.
FORBID: a third thin-film function; fwidth/dpdx; duplicating the existing pow(1-cosTheta, 3) sheen.
A PACKING: raw [membrane height, normal.x, normal.y, alpha]
```

```
SHADER: gen-holographic-bismuth-core-reactor
IDENTITY (one sentence): a KIFS bismuth hopper core inside a control-rod reactor, oxide-colored, with Cherenkov glow.
KEEP VERBATIM: KIFS fold, rods, hopper glints, oxide film, flux shell, fuel channels, 4-tap cavity AO, Cherenkov and coolant wakes. A = HDR pre-controls; display = ACES(controls(A)). Params default 0.5. Do not add AO taps or another Fresnel.
ADD:
  1. Fuel pellets — discrete hot beads along the existing seam, separate from the continuous fuelGlow line.
  2. Xenon poison — spatial dark spots on the core oxide that quench local fuel glow, the way fission products shadow a core.
RESCUES:
  - Speed slider 0.5 is mix(0.2, 2.4, 0.5) = 1.3. reactorClock = time*1.3 + (speed-1.3)*phase, and every time*speed*k becomes reactorClock*k, so the default picture matches and a nudge at long uptime does not jump the rotor.
  - applyGenerativePrimaryControls uses a different mix: slider 0.5 is rate 2.625. That sine is time*2.625 + (slider-0.5)*phase, not the 1.3 clock.
FORBID: more cavity-AO taps; another Fresnel–Schlick; work inside the 100-step march.
A PACKING: HDR history RGBA (pre-controls); display = ACES(controls(A))
```

```
SHADER: gen-ethereal-anemone-bloom
IDENTITY (one sentence): a field of gelatinous anemones on a murky seabed, tips fluorescent, bodies feeding in a peristaltic wave.
KEEP VERBATIM: domain-repeated cones, eddy, bass retraction, helical coil, peristalsis, seabed pools, pigment rings, gelatinousSSS. A stores pre-ACES display RGB. Params: current-speed 1, density 0.5, glow 2, murkiness 0.8.
ADD:
  1. Oral disc — a dark mouth and a pale ring on the sand at each anemone's base, using the same cell center as the light pools.
  2. Zooxanthellae — gold-brown speckles hashed from position on tentacle tissue (mat 2), not on the fluorescent tips and not from time.
RESCUES:
  - Sway, camera drift, look-at, and tip hue no longer scale absolute time by audio. Silence keeps sway time*1.5 / time*1.2, drift fullTime*0.4, look fullTime*0.1, hue fullTime*0.4. Bass/mids add phase.
  - Peristalsis was t*(1.5+mid*4)*speed. Default speed 1 and silence keep t*1.5; speed and mids are phase.
  - writeTexture applied ACES and then pow(rgb, 0.4545). The present blit gamma-encodes again. The shader gamma is removed so the plate is ACES once. Stored A stays pre-ACES. The linear minirender PNG will look darker than HEAD; the app should not.
FORBID: another Beer–Lambert/SSS solver; extra map() in the 100-step march or the 3x3 pool loop.
A PACKING: display RGB history (pre-ACES) + semantic tissue alpha
```
