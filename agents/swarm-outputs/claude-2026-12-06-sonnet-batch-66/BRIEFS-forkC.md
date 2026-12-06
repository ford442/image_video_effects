# BRIEFS — fork C (written before any WGSL edit)

Files: chronos-brush-explosion, cursor-aura-explosion. Both image-input (pointer maps directly, nothing flipped). Both are 2nd passes
(header ideas below are KEEP VERBATIM). They are twins (same pasted `prismDisplace` + ripple-shockwave block), so the new ideas differ
and avoid the saturated optical rows (Cauchy dispersion, flare ghosts, Fresnel, inverse-square, thin film): neither file gets another
dispersion row.

HEAD proofs (renders in `<S>/c/head/`, debug copies in `<S>/c/dbg/`, harness `agents/mr_wide_batch66_forkC.mjs`, `MDOWNN` = frames with
the button held):

- P1 aspect skew (both files). Debug copy of HEAD aura that outputs `(rUV - bUV) * resolution`: at 384x224, 30 degree steps around the
  ring (radius 56 px), |R-B| = 371.7 px at 0/90/180/270 and 394-428 px in between (1.15x), and the DIRECTION is wrong off-axis: at 30,
  150, 210 and 330 degrees the offset is (370, 216) px, i.e. along the radius (a pure radial push), while at the cardinal points it is
  tangential. The swirl is meant to be tangential everywhere. Cause: `toMouse = uv - mousePos` and `perp = (-sin a, cos a)` are built in
  uv space (a uv circle is a wide ellipse on screen) while `mask`, `limb`, `ring`, `core`, brush and ripples are aspect-corrected. A square
  frame (224x224) is isotropic (371.7 -> 216.8 at all four points), so the defect only exists on wide frames.
- P2 chronos rim darkening. Debug copy that writes the stored `canvasState`; 30-frame stroke at default params on a STATIC scene (frozen
  must equal live). stored.rgb / live.rgb by coverage a: [0.9,1.01) 0.999, [0.6,0.9) 0.967, [0.3,0.6) 0.906, [0.05,0.3) 0.863 (n = 693 /
  863 / 1154 / 4552 px). Cause: `mix(canvasState, vec4(frame.rgb, 1), soft)` blends the frozen rgb from the empty (black) canvas by the
  partial soft mask, so a rim pixel stores `soft * frame` with coverage `soft` (premultiplied rgb read as straight alpha); the thawing
  tail keeps the dark rgb.
- P3 texel corners (both): `uv = gid / res`, so the bilinear `readTexture` read averages four texels (half-texel blur) and every
  pointer distance is off half a texel.

## chronos-brush-explosion

SHADER: chronos-brush-explosion
IDENTITY: a time-freeze brush. Hold and drag: the photo under the brush is frozen into `dataTextureC`, the frozen stroke thaws back to
live at the Decay rate, its thawing rim splits into a prism around the pointer, and clicks send chromatic shock rings through the frozen
canvas.
KEEP VERBATIM: brush (`brushSize = max(0.01, x*0.2)`, `smoothstep(brushSize, brushSize*0.5, dist)` gated by button, step(dist, brushSize)),
decay rate `mix(0.9, 1.0, decay)`, Idea 2 rim thaw (`rim = 1 - |2a - 1|`, `heldAlpha * mix(1, 0.90, rim)`), Idea 1 rim prism share
(`prismAmt = prismStrength * mix(mixFactor*0.22, 1, rim)`), the 3 prism taps (R/G/B at -1/0/+1 x dispersion), ripple shock block
(freq 30, 2.5 s, 0.05, hold x2.5), `frozenAt` exact C loads, `mix(live, frozen, smoothstep(a))`, edge saturation boost, spectral glow at the
pointer, semantic alpha (displacement x freeze), depth pass-through, A = raw freeze RGBA (rgb frozen photo, a coverage), ACES on
writeTexture only.

