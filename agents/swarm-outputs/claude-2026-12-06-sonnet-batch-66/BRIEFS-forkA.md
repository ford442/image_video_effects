# BRIEFS — fork A (written before any WGSL edit)

Files: edge-glow-mouse-em, chroma-threads-gabor. Both image-input (pointer maps directly; nothing flipped). Both are 2nd/3rd passes:
every header idea is KEEP VERBATIM. Scratch: `<S>/a/` (`<S>` = /tmp/claude-0/s/994189572733/scratchpad). Harness: `agents/mr_wide.mjs`
(extraBuffer [133..] zeroed every frame, like the engine). Compare tool: `<S>/a/cmp.py`, slider sweep `<S>/a/sweep.sh`.

## edge-glow-mouse-em

SHADER: edge-glow-mouse-em
IDENTITY: the photo with a charged cursor on it — image edges near the pointer emit chromatic light, the Coulomb field of the cursor
displaces the picture along its direction, a moving charge's magnetic term rotates hue, and "field vis" tints the field lines.
KEEP VERBATIM: four sliders and the double roles (x edgeThreshold+chargeStrength, y glowRadius+fieldVis, z glowIntensity+distortion,
w colorCycle), `hueShift`, `acesToneMap`, soft inverse-square core (Idea 1: `electricField` with `core`, `fieldCore = 0.035 + glowRadius*0.28`),
Laplacian corona (`corona`, thresholds), field-line advection streak (`prevGlow` from exact C at `pixel - advectOffset`, 0.35), leading-edge
glow (`lead`, 0.7), `displacedUV` field distortion, `edgeGlowColor` sinusoid palette, `coreGlow`, alpha semantics, depth pass-through.
A PACKING: ACES display RGBA (unchanged) — except texels (0,0)/(1,0), which carry the pointer track (see R1). B unused.

### RESCUES (proved on HEAD, listed apart from ideas)
R1 Pointer velocity is inert AND racy. HEAD keeps the previous pointer in `extraBuffer[133..134]`, written by thread (0,0) and read by every
   thread; the engine rewrites [133..255] with zero before every dispatch. PROOF (instrumented HEAD copy, parked pointer at (0.3,0.6), 10 frames,
   `mouseVel` and `bField` written to RGB): `mouseVel = mousePos*60` (a POSITION, 18..36 "uv/s") on 6.3 % of pixels and exactly 0 on the rest, in
   scattered 16x16 tiles (the workgroups that ran before thread (0,0)'s store landed) — `<S>/a/eg_probe_0.3.png`; a second pointer position
   gives 4.2 % in a different tile set. So at HEAD `lead` (Idea 2 above) and the hue rotation `bField` are confetti tiles at a parked cursor and
   never a real velocity. Fix: pointer track in A texels (0,0)/(1,0), exactly the scheme already shipped in `block-distort-em` and
   `mouse-electromagnetic-aurora` (`[mouse.xy, fract(time), 0.7371]` / `[smoothed velocity.xy, 0, 0.7371]`, dead-band, clamp 6 uv/s); the
   `prevGlow` history load skips those two texels. `bField` also gets the same soft core as the E-field and a `tanh` bound (with a real velocity,
   the unregularised 1/d^3 term reaches > 100 rad of hue near the cursor). THE DEFAULT (parked-pointer) PICTURE CHANGES: no confetti tiles,
   no hue rotation, no leading-edge glow until the pointer actually moves.
R2 Streamline speckle is re-rolled every frame. `streamUV = uv + fieldDir*hash12(uv*100 + time*0.5)*0.02` then `hash12(streamUV*200 + ...)`:
   the 0.02 uv shift times 200 is four hash cells, so the noise is a new draw each frame. PROOF (HEAD, frames 1/60 s apart, parked pointer):
   57.4 % of pixels move by more than 0.05; with the streamline mix removed the same frame loses 58.8 % of its pixel difference to HEAD (meanL
   .470 -> .424). It is TV static over the whole frame at the default Field Vis. Fix (minimal): hash fixed to the pixel grid, no time term,
   same `smoothstep(0.4, 0.6, .)` and same cyan/gold mix.
R3 `atan2` seam in `fieldColor`: `atan2(d.y, d.x)*0.159 + 0.5` jumps 0 -> 1 at the ray pointing -x from the cursor. PROOF (debug render
   `fieldColor` only, cursor (0.5, 0.5)): row 111 left of the cursor = cyan (0, .6, 1), row 112 = gold (1, .8, 0). Fix: `0.5 + 0.5*fieldDir.y`
   (the continuous form block-distort-em and mouse-electromagnetic-aurora already use; equal to HEAD at angle 0).
R4 Texel corners: `uv = gid/res` -> `+ 0.5` (the C loads stay exact on `pixel`).
NOT FIXED (found, left alone): the E-field and `glowFalloff` measure distance in uv (an ellipse on a 16:9 screen) while `coreGlow` is
aspect corrected. Correcting it would shrink the glow disc by 1/aspect horizontally: a look change, flagged as an open call.

### ADD (2, domain-native: electromagnetism)
5. Iron-filing field lines (flow-aligned smoothing / LIC, §12.9 H; `lic` is unused in `upgrades:idea-usage`). The stable speckle of R2 is
   averaged +-8 steps along the field line through the pixel (a single point charge, so the line is the radial ray: no field evaluation per
   step). The grain stretches into filaments that radiate from the cursor. Consumes `fieldDir` / `fieldMag` / `fieldVis` that the file already computes.
6. Gauss-flux edge weighting (domain-native, no §12 row). Flux through a surface element is E.n. The edge normal comes from the luma
   gradient of the four taps already loaded (cR/cL/cU/cD); `flux = |n.E|` multiplies the edge glow and the Laplacian corona
   (`mix(0.5, 1.3, flux)`, mean 1.01 for random edge orientations). Edges that face the charge glow, edges that run along a field line do not.
FORBID: springs, ripple shock rings, a second palette, thin-film, a new solver, any state in extraBuffer.

### §12.1 interrogation
1 Kernel: the "field line" is a hash that only says "there is noise where the field is strong"; the next-better approximation is the same noise
  integrated along the line (LIC). 2 Physics: E . n is what a conductor surface does to field lines (they meet it at right angles); a moving charge
  also has a magnetic term (kept, now with a real velocity). 3 Promote: the luma gradient is computed implicitly in `colorEdge` and thrown away as
  a direction; `fieldDir` is a direction already. 6 History: C is read as glow at `pixel - advectOffset`, stays; the two track texels are carved
  out of it.
### §12.4 admission: LIC row (H) — consumes `fieldDir`, stays in the file's own field-line mechanism; deletion test passes both ways (still the
  EM edge glow; the filings alone are not this effect). Not a saturated row. Idea 6 has no §12 row.

