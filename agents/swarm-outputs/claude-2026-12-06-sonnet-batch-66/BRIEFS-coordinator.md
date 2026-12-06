# BRIEFS — coordinator (impasto-swirl; written before any WGSL edit)

Image-input, pointer-led (the brush is live at the pointer with no click), 3rd pass. Header ideas (KEEP VERBATIM): knife ridge from
stored thickness; lip bead at the brush edge.

SHADER: impasto-swirl
IDENTITY: wet oil paint the pointer stirs into a swirl: history under the brush is rotated around the knife, paint thickens under it,
the stroke dries back to the photo, the stored thickness catches a ridge, and the brush lip beads.
KEEP VERBATIM: brushMask smoothstep(brushSize, brushSize*0.5, aspect-corrected dist); brushSize `x*0.1+0.01`, smudge `y`, drySpeed
`z*0.1+0.001`, paintLoad `w` (it drives thickness deposit; see RESCUE R4); the `rotUV` history-swirl sampling structure and its
`smudge*2` gain; the first-frame init (`C.a == 0` -> photo, thickness 0.5); dry reversion `mix(history, photo, drySpeed)` and thickness
relaxation to 0.7 at `drySpeed*0.1`; lip bead (`lip*paintLoad*0.45`); knife ridge (4 exact C.a taps, slope clamp +-0.4, x1.4 / +0.35
highlight); thickness grade (saturation 0.85..1.15, value 1.1..0.9); paint alpha model (thickness^2, wet factor, edge thinning,
canvas pooling); specular; depth relief `d - thickness*0.06`; ACES on the display write only.

ADD (new, native to oil paint on a canvas)
  1. Linen weave through thin paint — the ground a painter works on is a woven canvas. The weave (plain over-under, thread pitch scaled
     with the frame height, so it looks the same at any resolution) shows through thin paint and is buried by thick paint:
     visibility `1 - smoothstep(0.55, 0.95, thickness)`, amplitude set by the **Canvas Texture** slider (the slider named for it; see R4).
     Default amplitude keeps the picture close to HEAD's frame 1 (a few percent of luma). Display-only, never stored.
  2. Thick paint dries last — oil skins from the surface and a thick film stays workable far longer than a thin one. The dry reversion
     rate becomes `drySpeed * mix(1.0, 0.3, smoothstep(0.6, 1.0, thickness))`: thin paint dries exactly as at HEAD, the thick core of a
     stroke lingers up to 3.3x longer, so a stroke fades from its edges inward. "Second-order the parameter" (§12.1 tactic 4): the Paint
     Dry Speed slider keeps its role and scale.
  3. (candidate, keep only if it earns its place in the toggle test) Pigment mixing in the smudge — oil paint mixes subtractively.
     The smudge mix `mix(photo, swirledHistory, smudge*mask)` goes through Kubelka–Munk (§12.9 H row, in §12.9.1, used by 0 files) with the
     clamp round-trip subtracted so a zero mix is exactly the input. Blue sky stirred into warm horizon stays a colour instead of grey.
FORBID: spring / ripple shock rings, IQ palettes, a new solver, velocity state, anything in extraBuffer, any new param.
A PACKING: A.rgb = linear paint colour, UNGRADED (no thickness grade, no weave, no ridge, no specular), A.a = thickness — what the
header always said and the code did not do (R1). ACES is applied to the display write only.

## §12.1 interrogation
1. Deepen the kernel: the kernel is "resample history around the knife, linear mix, relax to the photo". The better approximation of
   oil is a subtractive pigment mix, a ground that is a woven fabric, and a drying rate that depends on film thickness.
2. Physics one step further: first-order side effects of oil on canvas are the weave telegraphing through thin passages, pigment mixing
   that darkens and stays saturated, and slow drying of thick film.
3. Promote an intermediate: `paint_thickness` is stored and graded but never drives the ground or the drying; the canvas hash only
   drives a speckle specular and an alpha factor.
6. History: C is read exactly (colour + thickness). The change keeps that packing and makes it honest.

Formula admission (§12.4): Kubelka–Munk is in the H (artistic) table and impasto is oil paint: family match. It consumes the two
colours the smudge already mixes. Deletion test: remove it, still the same stirring effect; remove the original stirring and keep only
KM mixing: not impasto-swirl. Passes. Linen weave and thick-dries-last are domain-native; no §12.2 claim.