ADD
  3. Meltwater meniscus — where the freeze melts, surface tension bends the picture like the edge of a water drop. The slope of the
     coverage (central difference of C.a, 4 exact loads) offsets BOTH the frozen and live taps along the slope, weighted by the thawing
     rim, amplitude from the existing Prism Strength slider (so the slider stays live and the default amplitude is a few px). The stroke's
     whole border (not only the head) gets a lens edge that melts away with the coverage. (domain-native: meltwater; nearest §12.2D
     "surface tension" row, 6 files, not saturated)
  4. Freeze depth under dwell — time frozen longer is frozen deeper. Under the held brush the coverage keeps rising past 1 (cap 4):
     `a += soft^2 * 0.12 * (4 - a)`, and the existing decay (and the existing rim thaw) spends that depth before the stroke starts to
     thaw. Slow strokes and held clicks leave a long, tapered tail; a fast flick stays thin, with no velocity state (pressure from the
     history the file already owns). (§12.2C "dwell pressure", 13 files, not saturated; the speed-thinning kinematics fall out of it.)
FORBID: another dispersion/Cauchy row, ghosts, springs, new ripple fronts, a second brush, a particle shatter.
A PACKING: raw freeze RGBA unchanged; rgb = the frozen photo, a = coverage, now allowed to exceed 1 (depth, <= 4). Everything that reads
a clamps it or goes through `smoothstep`/`min(a, 1)`.

RESCUES (proved on HEAD, listed apart from ideas)
  R1 aspect skew of `prismDisplace` (P1). Fix: do the geometry in aspect-corrected space and map the offset back to uv; the amplitude
     is multiplied by `aspect` so the cardinal-point px displacement equals HEAD's (same strength, circular geometry). Square frames are
     unchanged. THE DEFAULT PICTURE CHANGES on wide frames (reported below).
  R2 premultiplied rim (P2). Fix: straight-alpha blend, `rgb = mix(rgb, frame, soft / max(soft + a*(1 - soft), 1e-3))`: an empty pixel
     takes the frame as is, a full pixel keeps HEAD's formula. THE DEFAULT PICTURE CHANGES (tail and rim are no longer 6-14 % dark).
  R3 texel centre `uv = (gid + 0.5) / res` (P3).

§12.1 interrogation
1. Deepen the kernel: the kernel is "freeze = copy the frame into C under a soft disc, thaw = decay the coverage". The next-better
   freeze is one with a depth (pressure) and an honest straight-alpha copy; the rim of a melting thing is a meniscus, not a bare
   colour split.
2. Physics one step further: ice that melts leaves a liquid edge that refracts (meniscus); a frozen layer that was pressed longer is
   thicker and takes longer to thaw.
3. Promote an intermediate: `canvasState.a` is already the thickness-like field of the whole effect and its spatial slope has never
   been read; `heldAlpha` is the quantity that the rim formula already treats as "how far through the thaw".
6. History: C is read as raw freeze RGBA. The only extra continuity that fits without changing the packing is letting `a` exceed 1
   (depth). No new channel, no extraBuffer.

Formula admission (§12.4): meniscus consumes C.a (exists) and the existing rim; dwell consumes `soft` and C.a. Neither needs a new
solver, state, binding or spring. Deletion test: remove either and the effect is exactly HEAD (brush + prism + thaw); keep only either
and it is not this effect.

## cursor-aura-explosion

SHADER: cursor-aura-explosion
IDENTITY: a glowing cursor aura that is a prism: a disc around the pointer in which R/G/B are sampled from different places (tangential
swirl, strongest at the limb), a cycling-hue spectral ring on the aura edge, a core that spends the photo before its violet glow, and
click shock rings that split R/G/B.
KEEP VERBATIM: radius `x*0.5` + `sin(time*3)*0.02` breathing, mask smoothstep(+0.05), Idea 1 limb dispersion
(`dispAmt = prismStrength * mix(0.22, 1, limb)`), the 3 prism taps at -1/0/+1 x dispersion, ripple shock block (30 / 2.5 s / 0.03, hold
x(1+1.5 down)), edge high-pass `edges*2 + (0,.5,1)*intensity`, mix 0.6 / saturation 1.5, the cosine-palette ring
(`ringHue = fract(dist*5 + time*0.5)`, ring width 0.01), Idea 2 core (`exp(-d^2*100)`, 0.42 luma, 0.72 cap, violet glow), alpha
`base*(1-mask) + mask*(0.25 + totalDisp*4) + ring*intensity`, depth pass-through, A = ACES display RGBA.

