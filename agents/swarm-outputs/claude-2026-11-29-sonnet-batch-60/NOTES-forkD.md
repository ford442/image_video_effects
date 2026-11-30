# NOTES — fork D (crystal-illuminator, crystal-refraction)

SwiftShader only (768x448, t = 4, JSON defaults, audio .3/.2/.1 unless said). No real-GPU visual QA.
"px" = % pixels differing > 2/255 in rgb. Scratch: `<scratch>/d/`. Saved `params` untouched.

## crystal-illuminator
Kept verbatim: Voronoi sites/drift and 3x3 search, facet normal + roughness, arris bevel, Snell refraction + slab,
bounce sample, lamp diffuse/spec/attenuation, Beer-Lambert alpha, per-facet click front, four param roles, ACES,
A = display RGBA (C unread).
Added
- Idea 5, pavilion star seen through the crown: 5-7 mains per facet meeting at a culet, looked up along the refracted
  ray; each main shifts TIR, shade and bounce part-way (0.4 x interior weight, ramped over ~2 px at junctions) from the
  whole-cell value; faint junction cuts + lamp glint, weighted to the facet interior and lamp side. Alone 39.4 % px.
- Idea 6, Cauchy dispersion (§12.2F): R/G/B image taps at offsets scaled by n(lambda) (1.5x exaggerated) and a per
  channel critical angle (2.5x); facets/triangles that trap only some wavelengths add that colour. Alone 28.2 % px.
Idea 2 (header): HEAD's whole-cell TIR (same `pav_h` normal, same +-0.05 window) is the base again; only the
per-channel critical angle and the main's partial share differ.
Review round: v1 read as confetti (93.7 % px, photo broken up, hard triangle edges). Per-main lean and parallax
offset roughly halved, TIR blended instead of switched, edges ramped, interior/lamp weighting added.
Rescue: none (sweeps, t = 300, held, ripples: clean at HEAD).
Default: 53.7 % px > 2/255, only 16.7 % > 8/255 (mean abs .0195), meanL .307 -> .311, meanA .372 unchanged.
t=9 / ior=1: 48.8 %, .374 -> .378. All sliders at 1 with loud audio: 49.9 %, .406 -> .411. Photo features (sun,
horizon, swatches, stripes) read about as on HEAD; star visible on inspection, faint by design.
Sliders new (384x224, min->max): 98.9 / 99.7 / 94.5 / 85.1 % (HEAD 97.9 / 99.6 / 93.0 / 82.5). NaN 0 (incl. t=300).
Cost: load 9-12, 384, 6 runs: new / HEAD-copy paired median 1.00-1.34 (middle ~1.1), median-ms ratio ~1.14.

## crystal-refraction
Kept verbatim: wedge facets from Facet Count, radial displacement/falloff, linear R/G/B dispersion, table, facet-centre
highlight, fire + spill, click strike, girdle, alpha function, ACES x0.8, four param roles, A = display RGBA.
Rescue (proof on HEAD): thickness 0 -> 1 moved 0.0 % rgb px (22.8 % alpha only); the present blit writes alpha 1.0, so
the slider was invisible. The file's own absorption vector now tints the transmitted image over
0.8*(thickness - 0.1)*(1 + r), faded out at the girdle; zero at slider 0. Now 28.6 % px 0 -> 1.
**Default look changes:** mean luminance inside the stone .368 -> .321 (-13 %; the rescue is nearly all of it, ideas
alone .364), slight yellow-green body colour.
Added
- Idea 6, brilliant crown cut: straight-edged star facets at the wedge joins, kite on the axis, upper-girdle halves;
  per-facet displacement direction/slope, slow key-light shade, fine meet edges. Alone 21.7 % of frame.
- Idea 7, pavilion arrows: one dark shaft + spear head per main facet, dimmed away by the click strike. Alone 4.3 % of
  frame (about 15 % of the stone), max delta .127 - deliberately tonal.
With the additions switched off the file renders identical to HEAD (0.0 % px).
Review history: v1 meet edges were polar-space curves (read as flower petals) and the arrows flat clip-art triangles;
replaced by straight Cartesian facet lines and soft spear heads.
Checked 3 and 13 facets, held pointer off-centre, click at age .25, loud audio, t = 300: NaN 0.
Default (whole frame): 28.3 % px, meanL .368 -> .354, alpha unchanged.
Sliders new: 19.2 / 28.0 / 18.5 / 28.6 % (HEAD 13.0 / 20.2 / 18.3 / 0.0).
Cost: new / HEAD-copy control at 384: paired median .94-1.30, median-ms ratio 1.02-1.15 -> ~1.1.
JSON: `x-meta.upgrade.params` added (was missing).

## Formula rows used
§12.2F Cauchy dispersion (illuminator only). Others domain-native.

## Open calls
- Illuminator star is now faint at defaults; raise `star_w` 0.4 if it should read at a glance.
- Refraction stone is darker by default because Crystal Thickness 0.5 now absorbs.
- Not changed: illuminator Voronoi cells are not aspect-corrected (stretched on wide frames); refraction outside the
  stone is still ACES(0.8x) of the photo with alpha 0 (HEAD behaviour).

## Gates
precommit 2/2, naga-wasm 2/2, dead sliders 0 new (1+1 defs scanned), extraBuffer audit 0 new.
JSON: description sentence appended on both.
