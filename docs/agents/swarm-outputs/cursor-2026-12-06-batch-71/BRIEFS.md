# Idea Cards — cursor/batch-71 (2026-12-06)

Cards written after the HEAD SwiftShader renders and before the WGSL edits. Every file already had named ideas: those stay. This pass adds two artifacts of the thing the shader already is. No shared spring, shockwave, or palette. No saturated row (Cauchy, Beer–Lambert, Fresnel, orbit trap, thin-film, step AO, curvature, domain twist). `npm run upgrades:idea-usage` on 2026-12-06: those rows are at 30–91 files. Nothing added here names one.

HEAD renders: `SRC=img`, JSON defaults, audio 0, pointer 0.5,0.5 up. Size 160 (bytes-per-row 2560). `nan=0` on all four. The minirender history ring is 1 layer, so temporal echoes do not run there; that limit is called out on that card.

---

### vortex-pass1

```
SHADER: vortex-pass1
IDENTITY: pass 1 of the vortex pair — four Biot-Savart cores, a pairing jet, vorticity confinement, turbulence, and a viscous memory of velocity. The picture pass 2 warps is this field, not the photo copy.
KEEP VERBATIM: four cores and their spin signs; Lamb-Oseen / Biot-Savart speed and the 0.1 inflow; confinement epsilon; pairing jet of cores 0 and 1; pointer fifth core and its pairing jet; self-advected memory (C.a > 1.5, mix 0.42, back-trace 0.04); A = (vx, vy, vorticity, velMag+2).
HEAD: display is the source photo (meanL 0.408, stdL 0.176, meanA 1, frameMs 220). A velocity viz (vx, vy, vorticity as RGB) is a smooth two-lobe field, meanL 0.591, stdL 0.084, frameMs 92. Not blank.
MECHANISM INTERROGATION:
  tactic 2: a counter-rotating pair's mutual-induction jet is the Crow instability. A tank also has walls; these cores ignore the frame.
  tactic 3: pairSep, pairN, and pairFall are computed for one uniform jet and then discarded.
  tactic 6: C.xy is the upstream velocity. C.z (vorticity) stays the analytic field. Do not retune the 0.42 mix.
RESCUES (not ideas):
  - Rotation Speed and bass multiplied the orbit clock, the turbulence scroll, and the core pulse. Default rotation 0.5 and silence keep time * 0.85, time * 0.1, and time * 0.05. The slider and bass offset phase or gain. A nudge at long uptime no longer jumps the cores.
  - writeTexture was an unmapped copy of the photo. ACES is applied to that photo only. The stored field is not tone-mapped.
ADD:
  1. Crow kink — along the existing join, the jet swims with pairN on one half and against it on the other, plus a strain along the join (Crow 1970). Amplitude rides Vortex Strength. The clock is the default orbit rate.
  2. Wall-image cores — each of the four cores is mirrored across its nearest frame edge with opposite spin, so the wall-normal velocity cancels and a jet runs along the boundary. The pointer core is not mirrored.
FORBID: a new solver, storing display colour in A, a spring, tone-mapping vx/vy/vorticity, retuning the 0.42 memory mix
A PACKING: raw (vx, vy, vorticity, velMag+2). Unchanged. ACES only on writeTexture.
```

### alucinate

```
SHADER: alucinate
IDENTITY: the photo remixed through domain-warped FBM, a five-fold kaleidoscope, a conformal map, and a Gray-Scott-like pattern, with chromatic taps and a rainbow overlay.
KEEP VERBATIM: intensity / speed / scale / detail roles; domain warp; IFS fold count and orbit-trap vein; conformal dilation hue; Gray-Scott feed/kill time wobble; chromatic taps and Turing lenslets; reaction-front glow through C.w; fitted acesDisplay; A = (a, b, |grad a|, front).
HEAD: 160², 12 frames, tEnd 2. Pastel marbled warp of the test photo, two discs still readable. meanL 0.629, stdL 0.112, meanA 0.841, frameMs 126. Not blank. Orbit trap and fold count are already in the header (saturated rows) and stay as they are.
MECHANISM INTERROGATION:
  tactic 2: a Turing pattern's wavelength follows local concentration. The inhibitor left behind a front stains; the front itself stays bright.
  tactic 3: patternB is computed and only tints. The lattice pitch is the constant 12.
  tactic 6: C.w is the front. The stain must not cover that glow.
RESCUES (not ideas):
  - Speed multiplied the warp clock and the IFS clock. Default 0.5 keeps time * 0.65 and time * 0.2 on the half-rate clock. The slider offsets phase.
ADD:
  1. Reaction pitch follows the photograph — lattice 8 in black, 16 in white, exactly 12 at mid-grey, so the old pitch survives on a flat grey. Highlights grow finer cells.
  2. Inhibitor stain — where pattern B is high and the reaction front is not, the remix cools and dims. The front glow stays hot.
FORBID: another orbit trap, another fold-count material, a real Gray-Scott solver, a spring, tone-mapping the stored field
A PACKING: raw field (a, b, |grad a|, front). Unchanged. ACES stays on writeTexture via the existing acesDisplay.
```

