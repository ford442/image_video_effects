# BRIEFS — fork A (opus/batch-41)

## Multipass / feedback graphs (recorded before any WGSL edit)
Neither id is in a nextShader chain / JSON multipass (grep shader_definitions: only mentions are chunk-provenance
strings in sim-slime-mold-growth-em.json / sim-volumetric-fake-em.json "chunks" lists — not chains). Single pass, A only, B unused.

### mouse-electromagnetic-aurora
- writeTexture: ACES display rgb, alpha = clamp(totalB*0.5+0.5) (magnetic flux, 0.5 = none). Every texel incl. (0,0)/(1,0).
- A: same display RGBA except texel (0,0) = (mouse.xy, time, 1), texel (1,0) = (smoothed mouseVel.xy, 0, 1).
- C reads: exactly two exact textureLoads at (0,0) and (1,0), all four channels (xy prev mouse, z prev time, w validity flag;
  xy smoothed velocity, w validity). No colour read of C anywhere -> no ACES compounding. Packing unchanged by this batch.
- Depth: passthrough (sampled at uv, non-filtering).
### block-distort-em
- writeTexture: ACES display rgb, alpha = source alpha mixed with push/field coverage. All texels.
- A: display RGBA except (0,0) = (mouse.xy, fract(time), 0.7371 tag), (1,0) = (sVel.xy, 0, 0.7371).
- C reads: exact textureLoads at (0,0)/(1,0) only (cursor track). Packing unchanged by this batch.
- Depth: textureLoad passthrough at working-size coord (pre-existing; canvas-size crop issue at scale<1 — not touched).
- ACES: both are HDR (glows/additions >1) so display ACES stays; fed max(.,0). No new reads of C.

## Audio: neither reads plasmaBuffer nor extraBuffer audio. Wire plasmaBuffer[0].xyz into new ideas only (bounded, no time*audio).

## Rescue (both files): atan2 seam in fieldColor
`atan2(d.y,d.x)*0.159+0.5` wraps 0<->1 at angle ±pi: a hard cyan|gold line along the ray pointing -x from the cursor
(field is radial). Fix: t = 0.5+0.5*sin(angle) — continuous, equals HEAD's 0.5 at angle 0, same sense (up-angle -> gold).

---
SHADER: mouse-electromagnetic-aurora
IDENTITY: pointer is a charge; LIC field lines, E-warped photo, B hue spin, aurora curtains from motion-induced B.
KEEP VERBATIM: LIC, curtains, anchored counter-charges, E×B shear, equipotentials, params, A packing.
ADD:
  6. Oxygen-red crown — the curtain is coloured by its height like a real aurora: 557.7 nm green at the lower border where
     B is strongest, 630 nm red crown on the upper probes, thin N2 pink hem at the base. Bass = substorm: curtain probes
     reach higher (step 0.045*(1+0.6*bass)) and brighten (bounded). Native: deepens the existing curtain sampler.
  7. e/m dispersion fringes — the E-field UV displacement is applied per channel with different "charge/mass" gain
     (R 1.0+k, B 1.0-k), so edges warped by the charge separate into red/blue fringes along E. Treble widens k
     (k = 0.18 + 0.12*treble). Native: extends the existing E displacement. Visible at defaults with a parked cursor.
RESCUES: atan2 seam (above).
FORBID: ripple rings, springs, palettes.
A PACKING: ACES display RGBA; (0,0)/(1,0) pointer state, unchanged.
§12.1: tactic 1 (deepen existing mechanism: curtain + displacement), 2 (physical: auroral emission lines, e/m), 3 (audio as
energy input), 6 (cost: 2 extra texture samples, no extra field loops). Formula rows: none from §12.2.

SHADER: block-distort-em
IDENTITY: grid blocks pushed by the cursor, hinged/twisted by E/B, RGB split, field speckle.
KEEP VERBATIM: push + row stagger, hinge shear, magnetic rotation, facet shading, R1 track, params, A packing.
ADD:
  5. Luma-charged blocks (Coulomb sort) — each block takes a charge from the image luminance at its centre (1 sample);
     bright blocks are attracted along -E toward the cursor charge, dark blocks repelled, so the grid sorts by tone near
     the charge. Mid audio scales the induced charge (1+0.8*mid, bounded). Native: blocks become charged bodies in the
     field the shader already computes.
  6. Lifted-block drop shadow — a pushed block is lifted off the page: its far gap (opposite the push direction side of
     each cell) darkens as a soft shadow whose length = lift; bass kicks the lift (0.6+0.6*bass bounded).
RESCUES: atan2 seam (above).
FORBID: ripple rings, new palettes, springs.
A PACKING: ACES display RGBA; (0,0)/(1,0) cursor track, unchanged.
§12.1: tactics 1,2 (physical: charged bodies, occlusion), 3 (audio), 6 (cost +1 sample). No §12.2 rows.
