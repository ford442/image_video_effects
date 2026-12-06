# BRIEFS fork D (opus/batch-41)

## Frame graphs (written before any WGSL edit)
### hybrid-sdf-plasma
- Writes: writeTexture = display RGBA (rgb = posterized photo x key-plate ink, <= 1; alpha = ink coverage);
  writeDepthTexture = (ink_alpha,0,0,ink_alpha) (HEAD fact, kept). NO dataTextureA store, NO dataTextureC read,
  no state texels, no B. Reads: readTexture (9 Sobel taps at uvK + 1 at uv). No chain: `grep -rn hybrid-sdf-plasma shader_definitions` = own JSON only, no nextShader/multipass.
- ACES: NO. Every term is a mix/multiply of clamp(posterize,0,1) by factors <= 1 (ink 0.02, dot x0.7, vignette <= 1); the
  output is a print simulation, display-referred, max 1 = paper white. aces(1.0) ~= 0.80 would grey the paper and
  compress the posterize bands, i.e. change identity for no HDR benefit. New ideas keep output <= 1 (multiplicative darkening only).
### ink-dispersion-guided
- Writes: writeTexture = display RGBA (clamp 0..1 ink colour, alpha = ink coverage); dataTextureA = identical copy
  (nobody reads C: no dataTextureC load in file; harmless, kept); writeDepthTexture = (ink_alpha,0,0,ink_alpha). Reads:
  readTexture (guided window up to 9x9 + 9 Sobel + 1), readDepthTexture (window + 2). No state texels. No chain (grep: own JSON only).
- ACES: NO (final clamp(...,0,1), display-referred print). A packing unchanged.

## Checklist findings on HEAD
- hybrid: none new (posterize + reversed smoothstep already rescued 2026-11-22). Params are named for a dead plasma
  design (plasma_detail = dot size etc.) - naming only, not touched. No audio read.
- ink-dispersion: (R1) `smoothstep(0.8, 0.2, d*0.5)` reversed edges = undefined in WGSL (same bug hybrid rescued
  2026-11-22); rescue with 1 - smoothstep(0.2,0.8,.). Only active when pointer present.
  (R2) posterize floor(c*L)/L never reaches white (identical to hybrid's rescued bug) - OPEN CALL, not applied: it
  brightens the whole default picture; reported instead. Sliders are shared (x: dotSize+radius, y: edge+epsilon,
  z: levels+depthInfluence, w: density+mouseInfluence) - HEAD design, kept. Idea 3 comment says depth 1=near; app is 0=near (comment-only open call).
  No audio read.

## Idea Cards
SHADER: hybrid-sdf-plasma
IDENTITY: posterized photo printed with a 45-degree black key-plate halftone + Sobel ink outlines, misregistered.
KEEP VERBATIM: all 5 header Ideas, posterize rescue, 4 param roles, display packing.
ADD:
 6. Press slur (dot doubling in the paper-feed direction): the dot distance metric is compressed along the feed
    axis (screen-space y) so dots smear into short ovals, like a press with drum/blanket slip. Audio: bass adds slip
    (bounded 0..+0.25), i.e. the press shakes with the kick. (tactic 5, device artifact)
 7. Mechanical ghosting: the key plate starves ink one "drum repeat" below heavy solids - a faint lighter/darker
    echo of the key luma shifted down the sheet (one extra tap). Audio: mid deepens the ghost (bounded). (tactic 2/5)
FORBID: glow, plasma, palettes, ACES, spring cursor, ripples.
A PACKING: display RGBA (alpha = ink coverage); no A/C.
Formula rows: none (domain-native).

SHADER: ink-dispersion-guided
IDENTITY: depth-guided filtered image rendered as an edge-tangent ink halftone with silhouette contours.
KEEP VERBATIM: guided filter, 4 header Ideas, shared param roles, A packing.
ADD:
 5. Coffee-ring wet dots: where Idea 2 makes dots wet/blotted (low `sharp`, promoted intermediate), evaporation
    carries pigment to the rim: rim band darker than core. Audio: bass swells the wet spread (feather x <= 1.5).
 6. Capillary wick of ink lines into paper fibre: just below the edge threshold, the Sobel magnitude (promoted)
    becomes a soft fibrous grey bleed beside each ink line, broken by a static fibre hash. Audio: treble extends the
    reach (lower threshold, bounded).
FORBID: ACES, palettes, cursor springs, ripples overlay (ripples already feed guide).
A PACKING: display RGBA (ink colour, ink coverage) in writeTexture and A (unchanged).
Formula rows: none.

## §12.1 interrogation (both)
T1 kernel: halftone dot metric -> anisotropic metric (slur) / wet-dot profile (coffee ring).
T2 physics: ink on a press slips (slur), starves (ghosting); wet ink migrates to the rim and wicks along fibres.
T3 promote: hybrid key luma lumK -> ghost source; ink-disp `sharp`, `edge` -> wet rim, wick.
T6 history: neither file reads C; no history idea (would need a new read, not justified).
Audio: plasmaBuffer[0].xyz only, bounded multipliers on idea strengths, no time*audio phase.
