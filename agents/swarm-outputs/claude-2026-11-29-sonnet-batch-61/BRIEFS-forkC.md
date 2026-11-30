# BRIEFS — sonnet/batch-61 fork C (written before WGSL edits)

## SHADER: hyperbolic-dreamweaver-julia

IDENTITY: a 4D quaternion Julia body raymarched in the middle of a Poincaré-disk view of the photo, with horocycle fog toward the rim.

KEEP VERBATIM: 4 params and roles (zoom → set scale, morph_speed → Julia constant motion, color_cycles → hue speed, detail → step-hue divisor); 12-iteration quaternion DE; 48-step march, hit < 0.001, far 10; hyperbolicTranslate drift; hyperboloid-perspective rays; held-mouse orbit / auto rotation; photo albedo on hit; Snell + Cauchy refraction; horocycle fog; disk mask and alpha law; A = ACES display RGBA.

HEAD DEFECTS (rescues):
- R1 framing: per-pixel ray origin (1.5·p) AND diverging directions (p·hypScale) spread the camera ≈4·p at the set's depth, with no aspect correction, so the body is a speck. All four sliders move only 0.1–1.9 % of pixels (sweep, min/max vs default). Fix: scale the lateral camera spread and aspect-correct it. Disk, fog and photo background unchanged.
- R2 audio phase jump: `sin(time * 0.3 * (1 + bass*0.3))` multiplies absolute time by audio, so at t=100 a bass step of 0.05 teleports the drift. Fix: bass scales the drift amplitude. Silent picture identical.
- Cost guard (no look change): bounding-sphere reject / far exit so rays that cannot reach the set stop early.

MECHANISM INTERROGATION:
- tactic 1 (deepen the kernel): the escape iteration only returns a distance; the orbit itself carries structure it never shows.
- tactic 2 (physics/geometry one step further): the "dreamweaver" body has two natural thread directions in q-space (two hyperplanes) → warp and weft.
- tactic 3 (promote an intermediate): the march computes the distance at every step and discards it on a miss; the closest approach is a free halo.
- tactic 6 (history): C is never read; no history idea.

ADD:
5. Warp-and-weft orbit-trap threads (§12.2E Orbit trap): at the hit point, trap the quaternion orbit against the q.x and q.y hyperplanes; two thread families in two phases of the existing step palette, woven over the photo-albedo surface.
6. Closest-approach dream halo (domain-native, §12.1 tactic 3): rays that graze the set keep their minimum DE and glow in the existing palette, fading into the horocycle fog; also raises alpha where it glows.

FORMULA ADMISSION: Orbit trap — family E, consumes the file's own iteration, deleting it leaves the same effect, alone it is not a picture → additive. Halo consumes the march's own distances.

FORBID: geodesic/kaleidoscope overlays that replace the photo disk, springs, ripples, new params.

A PACKING: ACES display RGBA (unchanged; C not read).

## SHADER: volumetric-depth-zoom

IDENTITY: the photo seen as five depth slices zooming about the pointer, a swept focal plane picking which slice reads, with a relief-lit rim, fog and faint clock rings.

KEEP VERBATIM: 4 params (fg_speed → focal sweep + near-slice drift, bg_speed → far drift, parallax_str, fog_density); 5 slices, zoom 1+4·d, ping-pong wrap; DOF weight × density; slice drift; focal sheet; iso-depth contour; rim glint; fog colour; advanced alpha; clock rings + click fronts at their current amplitude; ACES on writeTexture only.

HEAD DEFECTS (rescues):
- R1 relief stripes: normal taps use `gid/res` (texel boundaries) with the nearest sampler, so offsets round differently per row/column → full-frame vertical and horizontal lighting stripes (visible in a diffuse-only render). Fix: integer `textureLoad` neighbours.
- R2 ring strobe: ring phase is `time * (5 + treble*7)` and hue phase `time * (0.8 + mids)`; at t=100 a treble step 0.20 → 0.22 moves 97 % of pixels. Fix: audio offsets the phase instead of multiplying time. Silent picture identical.

MECHANISM INTERROGATION:
- tactic 1: "DOF" only reweights slices; an out-of-focus slice is as sharp and registered as an in-focus one.
- tactic 2: a real fast lens shows colour fringes off the focal plane (longitudinal CA: one side magenta, the other green) and breathes (magnification changes) during a rack focus.
- tactic 3: `|depth − focal|` per slice is computed for the weight and the contour; its sign is thrown away.
- tactic 6: no history read; none added.

ADD (2):
5. Longitudinal chromatic aberration + defocus split (domain-native lens artifact): one extra tap per slice, radially offset by the SIGNED focus gap; R takes the offset tap, B its mirror, G softens. Zero offset on the focal plane.
6. Second lens idea, chosen by look test between: (a) focus breathing with the focal sweep, (b) bokeh highlight weighting of defocused slices. Chosen one recorded in NOTES.

FORMULA ADMISSION: none from §12.2 (both domain-native); both consume the existing focal sweep and slice samples.

FORBID: new overlays, removing or re-tuning the rings (user call), A/B writes, new params.

A PACKING: display RGBA on writeTexture only (A not written, C not read; unchanged).
