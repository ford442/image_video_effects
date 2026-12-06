# BRIEFS — fork C (written before any WGSL edit)

Files: mirror-dimension, audio-voronoi-displacement. Both are image-input (no generative flip; pointer maps directly).
Both are 3rd passes (header ideas below are KEEP VERBATIM).

## mirror-dimension

SHADER: mirror-dimension
IDENTITY: a kaleidoscope of the photo — polar fold into `segments` mirrored wedges around a pointer-led centre, spinning, with a
bevelled crease, a bright tube axis, and treble light along the mirror lines.
KEEP VERBATIM: polar fold (`fract` modulo + triangle fold, 2n wedges of pi/n), param roles (segments / spin / shift / zoom),
`foldUV` geometry (offset*0.1, zoom, aspect), click spin kicks (exp(-age*2)*2 rad, hash-signed), mirror bevel (inset 0.02 rad, dark
x0.32), fold fringe (R/B angular steps 0.05*bevel), tube caustic `exp(-r*(1.1+zoom*0.9))*0.38`, per-segment FFT shimmer
`(e-0.5)*0.16`, treble seam glow `pow(closeness,6)*treble*0.45`, alpha semantics, A = ACES display RGBA.

ADD
  4. Reflection loss with a glass tint — every mirror bounce costs reflectance and a back-silvered glass mirror is green:
     per-channel `R = (0.935, 0.965, 0.945)^k`, k = reflections between the image and the object wedge
     (min(w, 2n-w) from the wedge index, wedge 1 is the identity-parity wedge). Images far round the tube are darker and
     greener, with a one-bounce step at each mirror line. (domain-native: kaleidoscope optics; no §12.2 claim)
  5. Object-cell tumble — in a real scope the bead chamber turns independently of the mirror tube. The sampled source wedge
     rotates by `-0.37 * (time * baseRot)` (kept proportional to the Spin slider: Spin 0 stays frozen, and the sign flips with it),
     so the figure evolves behind the mirror lines instead of looping. Spatial mirror symmetry is untouched (offset is added
     after the fold). (domain-native; no §12.2 claim)
FORBID: springs / ripple shock rings, palettes, thin-film, a second fold, noise warps.
A PACKING: ACES display RGBA (unchanged).

§12.1 interrogation
1. Deepen the kernel: the kernel is "fold an angle, sample". The next-better approximation of a mirror tube is that every reflection
   attenuates and tints (bounce count), and that the object cell is a separate rotating body.
2. Physics one step further: first-order side effect of a mirror tube is loss per reflection (light dies down the tube) and
   the glass colour cast. (tube caustic = piled-up light on the axis is already there.)
3. Promote an intermediate: the wedge index `floor(a / hs)` is computed (as `segIdx`) only to read a dead buffer; it is exactly the
   bounce count the loss needs.
6. History: C is unused and stays unused (stateless fold).

