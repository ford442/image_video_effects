# BRIEFS — fork E (sonnet/batch-64): liquid_crystal_birefringence, gen-topological-phase-weave

Written before any WGSL edit. HEAD defects below were reproduced on HEAD copies (`<S>/e/lcp_*.wgsl`, `pwp_*.wgsl`).

## 1. liquid_crystal_birefringence

SHADER: liquid_crystal_birefringence
IDENTITY: the source photo seen through a twisted-nematic cell between polarisers: wavelength-split interference colour, a Maltese
cross at the pointer defect, double-refraction ghosting, slow switching.
KEEP VERBATIM: slider roles (thickness 0.5–1.5, twist 0–2π across x, Δn 0.1–0.3, voltage); `rotatePolarization` Mueller form;
650/530/460 nm retardation; Newton hue mix; Malus analyser; conoscopic isogyres + melatope rings; e-ray walk-off; asymmetric
Frederiks lag through C; click voltage fronts; vignette; A packing.
ADD (2):
  5. Williams electroconvection domains — where the local field exceeds a threshold, the director rolls into parallel convection
     cells across the rubbing axis (x). Roll period scales with the cell gap (Cell Thickness); each roll is a cylindrical lens,
     so the photo ripples and alternate bright focal lines appear; far above threshold the rolls break up (dynamic-scattering
     onset). Driven by the effectiveVoltage the file already computes (Voltage, pointer, held, clicks, bass kick).
  6. Grandjean–Cano disclinations — a real twisted cell cannot hold an arbitrary twist: it relaxes toward whole half-turns
     (Grandjean zones), and the zones are separated by thin disclination lines where the twist jumps. Reshapes the existing
     localTwist into terraces and draws the line where it crosses (n+1/2)π. Second-order of the Twist Angle slider.
FORBID: new cursor springs, IQ palettes, added shockwave rings, a second LC "mode", replacing the Mueller math.
A PACKING: ACES display RGBA × vignette (unchanged). C read = history colour, decoded to linear before the lag mix.

§12.1: (1) kernel = per-channel Mueller retarder; next-better = quantised twist (Cano) rather than a free ramp.
(2) physics one step further = electrohydrodynamic instability above the Frederiks threshold (Williams, 1963).
(3) promote `effectiveVoltage` (computed, only used to thin the cell) → roll excess; `localTwist` → zone index.
(6) history already owned = lag; no new use of it.
Formula admission: none of the reserved rows (Snell/Airy/orbit trap/flare) fits better than the two domain-native ideas.

HEAD defects → rescues (no param/packing change):
 R1 A holds ACES output and C is fed straight back into the linear lag mix, then ACES again. ACES iterated has two attractors
    (~0.73 and 0): 1 frame meanL 0.199 → 200 frames 0.548 (grey wash) with posterised magenta/yellow/red blobs. Decode C
    (vignette divide + exact ACES inverse) before the mix.
 R2 spring in extraBuffer[133..134] is zeroed every frame and written by pixel (0,0) while other workgroups read it: with the
    history removed HEAD shows hard 16×16 tiles that used mouse (0,0). Use the live pointer.
 R3 "8-bin" fringe reads plasmaBuffer[1..8] (never written) → read 8 bands from the engine FFT bins extraBuffer[5..132].
 R4 director blend mixes a half-angle vector across the atan2 cut → horizontal seam left of the pointer; held analyser angle is
    lerped through the same cut → second seam. Blend the defect in doubled-angle (nematic) space; blend analyser transmissions.
 R5 retardation cosines give negative linear colour into ACES (maps bright) → clamp ≥ 0.
 R6 alpha can reach 1.21 → clamp.
Noted, not changed: `length(schlierenTexture())` is always 1, so the "schlieren overlay" is a constant blue lift.

## 2. gen-topological-phase-weave

SHADER: gen-topological-phase-weave
IDENTITY: iridescent nematic director weave (LIC threads) with ±1/2 defect cores, comet/trefoil glyphs, orbiting defects.
KEEP VERBATIM: 8-defect orbit layout and charges; Frank anisotropy; LIC kernel; order-parameter coherence; glyphs; splay/bend
tint; iridescent map; slider roles (density, mobility, perturbation, saturation); A packing.
ADD (2):
  6. Defect-pair nucleation and annihilation (Kibble–Zurek): ±1/2 pairs are born at a point, separate, then attract and
     annihilate with the nematic square-root law (separation ∝ √(t_a − t)); an elastic-energy flash ring leaves the
     annihilation point. Total charge stays zero, so birth and death are seamless in the field. The JSON description already
     claims creation and annihilation; HEAD never does either.
  7. Isotropic–nematic coexistence (REVISED after coordinator review: the first version thresholded the domain noise into
     large flat halo-rimmed blobs that read as stickers and hid the central defects). Small melt droplets, one per cell of a
     warped drifting lattice, kept to the periphery (about 5–10 % coverage), each on its own cycle: nucleate, grow, shrink on
     R ~ sqrt(t_end − t). Inside, the weave is seen through a small lens and fades into extinction toward the centre; a
     hair-thin meniscus; threads anchor tangentially. Bass (order parameter) and the held field shrink them.
FORBID: crossed-polariser brushes (that is the other fork-E file's mechanism), springs, ripple shockwaves, new palettes.
A PACKING: ACES display RGBA (unchanged), C read as colour trail.

§12.1: (1) kernel = charge-sum director; next-better = time-dependent charge population (pairs). (2) one step further =
annihilation kinetics and I–N coexistence at the transition the shader is named for. (3) promote `breath`/`autoOrder` → phase
boundary. (6) history = existing max-trail; the flash ring and moving cores leave their own trail through it.
Formula admission: no §12.2 row needed.

HEAD defects → rescues:
 R1 `mix(perturbAngle, atan2(p−mouse), w)` lerps angles that jump by π/2π → hard axis-aligned block seams around the pointer at
    defaults (gone when w = 0). Blend in doubled-angle (nematic) space as an offset from perturbAngle (w = 0 → HEAD exactly).
 R2 glyph and singularity glow switch tint at the nearest-defect bisector → straight hard edge. Fade both to zero there using
    the second-nearest distance.
 R3 pointer defect is vertically mirrored in generative present → use 1 − mouse.y.
 R4 mids multiply absolute time in the defect phase: at t=600 a 0.03 change of mids re-randomises the frame (mean |Δ| 62/255).
    Keep HEAD rate from the slider only; mids become a bounded phase offset (audio 0 identical to HEAD).
 R5 chromatic offset can push blue below 0 before ACES → clamp. (Feedback space mismatch measured separately; see NOTES.)
