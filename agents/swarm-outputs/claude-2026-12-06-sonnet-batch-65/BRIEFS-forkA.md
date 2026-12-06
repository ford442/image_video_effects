# BRIEFS — fork A (written before any WGSL edit)

HEAD facts below were measured by fork A on SwiftShader (384x224 unless noted, JSON default params, mouse (0.5,0.5) up, audio
0.3 / 0.2 / 0.1, harness `agents/mr_wide.mjs`; gen PNGs viewed flipped + gamma 1/2.2).

## gen-bioluminescent-mycelial-nexus

SHADER: gen-bioluminescent-mycelial-nexus
IDENTITY: a fly-through of a dense, domain-warped lattice of glowing fungal tubes with fillet joints, one lamp, a treble flash
travelling along the hyphae, fading into a violet-black void.
KEEP VERBATIM (every header idea): the three-axis tube lattice + `smin` fillets; fbm domain warp with hermite weights (Idea 1);
junction bulbs (Idea 2); hypha-axis pulse on treble × Glow Intensity (Idea 3); three-tap crevice AO (Idea 4); camera path; lamp
(1,1,-1); subsurface term; fog colour; alpha 0.62 hit / 0.04 miss; depth = t/20; param roles x branching density / y glow /
z mutation speed / w subsurface; A = ACES display RGBA.

§12.1 interrogation
1. Deepen the kernel: all lines are one radius. A real *Armillaria* colony is hierarchical: a few thick melanised rhizomorph
   cords (the "bootlaces") carry the colony; fine hyphae branch from them. The SDF can carry a per-line radius at no extra
   march cost, because a tube line has constant (x,y)-cell id in warped space.
2. Follow the physics one step further: the thing the shader is named for is *self-emission*. Foxfire (Armillaria, Mycena) is a
   steady luciferin–luciferase glow at ~525 nm that runs all the time, brightest in the young, thin hyphae; old melanised cords
   are dark. HEAD has no emission at all except the treble flash: the shadow side of every tube is pure black.
3. Promote an intermediate: `map()` already evaluates d1/d2/d3 (distance to each tube family); they are thrown away after the min.
   At the hit they say *which hypha* the surface belongs to (and, with the per-line hash, whether it is a cord).
6. History: none used (A = display, C ignored). Nothing asked of it.

