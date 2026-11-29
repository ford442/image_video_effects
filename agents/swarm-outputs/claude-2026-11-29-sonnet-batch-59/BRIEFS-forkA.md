# BRIEFS — fork A (written before any WGSL edit, 2026-11-29)

## conv-structure-tensor-flow

IDENTITY: the photo repainted as a flow field — hue from structure orientation, brightness from line integral convolution
along the minor eigenvector, mouse vortex and click turbulence bending it.

KEEP VERBATIM: 25-tap shared 5x5 window / 3x3 box of Sobel tensors; robust eigenvector; coherency; `disturb` (mouse vortex
+ ripple turbulence); rotation rate `time*0.2*flowSpeed`; coherence-adaptive arm length; midpoint re-orientation; tent
weights and 1.5 px step; pi-periodic hue palette; source-luma tint; mids exposure; alpha formula; params
(LIC Steps / Coherency Boost / Flow Speed / Mouse Vortex).

Interrogation (§12.1)
- T1 deepen the kernel: the LIC convolves PHOTO luma along the minor eigenvector, i.e. along isophotes, where luma is
  constant by construction — so it cannot draw streaks where the structure is strongest. A textbook LIC (Cabral & Leedom)
  convolves a noise texture along the streamline.
- T2 one step further: flow-based stylisation (Kang et al., FDoG) pairs the LIC with a difference-of-Gaussians taken
  ACROSS the flow, which draws coherent contour lines.
- T3 promote an intermediate: the gradient eigenvector `o.xy` is computed and only spent on hue and the tangent; it is
  exactly the across-flow axis FDoG needs.
- T6 history: C is not read; none added.

ADD
1. Brush-fibre LIC: a slowly evolving per-pixel noise convolved along the SAME streamline taps and tent weights,
   contrast-equalised by sqrt(sum w^2) so short and long arms read equally; gated by boosted coherency; the noise phase
   drifts at the Flow Speed rate.
2. Flow-aligned DoG ink: six taps at +-1..3 px along the (undisturbed) gradient eigenvector; the negative DoG lobe, gated by
   coherency, lays a dark ink line along real contours.

Formula admission: no new §12.2 row (structure-tensor orientation already owned by the file); both are domain-native.
Both consume quantities the file has (streamline positions, eigenvector, coherency). Deletion test: remove either and it is
still this shader; neither alone is the effect.
FORBID: springs, new palette, history, new params. A PACKING: ACES display RGBA (unchanged).

## spec-cooperative-edge-linking

IDENTITY: the photo with its edges linked cooperatively inside each 16x16 tile into coloured chains (id rainbow / gradient
direction / glow), open ends noded, a held pointer picking a whole chain.

KEEP VERBATIM: central-difference RGB gradient; threshold mapping incl. bass; Link Radius roles (diagonals, distance-2,
pass count 3..9); min-label union; bridge pixels; chain-size confidence; per-chain strobe; terminals; chain pick; three
colour modes; hot-only ACES; alpha; A = diagnostic (gradMag, chainId/256, isEdge, alpha); params.

Rescue R1 (data race): every union pass reads neighbours' `edgeIds` between the same two barriers in which those
neighbours write them. numpy sim of the pass rule on the thumbnail scene (defaults, 6 passes): lockstep execution leaves
20.7 % of edge pixels on a non-converged id, sequential order 0.1 % — the colours depend on the GPU's thread order.
Fix: two buffers (Jacobi) plus one pointer jump per pass: deterministic, 0.2 % from fully converged in the sim.

Interrogation (§12.1)
- T1 deepen the kernel: this is Canny edge linking with a single threshold; the real operator is double-threshold
  hysteresis, and a union-find with a per-root flag is exactly its data structure.
- T2 one step further: before linking, Canny thins by non-maximum suppression along the gradient.
- T3 promote an intermediate: gx, gy are thrown away after `gradMag`; they give the NMS axis.
- T6 history: none read; none added.

ADD
1. Hysteresis linking: weak ridge pixels (gradMag in [0.4 thr, thr], local maximum along the gradient axis) join the union;
   an atomic per-root strong flag keeps them only on chains with at least one strong member; they draw fainter so the
   recovered continuation reads as such.
2. NMS ridge core: the one-pixel ridge of each kept chain draws as a bright core with softened flanks — thinning made
   visible without moving or removing any HEAD edge pixel.

Formula admission: no §12.2 row; both domain-native (Canny). Both consume the gradient already computed plus the atomics
mechanism already present. NMS taps are texture samples (tile-independent, no 16 px seam).
FORBID: springs, new modes, cross-tile id schemes, new params. A PACKING: unchanged (isEdge now means "kept edge").

## Revision after render review (spec-cooperative-edge-linking, ADD 2)
"NMS ridge core" read as dotted speckle on diagonal edges and was dropped. Replaced by contrast-polarity shading: the
bright side of each edge lifted and the dark side deepened, from the four taps the Sobel already holds (smooth, no new
taps). NMS stays inside idea 1 as the weak-pixel test.