## RESCUES (apart from ideas; proved on HEAD with SwiftShader, 384x224, SRC=img, defaults 0.5,0.8,0.1,0.2, pointer parked at 0.8,0.2)
  R1 Compounding stored grade (the big one). `stored.rgb` is the DISPLAY-graded colour (thickness saturation/value, canvas weave x1.024-1.03,
     knife-ridge shading, specular) and C is mixed straight back in (`mix(history, photo, drySpeed)` keeps 98.9 % of it each frame; the
     swirl samples it too). Every frame therefore multiplies the whole canvas by the weave's +2.7 % and by the thickness grade.
     PROOF on HEAD, same inputs, only the frame count differs: 40 frames meanL .689 stdL .152 (washed pale); 300 frames meanL .648
     stdL .196 (neon primaries, `head_f300.png`); 900 frames meanL .338 stdL .054 (flat red/green/blue/yellow, `head_f900.png`). The
     whole canvas is affected, the pointer can be anywhere. Cause isolated: HEAD with the weave multiplier removed still collapses (300
     frames meanL .312, the thickness grade compounds darker); HEAD storing the ungraded paint is stable (300 frames meanL .434, stdL
     .182, `probe_ungraded_f300.png`). Fix: store the paint before all display shading. Frame 1 is identical; the picture no longer
     drifts. THE DEFAULT PICTURE CHANGES after the first second (it stays the photo instead of washing out).
  R2 Aspect applied in one place. `brushMask` uses the aspect-corrected distance but `rotUV` rotates the raw uv offset, so on a
     wide frame the stir is a horizontal shear, not a rotation: a point 10 px from the knife at 45 degrees is pulled 27 px
     horizontally and 9 px vertically at 384x224 (equal at aspect 1; analytic, the mask footprint is a circle at both aspects so a
     footprint test cannot show it, measured: bbox 29x29 px at 384x224, 47x47 at 384x384). Fix: rotate in aspect-corrected space.
     THE SWIRL SHAPE CHANGES on wide frames (open call; one-line revert).
  R3 Texel corners: `uv = coord / resolution`; photo sampled half a texel off and bilinear-blurred. Fix: `+ 0.5`.
  R4 Lying slider: the JSON names slider 4 "Canvas Texture" (it was noise amount in the January original) but since the March version it only
     scales paint deposit, so across its range it moves ~0.7 % of pixels (the brush disc). The weave (Idea 1) makes the label true; the deposit
     role is kept so saved presets keep their stroke.

## Verify plan
Frames 40 / 300 / 900 at defaults (R1); a pointer path across the frame to build trails (ideas 2, 3); slider sweeps for all four sliders
(% pixels moved); T0 = 600; toggled-off diffs per idea (% pixels, mean abs diff); frameMs vs HEAD with a HEAD-copy control.

## AMENDMENT (after the first implementation + toggle test; the card above is left as written)
ADD 2 "thick paint dries last" was implemented and measured, then DROPPED. With the idea toggled off on a pointer path across the frame at
the JSON defaults, it moved 1.17 % of pixels by at most 0.027: below what anyone sees, because the stirred colours differ little from the
photo, so lingering longer shows little. Replaced by:

  2'. Cast shadow of raised paint (Idea 4 in the file) — thick paint stands proud of the canvas and shades the ground on its lee side.
      Two exact taps of last frame's thickness toward the light (upper left, the side the existing knife ridge is lit from), at 1/75 and
      2/75 of the frame height; a rise above a grazing margin (0.08 / 0.16) between this pixel and the tap shadows it, up to 30 % dark.
      Uses the stored thickness the file already owns (§12.1 tactic 3, promote an intermediate); a different mechanism from the ridge
      (occlusion on the ground beyond the flank, not slope shading on the flank). Toggled off at defaults: 2.27 % of pixels move, 2.24 %
      by more than 0.02, max 0.127 (the stroke outline).
Idea numbering in the WGSL continues the two unnumbered earlier ideas (lip bead, knife ridge): Idea 3 = linen weave, Idea 4 = cast shadow,
Idea 5 = Kubelka–Munk pigment mix.
