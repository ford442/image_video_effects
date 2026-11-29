# BRIEFS — fork B (gen-biomechanical-neural-mycelium, neural-raymarcher-gabor) — written BEFORE any WGSL edit

HEAD copies + harness outputs: `<scratch>/b/` (`myc_head.wgsl`, `gab_head.wgsl`, `sweep.sh`, `diff.py`).

## HEAD check (measured before editing)

- mycelium sliders (256x144, min→max, % px > 2/255): p1 100, p2 52.8, p3 91.3, p4 89.3. All alive.
- gabor sliders: p1 12.2 (zoom speed 0.5..1, weak but alive), p2 100, p3 100, p4 99.2.
- **mycelium defect R1: pointer mirrored vertically.** Generative present shows storage row 0 at the screen bottom, mouse y is top-down. HEAD maps mouse.y=0 to world +y (storage row 0 = screen bottom) in both the held lattice pull and the synapse point. Proof (held vs idle, 384x224): pointer at y=0.1 changes the DISPLAYED bottom (change centroid 0.73, 0 = top); pointer at y=0.9 changes the top (centroid 0.27).
- mycelium unconverged rays (not shaded as hits, so no speckle): 0.2 / 3.1 / 10.2 % of pixels at density 0 / .5 / 1. Left alone.
- thin-strand break-up = HEAD's ±0.05 sine distortion applied to 0.02-radius fibres plus sub-pixel radius far away. Design/look call, left alone.
- gabor: no new HEAD defect found that I can prove on the harness. Open items only (fog polarity and zoom sawtooth from batch-53; pointer-angle atan2 jump across the left half-line).

---

## SHADER: gen-biomechanical-neural-mycelium
IDENTITY: a flight down a twisting lattice of green bio-metallic nodes and wandering fibres with pulses running along them.
KEEP VERBATIM: lattice repetition, camera axis/twist, hyphal jitter, action-potential packets, cursor synapse firing, anastomosis bridge placement (hash gate > 0.7, anti-diagonal, radius 0.03), septal cross-walls, sine distortion, march, glow accumulation, 4 slider roles, ACES, alpha, depth, A = display RGBA, C unread.
RESCUE: R1 pointer y (above). Idle default picture unaffected.
ADD (2):
  1. **Apical tip growth (autonomous reconnection)** — each existing bridge now has its own cycle: a hypha grows from its origin node toward the neighbour with a swollen, glowing Spitzenkörper tip, fuses (the receiving node flashes), holds, then autolyses back. Native: the catalog description promises fibres that "autonomously reconnect"; HEAD's bridges are static.
  2. **Cytoplasmic streaming** — dark organelles and bright vesicles visibly stream along inside the hyphal walls on hit surfaces, direction hashed per strand, packets brighten them. Native: shuttle streaming is the visible signature of a live mycelium; uses the strand coordinate `Scene.along` the septa already carry.
FORBID: new springs/ripples/IQ palette, a new creature/fruiting body, second march.
§12.1 — T1 deepen kernel: bridges are capsule SDFs; giving their length a state is the next step of the same SDF. T2 physics one step further: hyphae grow only at the apex, with a vesicle supply centre there; cytoplasm streams toward it. T3 promoted intermediates: pair hash (gate only at HEAD) drives phase; `along` drives streaming. T6 history: A/C unused, growth is stateless from time.
§12.4: no §12.2 row used.
A PACKING: unchanged — ACES display RGBA, C unread.

---

## SHADER: neural-raymarcher-gabor
IDENTITY: the photo seen through the 5-shell neural march with a four-orientation Gabor bank over it, palette-coloured by orientation; alpha = dominant orientation magnitude.
KEEP VERBATIM: march/chroma/fog/rim, 4 orientations + pointer/camera rotation, freq 0.125, sigma = mouse x, gain = mouse y, quadrature energy, divisive normalisation, phase colouring, surround suppression, activationVis blend, ACES, alpha, depth, A unused.
RESCUE: none.
ADD (2):
  1. **Contour spike trains** — each orientation channel sends pulses along its own contour tangent (perpendicular to the carrier), weighted by the channel's normalised energy, duty widening with energy (rate code). Edges become axons with activity travelling along them. Native: header promises Gabor responses that "highlight connection directions"; HEAD only tints them.
  2. **Junction somata (end-stopped cells)** — where Gabor energy is high but orientation coherence is low (corners, crossings, blobs, line ends) a soma fires with a soft warm pulse. Coherence = |doubled-angle vector of the four energies| / their sum (§12.2A **Structure-tensor orientation** row, owned by fork B, applied to the Gabor energies instead of a gradient tensor). Gives the "neural network" its cell bodies from the photo's own geometry.
  Both are scaled by Activation Visualization, so 0 = HEAD photo path.
FORBID: elongated envelope, extra taps, springs/ripples, replacing palette, alpha changes.
§12.1 — T1: coherence is the next statistic of the same orientation vector. T2: V1 hypercomplex cells fire at line ends/corners; activity propagates along horizontal connections between co-oriented cells. T3: `energy4` and `normW` (used for colour only) drive both. T6: A unused.
§12.4: row family match (orientation filtering file), operates on existing quantities, no new fetches; deletion test passes both ways.
A PACKING: unchanged — A unused, C never read.
