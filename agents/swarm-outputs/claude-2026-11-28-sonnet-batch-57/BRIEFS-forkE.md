# BRIEFS — fork E (monument, tortoise). Written before any WGSL edit.

## gen-brutalist-monument

HEAD findings (512x288; sheet `<scratch>/e/bm_head_sheet.png`): meanL 0.09 at defaults; architecture invisible.
- Sky/fog colour is a constant (0.05,0.05,0.06) and ambient is 0.02, so unlit concrete = background = black.
- Default camera (height 15, aim y=2) looks 15..51 deg DOWN; the pillar ring (radius >= 28) only shows its feet at the top edge, 89 % fogged at t=50.
- Domain repetition has no neighbour bound: a ray crossing a cleared/short cell can step through the next cell's pillar.
- `time * (0.1 + mids*0.5)`: audio multiplies accumulated time, so the orbit teleports on every mids change.
- Board lines (period 0.17 world units) alias into moire at distance.

Interrogation: (1) fog = scalar exp to a constant colour; next step is per-channel extinction plus direction-dependent in-scatter. (2) A hazy sun makes a forward-scatter aureole; an occupied concrete tower shows light behind its deep reveals. (3) `sun_dir` (only used for stain strength) and the slot `band`/core geometry are computed then dropped. (6) No C read; none added.

IDENTITY: massive board-formed concrete pillars ringing a plaza, a floating brass octahedron, slow orbiting camera, haze.
KEEP VERBATIM: pillar/ground/octahedron SDFs and cell layout; floor-reveal slots; board lines, tie holes, drip stains, pour joints, aggregate pop-out; step AO; Sun Angle / Fog Density / Artifact Scale / Complexity roles; mouse x = orbit, mouse y = camera height; A = pre-ACES display RGBA.
RESCUE (not ideas): eye-level framing; lit sky gradient + sky ambient from the Sun Angle; lighter haze density; cell-edge march bound; audio-orbit fix; footprint fade on fine concrete detail.
ADD:
  1. Henyey-Greenstein sun haze (§12.2F, row E): in-scatter brightens toward the sun, so the aureole follows Sun Angle and pillars silhouette against it.
  2. Rayleigh aerial perspective (§12.2F, row E): extinction per channel, distant masses cool toward blue-grey, near concrete stays warm.
  3. Occupied bays (domain-native): warm light deep in a hashed subset of floor-reveal bays, with soffit spill; stronger as the sun drops.
Admission: 1 and 2 consume t, rd, sun_dir already computed; 3 consumes the slot geometry already carved. No state, no params.
FORBID: springs, click rings, palettes, new geometry.
A PACKING: pre-ACES display RGBA (unchanged); ACES on writeTexture.

## gen-prismatic-cyber-chrono-void-tortoise

HEAD findings (sheet `<scratch>/e/tt_head_sheet.png`, crop `tt_head_crop.png`):
- Framing: the animal is cut off at the bottom edge in every pose (flippers and belly out of frame).
- Speckle patches where the shell and flesh surfaces coincide: the binary material pick `shell < flesh` dithers per pixel.

Interrogation: (1) binary material pick -> weight from the same two distances. (2) A swimming animal in plankton water fires shear-triggered bioluminescence along its strokes; a living reptile has eyes and a third eyelid. (3) `gait` is computed for the capsules and dropped (its derivative is flipper speed); the head capsule end is a ready eye anchor. (6) No C read; none added.

IDENTITY: dark glass tortoise with a fractal prismatic carapace, swimming over a striped abyssal sea with a bubble column.
KEEP VERBATIM: anatomy SDFs, KIFS shell, bubbles, growth annuli, hawksbill mottling, sutures, clock sweep and pips, plankton lanes, motes, ripple rings; Time / Audio Reactivity / Brightness / Evolution Speed roles; mouse orbit, twist, lean-in; A = ACES display.
RESCUE: gaze tilt so the whole animal frames; smooth flesh/shell weight.
ADD:
  1. Eyes with a nictitating blink (domain-native): amber iris, round pupil, catchlight; a pale third lid sweeps up every few seconds.
  2. Shear-lit flipper wake (domain-native): blue dinoflagellate flashes shed from the four flipper tips, brightness proportional to each tip's stroke speed at the moment it was shed, trailing aft and outward, occluded by the body.
No §12.2 rows used.
FORBID: new springs, palettes, extra creatures, screen overlays unrelated to the stroke.
A PACKING: ACES display RGBA (unchanged).
