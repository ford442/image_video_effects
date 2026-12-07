# BRIEFS fork A

## gemstone-fractures (image, distortion)
Frame graph: A = ACES display RGBA (rgb shaded shard colour, a = transmission alpha 0.3..1); writeTexture = same. Depth = passthrough
of readDepth (geometry). No chain (gemstone-fractures-crystal.json is a different id/url). C = last frame's A in the slot = DISPLAY colour.
HEAD never reads C.
Checklist: ACES fed max(color,0) ok; audio plasmaBuffer[0] ok; no extraBuffer; alpha semantic; no fwidth; time terms bounded (sin). No HEAD defect found.
Idea Card:
 - Idea 11 "phosphorescent afterglow" (C read, §12.9 I chroma-preserving decay / peak-hold): diamonds and some gems phosphoresce blue after
   strong light. Bright emissive texels of last frame (lum(prev) > ~0.62: star cores, fire, feather flash, glinting silk) are held and
   decay x0.78/frame with a blue phosphor tint, combined by max() in DISPLAY space after ACES. Static texels: max(cur, 0.78*prev)=cur
   so the static frame never smears; moving glints (twinkling silk, gliding stars, spinning shards) leave a short blue tail. Gain < 1 ->
   bounded; zero-C start = no-op; slot switch: foreign picture gone in ~0.4 s (0.78^25 < 0.002).
 - Idea 12 "included crystal with tension halo": some shards carry a tiny dark prismatic crystal (garnet/zircon) whose expansion cracked
   a flat disc around it: a dark hexagonal speck in a bright discoid halo ring, lit stronger when the light is square to the disc.
§12.1: (1) subject = cut/fractured gem under a moving light; (2) what it does over time = flashes, so the history read is a light
persistence of flashes only; (3) native inclusions catalogue lacks a crystal inclusion; (6) cost: one textureLoad + a few ALU.
Formula admission: §12.9 I chroma-preserving decay (1 row). Idea 12 domain-native, no row.

## gen-brutalist-monument (generative)
Frame graph: A = PRE-ACES HDR colour (header "pre-ACES display RGBA"), a = fog-based alpha (0.18 sky .. 0.92 near); writeTexture = ACES(A).
Depth = t/150 (geometry). No chain. C = last frame's A = HDR colour, so history is combined in HDR BEFORE the ACES store (C is not
tone mapped, so no compounding); gain < 1.
Checklist: ACES input max(color,0) ok; audio plasmaBuffer[0] ok; no extraBuffer; no fwidth; time bounded (orbit angle periodic). No HEAD defect.
Idea Card:
 - Idea 10 "brass glint afterimage" (C read, peak-hold decay): the brass monolith's facet speculars and the lit bays are the only hot
   (HDR lum > 0.9) texels; last frame's hot texels are held at x0.8 with a warm film tint via max(), so as the octahedron turns and the
   camera orbits, glints leave a short gilt smear. Cold concrete/sky untouched. Bounded (0.8 < 1, max).
 - Idea 11 "ponded rain on the plaza": shallow puddles (noise mask, faded with footprint) on the floor reflect the sky/sun haze with
   Schlick Fresnel, darkening wet concrete around them.
§12.1: subject = monumental concrete in haze; time = slow orbit + rotating brass; formula admission: none (native), Fresnel Schlick inline.
