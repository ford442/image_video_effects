# BRIEFS — fork B (spatio-temporal-3d-conv, hyb-chromatic-circuit) — written before any WGSL edit

## HEAD defects measured first (SwiftShader, `agents/mr_hist_forkB.mjs` with the engine's `repeat` u_sampler)
- st3d R1: u_sampler is `repeat` (resources.ts:209-216) and HEAD clamps tap uv to [0,1], so the outermost texel ring averages in
  the OPPOSITE edge. Static scene, 60 frames: border ring differs from a clamp-sampler run by mean .040 / max .071.
- st3d R2: NR at Strength 1: the period-4 blinker is stuck pure BLACK (source rgb ≈ .12/.11/.05) and faint streaks trail the
  disc. Cause: `accumColor / accumW` is applied at full k even when accumW ≈ .04 (empty ring layers "match" a dark pixel), so
  the live frame never enters again. At Strength .7 (default) 25 % live frame hides it.
- circuit R1: neighbour cell id = floor((center+offset)/r) with offset .866025 lands just under the integer for the upward
  directions → the two ends of an edge disagree. GPU trace-mask readback, 512², defaults: 25 of 323 drawn edges are one-sided.
- circuit R2: `fract(time * (0.55 + treble*0.35) + rnd)` — absolute time × audio rate, packets teleport when treble moves.
- circuit R3: chroma / edge taps clamp to uv [0,1] on the same `repeat` sampler (border band blends opposite edges).

---

SHADER: spatio-temporal-3d-conv
IDENTITY: a quiet photo/video filter with one Mode slider — temporal denoise, shutter-style motion blur, temporal sharpen —
  built from a 3×3×T convolution over the history ring.
KEEP VERBATIM: Gaussian 3×3 spatial kernel on live + each history layer; age 1..T weights per mode; 4 params and roles;
  ideas 1–4 (similarity weights, variance-driven NR strength, linear-light shutter, noise-gated coring); MB 0.95 cap;
  textureNumLayers wrap; alpha math; depth passthrough; A = writeTexture.
FLOOR (user-requested): ACES on display RGB; history taps decoded per tap with the exact inverse (clamp to [0,1], guarded
  sqrt/divide) so all HEAD maths runs in HEAD's space and tone mapping never compounds. Knowingly regrades every image.
INTERROGATION:
  1 deepen the kernel — NR is purely temporal; where similarity kills temporal support (motion) a real 3DNR hands over to a
    spatial range-weighted filter. Sharpen is an unbounded temporal unsharp mask; the next-better version bounds overshoot.
  2 one step further — a shutter that integrates light also has a flash timing (rear-curtain sync: crisp subject at the END of
    the streak). Temporal sharpening is LCD "overdrive"; its named artefact is inverse ghosting / crushed coronas.
  3 promote an intermediate — `accumW` / Σtw (temporal support) is computed and thrown away; it is a ready-made motion mask.
    The nine live taps already give a local min/max envelope.
  6 history — colour history is read as the shader's own previous outputs; no new packing.
ADD:
  5. (NR) motion-gated spatial fallback: dilated (±2 px) range-weighted ring on the live frame, blended in where temporal
     support collapses — noise stops "popping back" on moving things.
  6. (Sharpen) overdrive limiter — temporal anti-halo envelope (§12.2A anti-halo): residual passes untouched inside the live
     3×3 min/max, then rolls off exponentially toward half-way to black / white. No crushed-black squares or inverse ghosts.
  7. (Motion blur) rear-curtain sync: where the live pixel moved AND is brighter than the integrated trail, the exposure's last
     instant is stamped crisp (unblurred centre tap) at the head of the streak.
