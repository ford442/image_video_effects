# BRIEFS — fork B (sonnet/batch-61): magnetic-chroma, crystalline-shatter

Written before any WGSL edit. HEAD slider sweeps (min→max, % px > 2/255, 384x224): magnetic 46.6 / 63.4 / 65.4 / 5.1;
shatter 99.8 / 92.7 / 45.0 / 53.7. All eight live; no NaN in the sweeps.

## magnetic-chroma

SHADER: magnetic-chroma
IDENTITY: the photo split into R/G/B by a magnet that sits under the pointer (smear along an N/S dipole, compass hue, iron filings).
KEEP VERBATIM: params field_strength / radius / chromatic / falloff and their roles; whole-frame channel offsets; per-channel
  RK2 smear with Lorentz gyration; compass hue; N/S pole pair + slow axis turn; iron filings; neon + bloom; alpha; depth;
  A packing = raw field record (fieldStrength, influence, chromaticSep, alpha), C not read.
ADD:
  6. dipole flux lines — the exact field lines of the same N/S pair, drawn as iso-contours of the point-charge stream function
     ψ = cos α_N − cos α_S, with flux pulses running N → S and an R/B fringe that rides Chromatic.
  7. colour-purity error — a magnet held to a colour screen mis-lands the three beams: channels rotate (and the straddled
     phosphor loses a little light) in bands that follow |B| of the file's own field. Amount rides Chromatic, deflection rides |B|·strength.
FORBID: ferrofluid, springs, click rings, cosine palettes.
A PACKING: unchanged (raw field record).

Interrogation (§12.1)
  1 deepen the kernel: the 4-step RK2 smear approximates the field lines; the stream function gives them exactly.
  2 physics one step further: B deflects moving charge; on a colour screen that reads as purity blotches around the magnet.
  3 promote an intermediate: pole positions and |fHere| (computed for the compass, only its angle was used).
  6 history: C is not read and stays unread.
Formula admission: no §12.2 row claimed; both are domain-native and consume quantities the file already has. Delete either:
  still Magnetic Chroma. Keep either alone: not this effect (no smear) → additive.

## crystalline-shatter

SHADER: crystalline-shatter
IDENTITY: the photo broken into Voronoi crystal shards, each refracting and fringing on its own, with glowing cracks; the pointer shatters harder.
KEEP VERBATIM: params cell_scale / refraction / chromatic_aberration / edge_glow and roles; 5x5 Voronoi; ribs; Cauchy split;
  facet Fresnel + flash; crack lines; light-piping halo; 3x3 hairline branches; iridescent tint; pointer proximity zone;
  bass → cell scale and refraction; alpha rule; A packing = ACES display RGBA.
ADD:
  6. chamfered shard edges — each crack wall gets a narrow ground bevel: it mirrors the shard interior (reflection off the side
     face) and is lit / shadowed by the existing sweeping key light through the wall's own normal.
  7. impact star at the pointer — Hertzian impact fracture inside the existing proximity zone: jittered radial cracks, straight
     chord rings between neighbouring radials, and each web segment shifting the photo by its own offset (Refraction).
FORBID: ripple shockwaves, springs, thin-film rainbow as the look, particle glass dust.
A PACKING: unchanged.

Interrogation (§12.1)
  1 deepen the kernel: Voronoi gives d2−d1 only; keeping the second site gives the wall normal and true wall distance.
  2 physics one step further: broken glass has bevelled side faces that catch light, and an impact point has radial + concentric cracks.
  3 promote an intermediate: the second-nearest site (found, then discarded), `lightL`, `mouseDist`.
  6 history: C is not read and stays unread.
Formula admission: no §12.2 row claimed (domain-native). Both consume the Voronoi, key light and pointer the file already owns.

Rescues planned (depth output only, default colour unchanged):
  - `textureLoad(readDepthTexture, coord)` reads a canvas-sized texture with working-size coords (resources.ts: depthRead is
    [fullW, fullH], writeTexture is [sw, sh]): at render scale < 1 it picks the top-left crop. Sample at uv instead.
  - groove sign: depth is 0 = near, so a crack groove must ADD depth; HEAD subtracts (cracks come out nearer than the facets).
