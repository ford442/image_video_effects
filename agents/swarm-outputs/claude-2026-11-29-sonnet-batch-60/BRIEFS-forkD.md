# BRIEFS — fork D (crystal-illuminator, crystal-refraction). Written before any WGSL edit.

## HEAD check (384x224, SwiftShader)
- illuminator sliders 0->1, % px: size 97.9, ior 99.6, light 93.0, purity 82.5. All live. NaN 0 (incl. t=300, held, extremes).
- refraction sliders 0->1: facets 13.0, dispersion 20.2, strength 18.3, **thickness 0.0 % rgb** (alpha only, 22.8 %).
  The present blit returns alpha 1.0 on an opaque canvas, so Crystal Thickness does nothing on screen -> rescue.

---

## SHADER: crystal-illuminator
IDENTITY: the photo seen through a field of cut-glass Voronoi facets lit by the cursor lamp.
KEEP VERBATIM: Voronoi sites + drift, 3x3 search, facet normal / roughness mix, arris bevel, Snell refraction + slab,
TIR with critical angle set by ior, bounce sample + pavilion glint, lamp diffuse/spec/attenuation, Beer-Lambert alpha,
per-facet click front, four param roles, ACES, A = display RGBA (C unread).
MECHANISM INTERROGATION
- t1 (deepen the kernel): refraction uses one ior for all wavelengths; the next-better version is n(lambda).
- t2 (physics one step further): a gem's TIR happens on a *pavilion* of several flat facets meeting at a culet, and
  you see their junctions through the crown, shifted by the refraction of the face you look through. Dispersion at the
  critical angle is what throws "fire".
- t3 (promote an intermediate): `in_ray` (the refracted ray) is computed and only used for the image offset - it also
  says where on the pavilion this pixel looks. `ior` / `cos_crit` are scalar; per channel they give coloured thresholds.
- t6 (history): C unread; stays unread.
ADD (2):
  5. Pavilion star seen through the crown - under every facet cell sit 5-7 flat pavilion mains meeting at a culet; the
     refracted ray picks the main it lands on, so TIR / bright-dark is decided per pavilion triangle (not per whole cell)
     and the junction lines parallax against the crown seams. Native: this is what looking into a cut stone shows.
  6. Cauchy dispersion (§12.2F) - n(lambda) = A + B/lambda^2 at 650/550/450 nm, spread widening from quartz to diamond:
     R/G/B image rays separate, and each channel has its own critical angle, so pavilion triangles near threshold flash
     one spectral colour.
FORMULA ADMISSION: Cauchy - family F, consumes the existing ior / in_ray / cos_crit; no state or param; deletion test
passes both ways. Pavilion star - domain-native, consumes in_ray and the existing cell id.
FORBID: rainbow rings, thin-film restyle, springs, new params, aspect re-gridding of the Voronoi (changes every cell).
A PACKING: unchanged - ACES display RGBA.

---

## SHADER: crystal-refraction
IDENTITY: one round cut stone under the cursor, a lens of angular facets around a flat table over the photo.
KEEP VERBATIM: wedge facets from Facet Count, radial displacement and strength falloff, linear R/G/B dispersion,
table window, facet-centre highlight, fire flashes + spill, click strike, frosted girdle, alpha function, ACES x0.8,
four param roles, A = display RGBA.
MECHANISM INTERROGATION
- t1: the crown is approximated by one ring of wedges; a brilliant crown is star + kite + upper-girdle facets.
- t2: a well-cut stone seen face-up shows dark "arrows" (the pavilion mains obstructed by the viewer's head).
- t3: `calculateAdvancedAlpha` computes a spectral Beer-Lambert absorption and averages it into alpha only.
- t6: C unread; stays unread.
RESCUE: Crystal Thickness is invisible in the app (alpha only). Apply the file's own absorption coefficients to the
transmitted image over `pathLength * (thickness - min)`: zero at slider 0, body colour grows with thickness.
Default picture changes slightly (state %).
ADD (2):
  6. Brilliant crown cut - each wedge becomes a kite (bezel) facet with star facets inboard at the wedge joins and a
     pair of upper-girdle half facets outboard; each has its own slope (displacement) and shade, meet edges glint.
  7. Pavilion arrows - one dark arrow per main facet, shaft under the table, head under the kite, dimmed by the click
     strike (a lit pavilion fills the arrow in).
FORMULA ADMISSION: no §12.2 row claimed (both domain-native). Delete both -> HEAD stone; keep only them -> no lens, not
this effect -> additive.
FORBID: clock-ring overlays, second stone, springs, new params.
A PACKING: unchanged - ACES display RGBA.