RESCUES (proved on HEAD; listed apart from ideas)
  R1 Data race / inert spring. Thread (0,0) writes the spring state to extraBuffer[133..138]; every other thread reads it. The
     engine zeroes [133..255] each frame, so the "spring" restarts at the target every frame (no lag, ever) and the other
     workgroups race the write. PROOF on HEAD: the same inputs rendered twice give frames that differ in 18.5% of pixels,
     in 16x16 tiles where the centre read as (0,0) (`md_h_race.png`). Fix: stateless, centre = raw pointer.
  R2 Dead per-segment FFT shimmer. `plasmaBuffer[segIdx+1u].x` reads indices that are never written (buffer is 2400 bytes of
     zeros, only [0] is written): segEnergy is always 0, so the whole picture is a constant x0.92 and never pulses. Fix:
     FFT bins (log-spaced per segment), formula unchanged, so silence still gives HEAD's x0.92. The segment index is now
     modulo `segments` (HEAD's mod 8 would have put a seam at the atan2 cut once the shimmer is live).
  R3 Absolute time x audio. `a += time * baseRot * (1 + 0.5 bass)` multiplies absolute time by audio. PROOF on HEAD: at T0=600
     audio 0.3/0.2/0.1 vs silence moves 64.8% of pixels (the phase jumps by time*rot*0.5*dBass). Fix:
     `time * baseRot + baseRot * bass * 0.6` (bounded push).
  R4 Edge smear. `foldUV` clamps, so every sample beyond the photo stretches the edge row/column. At the default Zoom 24.8% of
     pixels sample outside the image (46.9% at Zoom 0.75, 63.8% at 1.0): the wide purple rays in the HEAD render are the
     right-hand edge column smeared. Fix: mirrored repeat (the photo as its own mirror cell). THE DEFAULT PICTURE CHANGES.
  R5 Half the mirror lines are bare. The fold gives mirror lines at a = 0 AND a = pi/n, but bevel / fringe / seam glow / alpha
     measure the distance to a = 0 only (closeness is a linear ramp across the wedge): n of the 2n lines carry the idea.
     Fix: distance to the NEAREST mirror line; fringe reflected at both lines. THE DEFAULT PICTURE CHANGES (twice the bevels).
  R6 Texel corners (`uv = gid / res`): + 0.5.

## audio-voronoi-displacement

SHADER: audio-voronoi-displacement
IDENTITY: a stained-glass Voronoi mosaic over the photo; each cell shoves the picture toward its site, walls stay visible, bass /
mids / treble move and brighten the cells; pointer gravity.
KEEP VERBATIM: voronoi 3x3 jittered sites with bass/mid wander, hash slide `toCenter * bass * displacement`, site bulge
`siteDir * displacement * (0.55 + bass)`, visible ridge (dark wall x0.55 at 0.75, glow `0.12 + mids*0.45`), freqColor tint, treble
sparkle, pointer gravity + held click pulse, ACES, alpha formula, A = ACES display RGBA (C not read), depth write.

ADD
  3. Exact wall width (§12.9 G, Voronoi border distance) — the ridge was `F2 - F1`, which is not a distance and so is wide at
     long walls and pinched at junctions. Second pass over the 3x3 sites that were already hashed: `min dot(0.5 (r0 + r),
     normalize(r - r0))`. Same thresholds (halved: F2-F1 ≈ 2 d), even-width walls. (§12.9 row G, native on cells)
  4. Every cell listens to its own FFT bin — the header says "audio-fft" and the file reads only the three plasma bands. Each
     cell hashes (stable id) to a log-spaced bin (86 Hz .. ~12 kHz, `0.55*(2^(6x)-1)/63`, tilt to compensate the falling
     spectrum); its energy adds to its own bulge length and its own wall glow, scaled by the Audio Reactivity slider. Bass
     still drives everything as before. (§12.9 K Log-frequency bands, native on spectrum visualisers)
  5. Dome glint on the bulge — the bulge pulls the picture toward the site like a convex lens but the lens was never lit. Normal
     from the vector to the site (already computed, `toSite`), one lamp upper-left: lit crescent + tight glint on the lamp side of
     every cell and a shaded side opposite; relief scales with the Displacement slider (0 = flat, as the bulge is). (domain-
     native: displacement maps are lit; no §12.2 claim)
FORBID: springs, ripples, palette overlays, thin-film, new click fronts, replacing the wall with an outline.
A PACKING: ACES display RGBA (unchanged).

§12.1 interrogation
1. Deepen the kernel: the wall metric (F2 - F1 -> true border distance).
2. Physics one step further: a displacement map is lit; a lens has a glint.
3. Promote an intermediate: `toSite` (used) and the second-nearest distance (now replaced by the exact border); the cell id
   (used only to seed a colour) is the natural key for a per-cell FFT bin.
6. History: C is not read; not asked.

RESCUES (proved on HEAD)
  R1 Sites leave their cell. Bass/mid wander is added to the jitter unbounded (amplitude `band * react * 0.3`, up to 1.2 cell) so
     the true nearest site is outside the 3x3 search: grid-aligned rectangular cut-outs. PROOF on HEAD: audio 1.5/1.2/1.0 at
     Audio Reactivity 1.0 (`av_head_crops.png`, right). Fix: site position folded back into its own cell with a triangle wave
     (identical to HEAD while the wander stays inside the cell), so the 3x3 search is exact.
  R2 Cell identity re-rolled every frame. `cellHash = hash12(cellX, centerX)` where centerX is the animated site x: with any
     audio each cell's slide direction and tint change every frame. Fix: hash of the stable cell id (both coordinates).
     The sparkle hash used `cellX` only, so a whole column twinkled together; now both coordinates.
  R3 Direction singularity. The bulge is a unit vector times a constant; inside that distance of the site the sample overshoots the
     site and flips (the dark "pupil" ring dot at every site in the HEAD render). Fix: `toSite * mag / sqrt(len^2 + mag^2)`,
     which equals HEAD away from the site and goes smoothly to the site. THE LOOK CHANGES IN A SMALL DISC AROUND EACH SITE.
  R4 Pointer gravity is an ellipse (`uv - mouse` without aspect). Fix: aspect-correct. Texel corners: + 0.5.
  Tag: `audio-fft` was claimed with no FFT read; idea 4 makes it true.