RESCUES: R1 half-texel tap clamp; R2 NR blend × saturate(accumW) (no effect where Σ weights ≥ 1, i.e. static areas).
ADMISSION (idea 6): photographic-table row; consumes taps already fetched; no new state; delete it → same sharpen filter.
FORBID: pointer, springs, ripples, palettes, scan lines, any new param/state, grain.
A PACKING: ACES display RGBA (the ring = this shader's own display outputs, decoded on read).

---

SHADER: hyb-chromatic-circuit
IDENTITY: a hex-grid circuit board of glowing opal traces, pads and pulses laid over the photo with radial chromatic split.
KEEP VERBATIM: hex lattice + neighbour gating (same hash, same cells), 6 segments, travelling packet, via pads (annular ring +
  drill, size by degree), copper-ridge bevel + sheen, edgeBoost/hexFill, chroma split, hue formula, 4 params and mapping, alpha
  base terms, depth relief, ACES, A = display.
INTERROGATION:
  1 deepen — the net graph is drawn per half-edge; each cell owns only its half, so a "signal" dies at the midpoint.
  2 one step further — a real PCB signal has a driver and a receiver; a board's unused copper is a ground pour with a
    clearance moat (cross-hatched on flex/RF boards); nets carry series resistors.
  3 promote an intermediate — `degree` (already summed) says which cells carry no net at all → where the pour goes.
  6 history — none read; stay stateless.
ADD:
  3. directed nets: edge-shared hash (midpoint key, identical from both ends) picks driver/receiver and phase; the packet crosses
     the WHOLE trace; the driver pad flares at launch (HEAD flare) and the receiver pad flashes on arrival.
  4. hatched ground pour in cells carrying no net: 45° cross-hatched copper under solder mask, pulled back (anti-pad clearance)
     from edges facing a gated neighbour.
  5. (keep only if it reads) series terminator: an SMD chip (dark body, two tin end caps) across the midpoint of ~1 in 7 nets,
     placed by the same edge hash so both halves agree.
RESCUES: R1 neighbour/self id floor(x/r + 0.25); R2 packet phase from time only, treble stretches the packet instead;
  R3 half-texel clamp on offset taps.
ADMISSION: domain-native; no §12.2 row claimed.
FORBID: pointer, springs, ripples, IQ palette, new state/params.
A PACKING: ACES display RGBA (unchanged; C unread).

---

## Revision after rendering (appended; the briefs above are as written beforehand)
st3d — two of the three planned ideas did not survive their own pictures:
- Planned 5 (NR motion-gated spatial fallback) DROPPED: too faint on a clean source (0.74 % of px), and on a noisy one it moved the
  result away from the clean reference (error .0075 → .013) because HEAD's live branch is already 3×3-filtered.
- Planned 7 (rear-curtain sync) DROPPED: the flash plus its motion gate fired in speckles around moving edges and on static hard
  edges, and read as damage rather than as a flash.
- Final numbering: Idea 5 = overdrive limiter (planned 6). Idea 6 = LIGHT PAINTING (replaces planned 7): in Motion Blur, a
  star-trail "lighten" stack, max over (live², history²·age weight·0.9) in linear light, is mixed in where it is a highlight
  (smoothstep .60–.90) at 0.65·strength. No new taps, no new state. Domain: long-exposure photography; delete it → same shutter.
- R2 gate is saturate(2·accumW), not saturate(accumW): full trust from half a frame of agreeing weight, so the Strength and Depth
  sliders keep more of their reach.
- Cost: the 3×3 Gaussian weights are now computed once per pixel and indexed (same values) to help pay for the per-tap decode.
circuit — ideas 3, 4, 5 and rescues R1–R3 as planned in the picture; for cost, idea 3's phase/direction and idea 5's placement come
from the two END-NODE hashes (plus a lattice tag, because HEAD's A/B lattices share cell ids; ties broken by segment index) instead
of a new midpoint hash; the chip is evaluated once per pixel on the nearest axis. Chips land on about one net in seven.

### Circuit revision 2 (coordinator review of the renders; this note was appended after the WGSL edit, not before)
- Idea 4 redrawn: no per-cell moat and no hatch. The pour is a distance field to the real copper (own traces, the six ring traces
  between neighbours, every populated pad), clearance .31 lattice units from a trace centreline; flat mask-green cast plus a slightly
  brighter lip along the copper edge, about half the former contrast. Continuous across hex borders, populated cells or not.
- Idea 5 redrawn: a tan AC-coupling chip capacitor instead of a black-bodied resistor (a resistor's body is dark by nature, which
  read as dirt): silver end caps with a wider fillet, lit shoulder, contact shadow, sized and squared to the trace in pixels.
  About one net in eight; selector squared before hashing so chips do not line up along twin-node diagonals.
- Cost trim: nearest own trace taken outside the loop; contact shadow computed in the chip frame.