ADD
  3. Secondary bow with Alexander's dark band — a prism ring is a rainbow and a rainbow comes in two: a fainter second ring at 1.24 R
     with the colour order reversed, and the sky between the bows is darker than the sky outside them. The band darkens the photo
     between the rings (`1 - 0.22 * mix(0.4, 1, intensity) * band`), so the aura takes light from the scene instead of only adding it.
     (domain-native: rainbow optics; no §12.2 claim)
  4. Sundogs on the ring — at the two horizontal points of the ring the bright parhelia of an ice halo: a white core on the ring with
     a tail running outward that goes red (inner edge, toward the source) to blue-white (far end), elongated along the horizon. They
     follow the Radius slider because they sit on `currentRadius`. (domain-native: halo optics; no §12.2 claim)
FORBID: a second dispersion/Cauchy tap, ghosts, thin-film, springs, more ripple rings, a new palette for the existing ring.
A PACKING: ACES display RGBA (unchanged); C unread.

RESCUES
  R1 aspect skew of `prismDisplace` (P1), same fix as chronos. THE DEFAULT PICTURE CHANGES on wide frames (the interior channel scramble
     is rebuilt on circles instead of ellipses: expect a large % of the disc to move, little change in meanL).
  R2 texel centre (P3).

§12.1 interrogation
1. Deepen the kernel: the aura is "ring + prism disc"; the next-better ring is the real two-bow rainbow geometry.
2. Physics one step further: a bright source with a spectral ring also has a second ring with reversed order, the dark band between, and
   (halo version) flanking parhelia.
3. Promote an intermediate: `dist`, `currentRadius` and `ring` already exist and parametrise both new features; `mask`/`ring` keep the
   disc and ring untouched.
5. Device artifacts (atmospheric optics): second bow, Alexander's band, sundogs: pick the two that are visible at defaults.
6. History: none used; none added.

Formula admission: both consume existing quantities (`dist`, `currentRadius`, `intensity`, `ringHue`). No saturated §12.2 row.

## Batch de-duplication note
Fork C ideas: meniscus (D surface tension), dwell (C), rainbow bow + band, sundogs. No §12.2 row appears on both files. No row is
saturated. The shared `prismDisplace` rescue is a rescue, not an idea.

## Addendum (found while verifying R1 on chronos; WGSL for R1/R2/R3 and ideas 3/4 had been written, R4 came after)
- P4 dead channel (chronos, HEAD defect, made worse by R1). The frozen taps read `C.rgb` at the prism-displaced position whatever
  the tap's own coverage; outside the stroke C is empty (rgb 0), so that channel drops to black. Static scene, stroke at default
  params, share of pixels with a dead R or B channel (live > 0.15): HEAD 20.2 % (a in [0.2,0.5)), 24.9 % ([0.5,0.9)), 0 % ([0.9,..));
  with only R1 applied 68.2 % / 33.1 %, because a tangential offset on a horizontal stroke leaves the stroke band. 
  R4 (rescue, listed apart from ideas): each frozen tap falls back to the live tap in proportion to its own coverage
  (`mix(live, frozen, smoothstep(0,1,a_tap))`). After: 0.2 % / 0.0 % / 0.0 %. THE DEFAULT PICTURE CHANGES (no more black-channel
  blue/green pockets in the tail).
- Meniscus amplitude: first coefficient 0.0105 moved 1.8 % / 1.0 % of pixels, raised to 0.024 (final: 2.4 % / 1.5 %).