## chroma-threads-gabor

SHADER: chroma-threads-gabor
IDENTITY: the photo seen through horizontal vibrating threads (density slider), the threads shiver near the pointer row, each thread takes a
palette colour from three Gabor orientation responses, plus a per-pixel grain-following shift and a bright filament core.
KEEP VERBATIM: sliders (x density, y amplitude+freq, z split+sigma, w Gabor response), `gaborResponse` (9x9 max, cos kernel), the three
orientations, palette weights, `orient`/`grain` (Idea 1 "grain-following nudge"), `threadID`/`mask`/`threadPattern`, vibration + influence +
mouseDown, channel split, `threadColor = mix(photo*mask, gabor*mask, 0.5)`, filament core (Idea 2, `core` 0.42..0.05 and `* 0.85`),
highlight, alpha, depth write, A = ACES display RGBA. Texel-centre `uv` already correct.
A PACKING: ACES display RGBA (unchanged); C unread.

### RESCUES
None applied. FOUND AND FLAGGED AS AN OPEN CALL (look-changing, so only the minimum is done): the "Gabor texture analysis" is a luma detector.
The kernel `gaussian * cos(2 pi f x)` is truncated at +-4 px and is not zero-mean. Analytic DC gain over the Gaussian sum at the default
(f = .175, sigma = 2.75): -2.21 / 38.5 at 0 and 90 deg, +0.82 at 45 deg; at f = .05 it is 90 % of the Gaussian sum (the filter is a blur). PROOF
on the render: a FLAT grey source (rgb .5, no texture at all) gives `totalResponse > 4` at every pixel and `orient = 0.80 rad` (pi/4, spread
.498 .. .502 of pi/2); on the photo the percentile spread of `orient` is the same. So Idea 1 ("grain-following nudge") is a constant diagonal
shift of about 0.024 uv at the default, and the palette follows luma, not texture orientation. A zero-mean kernel is a one-line change per
accumulator, but it also needs `gaborColor` gated by energy (the normaliser `+0.001` makes flat areas black) and it removes the all-frame pastel
wash that is the HEAD look. Not done; see the open call in NOTES-forkA.md.

### ADD (2, domain-native: yarn / woven picture; both nearly free — no new texture loads, no Gabor input)
3. Ply twist on a lit cord. Each thread gets a signed across-width coordinate `s = (fract(uv.y*density) - 0.5)*2` (its `abs` is the existing
   `threadPattern`). A cylinder lit from above (`n = (0, s, sqrt(1-s^2))`) shades the thread round, and a slanted cos band along the thread
   (pitch about 3 thread widths, slant from `s`) is the ply twist. Faded out under about 4 px of thread width so a coarse render does not alias.
   Adds to the filament core; the core itself is untouched.
4. Weft weight follows the tone (line-screen / jacquard weight). The thread width edges `smoothstep(0.9, 0.6, tp)` move with the photo luma of the
   same sample the colour uses: `smoothstep(0.9 + k, 0.6 + k, tp)`, `k = (luma - 0.46)*0.32`. Bright areas fatten the thread, shadows thin it, the
   picture is woven into the thread weight; average width is HEAD's at the mean tone.
FORBID: a new Gabor kernel, springs, ripples, warp threads / a second weave axis (that would be a new motif), a new palette.

### §12.1 interrogation
1 Kernel: the next-better approximation of a thread is a round cord with a twist, not a flat stripe. 2 Physics: a lit cylinder and the ply
  helix are the first-order things a yarn shows. 3 Promote: `tp` / `threadPattern` is computed as an absolute value and the sign (which side of the
  thread) is thrown away; `gSample` luma is sampled and only its channels used. 4 Second-order the parameter: the thread width is a constant
  (0.6..0.9 edges); make it vary with the tone. 6 History: none (stateless).
### §12.4 admission: no §12 row claimed for either (domain-native); both pass the deletion test: delete 3 -> still the same threads; delete the
  threads and keep 3 -> a twist on nothing.
