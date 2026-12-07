# BRIEFS — fork C (sonnet/batch-68): impasto-swirl, chroma-threads-gabor (written before any WGSL edit)

Both image-input, both pointer-led (no flip, pointer maps directly), both 3rd passes, both with zero `plasmaBuffer[` reads at HEAD
(headline need = audio). Every header idea is KEEP VERBATIM. Scratch: `/dev/shm/r68/<id>/`. Harness: `scripts/shader-minirender.mjs`
for the numbers the batch quotes, plus a private copy `/dev/shm/r68/mr.mjs` that adds a multi-point / looping pointer path
(`MPATH` + `MLOOP`), frame snapshots (`SNAP=40,300,900` with stats per snapshot) and an audio duty cycle (`AUDIOSEQ`); the repo script
only interpolates between the first two path points, which cannot sweep a 900-frame run across the canvas. Prior notes read:
batch-66 BRIEFS/NOTES for both (the repair history of impasto, the Gabor-DC open call of chroma-threads-gabor).

---------------------------------------------------------------------------------------------------------------------------------

## impasto-swirl

SHADER: impasto-swirl
IDENTITY: wet oil the pointer stirs: history under the knife is rotated around it and pigment-mixed (Kubelka-Munk), paint thickens
under the knife and beads at its lip, a ridge and a cast shadow come from the stored thickness, a linen weave shows through thin paint,
and the stroke dries back to the photo.
KEEP VERBATIM: `brushMask = smoothstep(brushSize, brushSize*0.5, dist)` on the aspect-corrected distance; sliders x brush (`*0.1+0.01`),
y smudge, z dry (`*0.1+0.001`), w paintLoad (deposit and weave amplitude); the `rotUV` swirl sampling and its `smudge*2` gain; first-frame
init (`C.a == 0` -> photo, thickness 0.5); dry reversion `mix(history, photo, drySpeed)` and thickness relaxation to 0.7; lip bead; knife
ridge (4 exact C.a taps); cast shadow (2 taps up-left); linen weave; Kubelka-Munk smudge mix; thickness grade; paint alpha model;
specular; depth relief; ACES on the display write only; texel-centre uv; aspect-corrected swirl. All repairs of batch-66 stay.
A PACKING: unchanged — A.rgb = linear paint colour UNGRADED, A.a = thickness. Nothing added below the `paintStored` line is ever stored.
Every new term is either (a) a gate on how much the existing mix / deposit lands (it can only move the stored paint toward the photo or
toward HEAD's amount, never above it), or (b) display shading after `paintStored`. That is the rule that keeps the 300-frame run stable.

### ADD (2 new native ideas, one gate on the stroke, one display layer)
  7. Dry-brush tooth catch (domain-native, no §12 row). A knife that is not fully loaded skates over the canvas and only catches on the
     tops of the weave threads; paint skips the valleys. At the stroke fringe (brushMask low) the smudge mix and the thickness deposit are
     multiplied by `catch = mix(tooth, 1, loaded)`, `tooth = smoothstep(0.35, 0.85, threadRise)` (the thread-height field Idea 3 already
     computes, now computed before the mix), `loaded = smoothstep(0.35, 0.9, brushMask)`. The loaded core is HEAD, the broken edge is new, and
     the stored thickness inherits the tooth so the knife ridge then shows the weave at the fringe.
  8. Craquelure in thick paint (Voronoi cell-wall distance, §12.9G row used by almost no file; native: thick oil paint cracks as it ages).
     Thin hairline fissures darken thick paint (`smoothstep(0.82, 1.0, thickness)`), never under the live knife (`1 - brushMask`), strength
     `mix(0.3, 1.0, smoothstep(0.0, 0.1, drySpeed))`: the Paint Dry Speed slider gets a second, truthful role (a faster-drying film is a more
     brittle one) and the default shows a faint network, the dry end a full one. Display-only (after `paintStored`), so it can never compound.
AUDIO (plasma; roles in the effect's own nouns, silence = HEAD):
  - bass = knife pressure: brush radius `x (1 + 0.3 bass)`, deposit `x (1 + 0.6 bass)`, and a hit presses the paint into the weave valleys
    (`loaded` gets `max(loaded, 0.7 bass)`, so a kick fills the broken edge of idea 7; between kicks it skates).
  - mid = hand speed: swirl gain `smudge*2 * (1 + 0.5 mid)`.
  - treble = wet glint: the specular term (`pow(canvas*thickness - 0.3, 4)`) `x (1 + 3 treble)`; a speckle of lit paint, only on thick, wet paint.
  All three are bounded multipliers on existing terms, none touches `time`, no state.
FORBID: springs, ripple rings, IQ palette, a new solver, velocity state, extraBuffer, a new param, particles, any audio term applied to the whole frame.

### §12.1 interrogation
1 Kernel: the kernel is "resample history around the knife and mix". The next-better approximation of a real knife stroke is that it only
  deposits where the surface lets it: the weave decides what the unloaded edge picks up (idea 7).
2 Physics: first-order side effects of old thick oil are craquelure (idea 8) and, on a fresh stroke, dry-brush skipping.
3 Promote an intermediate: `threadRise` (weave height) is computed only for the display; it is the missing input of the deposit. `drySpeed`
  only sets reversion; it is also the natural knob for how brittle the film is.
6 History: C is read exactly as paint + thickness; the new terms never feed anything above HEAD's amount back into A.
Admission: idea 7 consumes the weave and brushMask the file already has (family: interactive/brush + the file's own ground); deletion
test passes (remove it, still the swirl; keep only it, not impasto). Idea 8 is the G-table Voronoi row on the thickness the file already stores.

### Proof plan
HEAD vs edit at 40 / 300 / 900 frames with a looping pointer path and held pointer (meanL, stdL, nan): the whole point is that the edit does
not drift. Toggle each idea off (px moved, mean abs diff). Four slider sweeps. Audio: (0,0,0) vs (.8,.6,.6) and each band alone. T0=600.
Interleaved-min frame time vs HEAD.

HEAD observation (SwiftShader 256x256, SRC=img, defaults 0.5,0.8,0.1,0.2, held pointer drag from (0.2,0.3) to (0.8,0.35)): 40 frames meanL .511
stdL .175 meanA .491; 300 frames meanL .509 stdL .175 meanA .524, nan 0. A stable, quiet picture: the photo with a smooth pale stroke tube whose
edge is a perfectly clean circle sweep (the dry-brush target) and whose thick core is a flat plateau (nothing for a crack to hide in yet).
Section 3b checklist: no seam, no NaN, no strobe, `+0.5` uv present, aspect applied once, pointer (-1,-1) = no pointer (dist is large),
no time term, no extraBuffer, alpha is semantic, C read exactly. Nothing to rescue at HEAD.

---------------------------------------------------------------------------------------------------------------------------------

## chroma-threads-gabor

SHADER: chroma-threads-gabor
IDENTITY: the photo seen through horizontal vibrating threads; the threads shiver near the pointer row; each thread takes a palette colour
from three Gabor orientation responses; a per-pixel grain shift, a bright filament core, a plied cylinder cord and a tone-dependent width.
KEEP VERBATIM: sliders (x density, y amplitude+freq, z split+sigma, w Gabor response), `gaborResponse` (9x9, cos kernel), the three
orientations and palette weights, `orient`/`grain` (idea 1), `threadID` / `mask` / `threadPattern`, vibration + influence + mouseDown,
channel split, `threadColor = mix(photo*mask, gabor*mask, 0.5)`, filament core (idea 2), cord shading and ply twist (idea 3), weft weight
follows the tone (idea 4), highlight blob, alpha, depth write, ACES display RGBA.
A PACKING: unchanged — ACES display RGBA; C is not read.

### RESCUES
None. Open call carried over from batch-66 and NOT touched: the Gabor kernel is not zero-mean, so `orient` is a constant pi/4 on flat grey
and the palette follows luma. A zero-mean kernel removes the whole-frame pastel wash that is the HEAD look; that is a look decision for the
user, not a rescue this fork can make quietly.

### ADD (2 new native ideas, both from the yarn itself, no new texture loads and no new Gabor input)
  5. Silk sheen lobe lit from the pointer (anisotropic specular on the cylinder cord idea 3 already models; Kajiya-Kay-style, no §12 row).
     The cord normal is `n = (0, s, sqrt(1 - s^2))` with `s = sAcross`; the light sits at the pointer (aspect-corrected uv, 0.25 above the
     cloth), `H = normalize(L + V)`, `sheen = pow(max(dot(n, H), 0), 28)`. On every cord near the pointer the glint slides across the cord toward
     the light (lower edge when the pointer is below, upper edge when above), so the pointer lights the cloth instead of laying a blob on it.
     Faded by distance (`exp(-d * 2.6)`), by `mask` (only where there is yarn) and by `cordFade` (a cord under ~4 px has no across-profile).
     Off-canvas pointer (-1,-1) = no light. Tinted by the thread colour (silk takes the dye): added before ACES, never below 0.
  6. Slub (domain-native: spun yarn is not uniform). Each thread has its own thick-thin variation along its length: two incommensurate
     low-frequency waves per thread, phases from a hash of `threadID`, widening and thinning the cord (`weftK`) by at most +-0.07 and shading
     the thin places darker (about -10 %). Stateless, uses `threadID` and `uv.x`, so the rigid parallel bands read as hand-spun. At
     amplitude zero it is HEAD.
AUDIO (plasma; the effect is *vibrating threads*, so the roles are the string's own):
  - bass = the pluck: the existing pointer-row shiver gets `activeAmp x (1 + 1.4 bass)` — a kick plucks the threads under the pointer.
  - mid = the twist: the ply helix (idea 3) gets a bounded phase offset `+ 0.35 mid` cycles; the plies shift along the cord on a mid hit and
    return, no continuous spin, no time multiplier.
  - treble = sympathetic shimmer: every thread (not just the pointer row) gets a tiny vibration of its own pitch, `treble * 0.0035 *
    sin(x*55 - time*(7 + 6 hash(threadID)) + 6.28 hash)`: the rate is constant per thread, audio only sets the amplitude, and it displaces the
    sample (no luma term), at most ~1.3 px at 384 wide.
  All bounded, stateless, silence = HEAD.
FORBID: springs, ripple rings, IQ palettes, hologram scanlines, a second palette, blur, anything in extraBuffer, a new param, a zero-mean-kernel rewrite.

### §12.1 interrogation
1 Kernel: the thread is modelled as a flat width mask, then a Lambert cylinder; a real cord also has a specular lobe whose position follows the
  light (idea 5). 2 Physics: spun silk and cotton have slubs (idea 6), and silk shows a long, sheared sheen. 3 Promote: `sAcross` (signed across
  coordinate), `cordFade`, `threadID` are all computed and used for one thing; the lobe and slub reuse them. 6 History: C is not read and stays so.
Admission: the lobe consumes `sAcross`/`mask`/`mousePos`; slub consumes `threadID`/`weftK`. Neither needs new state, bindings or loads. Deletion
test passes in both directions (remove either: still the vibrating threads; keep only either: not this effect).

### Proof plan
HEAD render before and the same render after at 512 square (cords > 4 px), at default density and at density 0.08 where the cords are wide; the
pointer parked mid-frame and then low in the frame (the lobe must move across the cord); on/off of each idea (px moved); four slider sweeps;
audio (0,0,0) vs (.8,.6,.6) and band by band; T0 = 600; frame time interleaved min vs HEAD (the three Gabor kernels dominate, ~243 taps).

---------------------------------------------------------------------------------------------------------------------------------

## AMENDMENTS after the first renders (the cards above are left as written; these are what measuring changed)

### impasto-swirl
- Idea 7 (dry-brush) as carded did not show. Gate on the stir and the deposit only: 0.01 - 0.14 % of pixels moved by more than .05 in RGB,
  only 1-px ticks on the stroke boundary. Two causes, both found by a stationary-knife render: (1) the lip bead adds its own deposit after the
  gate and saturates the whole fringe regardless of tooth; (2) deposit saturates in a few frames and the stirred colour is close to the photo.
  Reworked, same idea: the gate also governs the lip bead; where the knife is not fully loaded paint builds up only as high as the weave allows
  (`tooCap = mix(1, 0.55 + 0.45 * tooth0, skipAmt * (1 - loaded))`, a cap on the deposit only, never a removal); the skip depth is tied to the
  Canvas Texture slider (`skipAmt = clamp(paintLoad * 3, 0, 1)`: 0 is exactly HEAD, the slider named for the canvas tooth now sets the tooth's
  depth). Constants: `tooth0 = smoothstep(0.55, 0.9, threadRise)`, `loaded = max(smoothstep(0.6, 1.0, mask) * (1 - 0.6 skipAmt), 0.7 bass)`.
- Idea 8 (craquelure): default strength floor 0.3 -> 0.4 (faint but findable at 1x); the cell search is skipped where `crackAmt <= 0.01` (cost).
- Audio, treble: the first version lifted the whole frame (meanL .490 -> .503 at treble .8): unstroked paint relaxes toward 0.7, where the base
  specular is already non-zero. Gated to stored thickness above ~0.75; after that 99 % of the moved pixels lie on the stroke.

### chroma-threads-gabor
- Idea 5 (sheen): the first falloff `exp(-2.6 d)` drew a long vertical streak through the pointer's column (a low light keeps a facing line on
  every cord far above or below it). Now a Gaussian, `exp(-12 d^2)`, and amplitude 0.8.
- Audio: treble shimmer 0.0035 -> 0.008 uv (0.55 % of pixels on a smooth source = invisible); mid ply offset 0.35 -> 0.2 of a ply and the
  contrast gain 0.6 -> 0.4 (the first version crawled the ply texture on 73 % of the frame).
- A first T0 = 600 comparison was invalid (script positional-argument slip, T0 never applied); redone, below in NOTES.
- impasto Idea 8, second correction: the tie of crack strength to Paint Dry Speed was wrong. A faster-drying film also relaxes the stroke back
  below thickness 0.82 within ~20 frames, so at the slider's top the craquelure covered 0.3 % of pixels (it shortened, not strengthened).
  Constant strength 0.45 (the default look is unchanged: it was 0.42 at the default slider); the cracks show while the paint is thick and fade
  with it. Header and JSON description corrected.
