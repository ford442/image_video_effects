# BRIEFS — fork B (interactive-pixel-wind-structure, quantized-ripples)

Written BEFORE any WGSL edit. Harness: `scripts/shader-minirender.mjs`, `SRC=img` (synthetic photo: two discs + gratings), 384 px,
JSON default params, scratch `/dev/shm/r68/{wind,qr}/`, compare helper `/dev/shm/r68/b/cmp.py` (% of left-panel pixels whose max
channel differs by > 4/255). Headline need of the batch: both files have 0 `plasmaBuffer[` reads. Every idea in either header is KEEP VERBATIM.

HEAD renders read (not the header's claims):
- wind (defaults, pointer drifting 0.3,0.4 -> 0.7,0.6, 40 frames, t = 4): streaky, structure-following smear with pale 5 px square
  "grit" blocks (the saltation specks are flat-lit grid cells), two disc-edges with LIC halos, chroma split along the flow. meanL 0.525,
  stdL 0.143, NaN 0, frameMs 669 on the loaded box (the 3x3 smoothed Sobel is 108 texture taps: the whole file is tap-bound).
- quantized-ripples (defaults, two taps at age 0.15 s and 0.45 s, t = 3): faint ring train on the photo under static speckle (the
  frozen grain), cel bands only just readable, no wall interaction, rings carry no information about the scene's depth. meanL 0.491,
  stdL 0.180, NaN 0, frameMs 220.

---

## interactive-pixel-wind-structure

SHADER: interactive-pixel-wind-structure
IDENTITY: the photo is pushed along its own structure-tensor flow (LIC streaks, chroma split, feedback trail), the pointer stirs a
  vortex, a held press is a gust, and coherent areas shed saltating grit.
KEEP VERBATIM: Strength / Turbulence / Trails / Shift roles and mappings; the 3x3-smoothed Sobel structure tensor and the eigenvector
  flow; coherence gate (`windGate`, Idea 1); 6-tap LIC with `licMix` (Idea 2); held-pointer gust, vortex + `mouseFactor` (Idea 3);
  ripple turbulence; cross-gust braid (Idea 4); saltation specks on the 72x54 grid with the slow twinkle (Idea 5); chroma split by
  `shift`; feedback trail from C at `uv - offset*0.5`; alpha from coherence; A = pre-ACES display RGBA (the trail), ACES on writeTexture only.
ADD (2 new native ideas; audio is wired on top, see below):
  6. Dashed saltation. HEAD's specks are flat-lit grid squares, so a grain in a gale looks the same as a grain in still air. A blowing
     grain photographed with a shutter is a dash along the wind: the speck hash is read at 3 taps stepped UPWIND along `eigenvec`
     (cells), the farther taps weaker, so each lit cell trails a comet tail downwind; dash length follows the file's own wind speed
     (`strength`), taps stay on the same 72x54 hash so the grit is still stable in space and only twinkles slowly. Direction,
     not just magnitude (§12.1 tactic 7). Native: the specks are already "grit that rides a coherent flow".
  7. Eddy cascade. HEAD's turbulence is ONE octave of value noise (`noise(uv*10 + time)`); real turbulent wind carries eddies at a
     cascade of scales. A second octave at 2.3x frequency, 1.7x drift speed and 0.56x amplitude (Kolmogorov-ish -5/6 weight) rides on
     the same offset, so `turbulence` stays the amount and the streaks gain fine wobble inside the big wobble. Deepen the kernel
     (§12.1 tactic 1). Native: this is the file's own Turbulence slider.
AUDIO (the batch headline need; each band is a different mechanism of THIS effect, not a gain):
  - bass = gust cells. Patches of stronger and weaker wind, a slow low-frequency noise (`noise(uv*2.2 + drift)`) that multiplies the wind
    offset: `gust = 1 + 0.6*bass*(2*cell - 0.7)`. Gusts in a real wind are patches that sweep across, not a global gain. 1 at bass 0.
  - mid = eddy depth. Mid adds weight to the finer octave of Idea 7 (`0.35 + 0.55*mid`): mid-range energy = mid-scale eddies. 0.56 at mid 0.
  - treble = grit lift. Lowers the speck threshold (`0.78 - 0.14*treble`, more grains leave the ground) and lengthens the dashes of
    Idea 6 (`+ 0.6*treble` cells). 0.78 and base dash length at treble 0.
  Constant-rate drift (`time*rate`), audio only as a bounded amplitude, so there is no time*audio jump. Silent picture = HEAD + ideas 6, 7.
FORBID: springs, extraBuffer state, ripple shock rings, IQ palette, a second structure-tensor pass (108 taps per pass, it would double the
  cost), holographic anything, per-frame hash re-rolls.
A PACKING: pre-ACES display RGBA in A (unchanged). New terms are added into `color` BEFORE the convex trail mix, exactly where the specks
  already were, so stored light does not gain (checked with a 300-frame HEAD / NEW comparison).

§12.1 interrogation
1. Deepen the kernel: turbulence is a single noise octave -> two (idea 7). Grain is a flat square -> a dash with a tail (idea 6).
2. Physics one step further: blowing grains are streaks under a finite shutter; turbulence is a cascade. Gusts come in patches (bass).
3. Promote an intermediate: `eigenvec` is computed per pixel and used for offset/LIC/braid, never for the grit. `strength` is the wind
   speed and is the natural dash length. `coherence` already gates the specks.
6. History: C already holds the trail as pre-ACES colour; I add nothing that is not convex-mixed (checked at 300+ frames).
Tactic 4 (second-order the parameter) considered and dropped: "still-air settling" (trail persistence rising where wind is calm) is
  invisible on a still photograph (history there equals the source), so it would be an idea nobody can see.
No §12.2 row claimed (both ideas are domain-native); no saturated formula used.

RESCUES (checked on HEAD, none needed)
- Strobe / pop: braid `sin(time*0.8 ...)` and twinkle `sin(time*0.6 ...)` are slow; specks are a spatial hash (stable). Noise translates
  continuously. OK.
- NaN: `safeNorm2`, `max(sqrt...)`, no pow. OK. Pointer parked at (-1,-1): `exp(-d^2*8)` is 3e-4 at the nearest on-canvas pixel: negligible,
  no clamp to a corner.
- Time: no slider or audio multiplies absolute time. `noise(uv*10 + vec2(time))` translates at 1 cell/s; value-noise hash `sin(dot*43758)`
  has f32 precision loss at t = 600 (lattice index ~ 610): render T0 = 600 to see if it degrades; fix only if it does.
- Texel corners (`uv = gid / res`): half a texel; left as is (a global half-pixel shift for no visible gain, per the batch-66 precedent).
- C compounding: A stores the convex mix of source colour and warped history: no gain. To be proved with 300 frames HEAD vs NEW.
- Open question for the coordinator (not a rescue): `eigenvec` is the eigenvector of lambda1, i.e. the gradient direction (across edges), so
  the "flow" runs ACROSS edges and the LIC streaks smear across them; the header calls it "along the flow". It is the file's look, left alone.

---

## quantized-ripples ("Haptic Ripple Field")

SHADER: quantized-ripples
IDENTITY: click ripples travel through the photo as a ring train (fundamental + deep-water octave), displacing and posterizing it with
  fewer colour levels on the crests, cel-lit by the ring slope, with a flat pressed dimple under each tap.
KEEP VERBATIM: the four param roles and mappings (Surface Stiffness, Damping Ratio, Touch Texture, Decay Mode); the 50-ripple loop with
  the age <= 3.5 gate; pressure from the previous click; `decayProfile`; `envelope`; dispersion octave (phase2 / wave2 0.42);
  crest posterization (`crestQ`, 0.42); held-pointer fallback when no ripples exist; cel bands (`cel * 0.17`, five bands); touch
  dimple (`pitW` 0.9); frozen grain + `jitterW` repair; `touchTexture`; alpha; A = raw (effectStrength, shimmer, roughness, alpha),
  C unread; ACES on writeTexture only.
ADD (2 new native ideas; audio is wired on top, see below):
  5. Wall reflection. A ripple tank has walls; HEAD's rings run through the frame edge as if the surface were infinite. Image-source
     method: the nearest of the four mirror images of each ripple (reflected across x = 0, x = aspect, y = 0, y = 1 in the aspect space the
     loop already uses) adds a reflected fundamental with reflection coefficient 0.55 (first card said 0.4; a single fresh tap at the wall moved only 2.4 % of pixels, so it was raised), through the same `envelope` / `pressure` / `decay`,
     into `interference`, `energy`, `slope` (so its crests are cel-lit) and `displacement`. Only the nearest image per pixel is evaluated
     (one sin + one cos per ripple) to stay inside the cost cap. Native: the ring field's boundary condition (§12.1 tactic 2).
  6. Shoaling. The JSON claims `depth-aware`, but HEAD only reads depth for alpha. Water waves shorten where the water is shallow, and
     a ripple that crosses the photo's depth map should bend around it. Per ripple the depth under its origin is sampled once
     (`non_filtering_sampler`, at uv, as the engine requires) and the local wavelength follows the pixel's depth RELATIVE to that
     origin: `localFreq *= 1 + 0.35 * (depthHere - depthAtOrigin)`. A flat depth map changes nothing; a scene with relief bends the
     rings (the depth map is the bathymetry; value up = deeper = longer waves). Native: the effect's own `depth-aware` tag.
AUDIO (the batch headline need; each band is a different mechanism of THIS effect, not a gain):
  - bass = speaker swell. The pointer is already the source when no click exists; bass makes it a woofer: one long (3.5x the ring
    wavelength) concentric swell from the pointer, `sin(distP*0.28*stiffness - time*1.2)` * bass * 0.5 / (1 + 3*distP), on the same
    surface: it refracts the photo and is cel-lit like the rings. CHANGED after the first render: the first card put the swell fully into
    `interference`; the render showed frame-wide confetti (HEAD's frozen grain meeting `floor(rgb*levels + interference*0.75)`), so the swell
    now enters `interference` at 0.25, `energy` fully, displacement x3 and slope x1.2 (a long wave's true slope is too small for the five cel bands). Off canvas (pointer parked at -1,-1) the source falls back to the
    centre. Amplitude only, constant rate: 0 at bass 0.
  - mid = ring-down. Mid sustains the surface: `damping * (1 - 0.3*mid)` before `decayProfile` and `envelope` (amplitude-only, no phase
    jump). Unchanged at mid 0.
  - treble = capillary wavelets. A third, short wave per ripple (2.6x wavenumber, 3x angular rate: capillaries outrun gravity waves) of
    amplitude `0.22 * treble * wave3`, inside the loop beside the dispersion octave. Zero at treble 0.
  The three bands touch three different parts of the height field (global swell, decay, a per-ripple wavelet).
FORBID: a gated wave-front (the batch-66 card measured it cannot show a second ring at these speeds), a solver, springs, extraBuffer state,
  caustics / Cauchy / Fresnel, thin film, touching the cel gain or `pitW` (open call of batch 66; flagged below, not changed).
A PACKING: raw (effectStrength, shimmer, roughness, alpha), C unread (unchanged).

§12.1 interrogation
1. Deepen the kernel: a sum of circular waves on an infinite plane -> a bounded tank (image sources) with a spatially varying wavelength.
2. Physics one step further: walls reflect; shallow water slows and shortens waves; capillary waves lead the gravity train.
3. Promote an intermediate: `depthSample` is read and used only for alpha; `dist`, `dir`, `pressure`, `envelope`, `decay`, `localFreq` are
   reused unchanged by the reflected term.
6. History: C unread, stays unread.
No §12.2 row claimed for 5 (domain-native); 6 is the file's own `depth-aware` feature (domain-native); `dispersion-water` is not claimed again
  (already in the header, KEEP VERBATIM).

RESCUES (checked on HEAD)
- Strobe: the grain-re-roll defect was repaired in batch 66 (frozen grain). Re-checked by a 16 ms frame-to-frame diff before/after my edit.
- NaN: `dist` divisions guarded, no pow. Time: none multiplied by audio or slider; `time - ripple.z` ages are bounded by the 3.5 s gate, no drift.
- Pointer parked at (-1,-1): the HEAD fallback (no clicks at all) puts rings centred off-canvas, weak and harmless; left. My swell falls back
  to the frame centre off-canvas.
- Texel centres already `+ 0.5`. Depth read at `uv` with a non-filtering sampler (correct for a canvas-sized depth texture).
- Open call carried over from batch 66 (not changed here): the default picture after a tap is busy; `cel * 0.17` / `pitW` 0.9 are easy to halve.

CHANGES AFTER THE FIRST RENDER (what the proof forced; the cards above are the final intent)
- ripples: swell routed mostly through slope / displacement / energy instead of `interference` (confetti); reflection coefficient 0.4 -> 0.55.
- ripples: capillary terms sit behind a uniform `treble > 0.001` branch (silence skips two transcendentals per ripple); the wall image and the
  depth read sit behind `decay * pressure > 0.04` (faded rings skip them) and fade in over 0.04..0.10 so nothing pops at the cut.
- wind: base weight of the eddy octave 0.5 -> 0.35 (0.5 softened HEAD's streak texture too much at silence; mid lifts it to 0.9);
  treble gain trimmed (threshold 0.18 -> 0.14, dash +0.8 -> +0.6) after treble 0.9 moved 55 % of pixels.