### ink-dispersion-guided

```
SHADER: ink-dispersion-guided
IDENTITY: a depth-guided smooth of the photo, drawn as ink halftone dots with contour lines, a depth silhouette, coffee-ring wet dots, and a capillary wick.
KEEP VERBATIM: the four sliders' double roles (dot size/radius, edge/epsilon, depth influence/levels, ink density/mouse); guided-filter window; edge-tangent screen; guide-variance feather; perspective pitch; coffee-ring; wick; silhouette; static paper tooth; mouse vignette.
HEAD: 160², 10 frames, tEnd 2. Halftone over the test photo, dark rings on both discs, dots coarser inside the near disc. meanL 0.303, stdL 0.201, meanA 0.300, frameMs 131. Not blank. Already a strong picture; the two adds sit on the plates and the paper, and do not retune the ring or the wick.
MECHANISM INTERROGATION:
  tactic 2: a second plate never sits exactly on the key line. Thin paper shows the other side.
  tactic 3: ink_alpha is computed and only stored. The grid phase is zero.
  tactic 6: C is not read. Do not invent a drying buffer.
RESCUES (not ideas):
  - Display RGB was stored without ACES. ACES is applied to writeTexture and to A together (both are the display ink colour). Alpha stays coverage. Nothing reads C, so the tone map cannot compound.
ADD:
  1. Screen plate off the key — the halftone grid is shifted by a fraction of a cell. Contours, wick, and silhouette stay put, so the dots no longer register with the line.
  2. Verso show-through — the source flipped left-right ghosts through as a warm darkening, hidden where this side is already inked. Strength rides Ink Density.
FORBID: a new dot-gain law (the coffee ring owns the dot edge), Kubelka-Munk, a spring, retuning feather / pitch / wick / silhouette
A PACKING: ACES display RGBA (ink colour, ink coverage). Was linear display RGBA; C is unread.
```

### temporal-layered-time-stamps

```
SHADER: temporal-layered-time-stamps
IDENTITY: onion-skin time stamps — past frames from the history ring, spiralled about the pointer, peg-shifted, smeared, and outlined in their own hue.
KEEP VERBATIM: echo / warp / color / blend roles; per-age spiral and peg shift; inter-stamp smear; onion outlines from the clean luma ring in C (ages 1–4 only); A = (luma now, C.r, C.g, C.b); frameAt clamp to the real ring depth.
HEAD: 160², 8 frames, tEnd 2. The left panel is the source photo (meanL 0.409, stdL 0.178). meanA 0.425 because blendMix dims alpha. frameMs 76. The tool's history ring is 1 layer, so echoLayers clamps to 0 and the spiral, peg, smear, and onion do not run. That is the tool, not a blank shader. RGB matches vortex-pass1's photo within 0.001 meanL.
MECHANISM INTERROGATION:
  tactic 2: onion paper sits on a light table. A peg bar has punches, and they misregister with the sheet.
  tactic 3: peg is a UV offset and is never drawn. totalWeight is zero when the ring has one layer.
  tactic 6: A is the luma ring. Do not store the light table or the punches into it.
RESCUES (not ideas):
  - Display RGB was written without ACES. ACES is applied on writeTexture only. The luma ring stays the source luma, so the onion rescue still traces clean edges.
ADD:
  1. Light table — pale paper gains a cool backlight; onion ink blocks it. On a one-layer ring the single sheet is still on the table.
  2. Peg-bar punches — three holes along the top of each sheet, shifted by that sheet's peg. On a one-layer ring the live sheet still has its punches, so the prover shows them.
FORBID: storing ink or ACES luma in A, a second outline detector, a spring, hue that replaces the per-age tint
A PACKING: clean-luma history ring. Unchanged. ACES only on writeTexture.
```