ADD
  5. Rhizomorph cords — roughly one line in six (hash of the line's own cell id, so the radius is constant along the line) is a
     2.3x thicker cord; the surface of a cord reads as a dark melanised rind with a wet sheen and barely glows. The fine hyphae
     stay the original radius. (domain-native: Armillaria rhizomorphs; no §12.2 claim)
  6. Foxfire — a steady 525 nm green self-emission on the fine hyphae, scaled by the existing Glow Intensity slider, each hypha
     breathing slowly on its own phase (per-line hash), faded in deep crevices by the existing AO term. It fills the black shadow
     side. The treble flash (Idea 3) stays on top. (domain-native: foxfire; no §12.2 claim)
RESCUES (HEAD defects, proved)
  R1. Held pointer dead after a few seconds. `mouseWorld` is a fixed world point at z = 0 but the camera flies along +z at one
      unit per second. Proof: mouse held vs up at (0.3,0.4): 39.8 % of pixels differ at t=3, 2.2 % at t=603 (sub-pixel noise).
      Fix: the pull centre is the point 3 units ahead on the ray through the pointer (aspect corrected, acts at 1 - mouse.y as
      before). Default picture (pointer up) is byte-identical.
  R2. Colour seam: `mix(blue, green, fract(p.z * 0.2))` is a sawtooth, so every plane z = 5k shows a hard blue/green edge
      (flat-colour debug render: straight vertical edges across the near tubes). Fix: smooth periodic ramp, same mean (0.5).
  R3. Glow Intensity moved 0.000 % of pixels in silence (and 33 % at the default audio): the slider only multiplied the treble
      flash. Cured by Idea 6 (emission is independent of audio).
  Not rescued / unverified: `hashLattice` uses `fract(sin(n)*43758)` with n up to ~5e5 at t=600 (accurate on SwiftShader, may
  degrade on a GPU with a coarse sin); `time * zoom_params.z` multiplies absolute time (user slider, not per-frame audio).
FORBID: springs, ripple rings, IQ palette, thin film, new bindings, B writes, a different growth system.
A PACKING: ACES display RGBA (unchanged). Orientation: generative (row 0 = screen bottom): pointer acts at 1 - mouse.y, kept.

## gen-quasicrystal-iridescence

SHADER: gen-quasicrystal-iridescence
IDENTITY: an aperiodic n-fold density-wave tiling (cos sum over n directions, 5..13) in gold / silver / bronze, with white
contour edges and a thin-film soap colour layered over it, slowly rotating.
KEEP VERBATIM (every header idea + repair): `quasicrystal()` sum with phason offset along k-perp (Idea 1 of Sept); Ammann lines
from the n-fold sum (Idea 2); gravity drainage `mix(0.72,1.28,uv.y)` (row 0 = top: this file is an advanced-hybrid *slot* effect,
standard orientation); black-film fade 40–140 nm; the Nov REPAIR (filmWeight 0.25 + 0.55 fresnel, cosThetaWide); qc2 second level
(scale 1.5, +0.5, rot 0.1); metallic palette cycle; edgeMask; ACES; vignette; alpha formula; param roles x symmetry /
y density / z colour cycle / w projection angle (and HEAD's dual film mapping); A = ACES display RGBA.

§12.1 interrogation
1. Deepen the kernel: the picture is a threshold of one scalar field (the density sum). A density map of a quasicrystal surface
   is read as a topograph (STM images are shaded as height maps); the sum's own analytic slope is a free normal.
2. Follow the physics one step further: Penrose-type quasicrystals are defined by *inflation*: the same tiling reappears at the
   golden-ratio scale (supertiles). HEAD shows two levels (1, 1.5); there is no golden-ratio level and no hierarchy.
3. Promote an intermediate: the cosines already computed in `quasicrystal()` have sines of the same phase; summing
   `-sin * k * 10` gives ∇ρ in the same loop. `|qc| / |∇qc|` is a distance to the contour (constant-width lines).
6. History: none used.

ADD
  3. STM-style relief — ∇ρ from the same wave sum is the surface normal; one lamp (upper left; the held pointer drags it, which
     gives the file's "mouse-driven" tag a second life) lights the metal: flank shading plus a tight specular bead on the
     n-fold sites, `0.8 + 0.4 * lambert` on the metal and film. (domain-native: STM topograph; formula: analytic derivative of
     the cosine sum, §12.9 G "noise with analytic derivatives" in spirit; no saturated row)
  4. Supertile edges — a third wave sum at 1/phi scale (inflation), drawn as a constant-width engraved dark-bronze seam
     (`|qcS| / |∇qcS| < w`) with a soft bright shoulder. Bigger, bolder web over the existing fine web; deleting it leaves the
     same tiling. (domain-native: Penrose inflation; no §12.2 claim)
RESCUES (HEAD defects, proved)
  R1. Film has a yellow cast: a flat spectrum through `wavelengthToRGB` is (0.51, 0.38, 0.24), so the 17-sample film mean is
      orange-yellow and never blue. Proof: blue-dominant pixels = 0.00 % of the default frame, mean RGB (0.60, 0.56, 0.32); the
      function is unchanged since 2026-04 (`git log -S`), so there is no earlier working version. Fix: normalise by the flat-
      spectrum mean (luminance preserving) so equal interference gives grey, hue comes from the interference. LOUD default
      change (every pixel moves; OPEN CALL).
  R2. Held-pointer film bump (`exp(-d² * 800)` in raw uv) is an ellipse 1.78x wider than tall at 16:9. Fix: aspect-correct
      distance. Only when held; default picture unchanged.
  Checked, not defects: frame noise (`hash12`) drifts smoothly and is a mild grain, `turbulence` 0 vs 0.5 vs 1 are all stable;
  1/30 s pattern change is the 0.05 rad/s rotation on sharp edges (30 % of pixels > 6/255 with turbulence 0 as well). `uv`
  has no +0.5 (half texel; left alone so per-idea diffs stay attributable). Orientation: slot effect, row 0 = top, pointer direct.
FORBID: more thin-film formulae (saturated, and the file already is thin-film), Voronoi or other cell patterns, a new palette,
a second noise, the ripple/spring overlay.
A PACKING: ACES display RGBA (unchanged).
