# BRIEFS — fork B (written before any WGSL edit)

Files: ascii-decode, quantized-ripples ("Haptic Ripple Field"). Both image-input (no generative flip; pointer maps directly).
Both are later passes; every header idea below is KEEP VERBATIM. Scratch: `<S>/b/` (`<S>` = /tmp/claude-0/s/994189572733/scratchpad).
Harness: `node agents/mr_wide.mjs`, `SRC=img SCENE=public/fixtures/thumbnail-scene.png`, 384x224. Compare tool `<S>/b/cmp.py`.

## ascii-decode

SHADER: ascii-decode
IDENTITY: the photo seen as a terminal grid of seven glyph shapes chosen by cell luminance, green on black, with a few
  Matrix-rain columns, and a circular "decode" window around the pointer where the photo shows through.
KEEP VERBATIM: 5..35 px cell grid (Grid Size), the seven glyph shapes of `character()` (empty, dot, plus, slash, X, box, block)
  chosen by `i32(lum*6.99)`, Decode Radius / Matrix Speed / Effect Strength roles, `colHash > 0.9` rain columns, the falling head
  (`headRow`, `rowDist`, `head` smoothstep 2.4, glyph shift, whitish head ink), the cell gutter (0.07), the decode rim ink on the
  photo, the C "matrix green" term, alpha semantics, A = ACES display RGBA.

ADD
  4. Stream tail (Matrix rain). A real digital-rain stream has a bright head and a long tail that fades BEHIND it; HEAD's head is
     symmetric (2.4 rows both sides) and the header's "a little of last frame's green holds behind the head" never produced a
     trail (the C term only brightens a pixel that is already lit; measured: 40 vs 400 frames differ 0.11 %). Stateless version:
     `behind = fract((headRow - cell.y)/rows)*rows` (0 at the head, grows upward, large ahead of it), `tail = exp(-behind/len)`,
     `len` 3.5..10 cells from the column hash. Tail cells light as matrix-green ink even over dark photo (`inkLum = max(lum, 0.8*tail)`),
     and their glyph mutates at a stepped 2.5 Hz with a per-cell phase (stream glyphs flicker in place, the way the film's streams do),
     never below a dot. Outside a stream `tail = 0` and the file is byte-identical to HEAD. (domain-native; no §12.2 claim.)
  5. Cell-wise decode: scramble band. The decode mask is a pixel-space smoothstep, so the window edge slices glyphs in half and
     nothing "decodes". In the band between window and matrix, whole cells (mask taken at the cell centre) flip through wrong
     glyphs at a stepped 5 Hz (per-cell phase, per-cell hash order) before they give way to the photo: a decrypt ring.
     Probability of being scrambled is a bump of the cell-centre mask (0 at both ends), so the far field and the photo window are
     untouched. (domain-native; §12.9 H "glyph coverage ramp" considered and rejected: it would re-choose every glyph in the file.)
FORBID: springs, ripple shock rings, IQ palette, thin-film, a second head system, per-frame full-frame flicker.
A PACKING: ACES display RGBA (unchanged; C still holds a little matrix green).

§12.1 interrogation
1. Deepen the kernel: the kernel is "luma -> glyph in a cell". Next-better for a rain column: head + tail + glyph mutation.
2. Physics one step further: phosphor / CRT-terminal persistence and the film's code streams: the lit cell does not vanish when the
   head leaves, it decays (the tail); individual glyphs re-roll in place.
3. Promote an intermediate: `colHash`, `headRow`, `rows`, `cellID` are already computed; `behind` is the one-sided half of `rowDelta`.
6. History: C stays as is; the tail is analytic because the head moves ~0.1 row per frame and a pixel-wise C term cannot trail.

RESCUES (proved on HEAD; listed apart from ideas)
  R1 Head over a highlight erases its glyph: `charIdx = (charIdx+1) % 7` maps 6 (solid block, lum > 0.858) to 0 (empty), so the
     brightest part of a stream shows a hole where the head ink should be brightest. Fix: `min(charIdx + 1, 6)`. Default picture:
     only cells that are both in a head and brighter than 0.858 luma move.
  R2 Texel corners (`uv = gid / res`): + 0.5.
  NOT RESCUED (proved, left): `time = config.x*(1 + speed*5)` makes the Matrix Speed slider multiply absolute time. Proof: at uptime
     600 s a 0.50 -> 0.53 step moves the heads of the rain columns (0.88 % of pixels vs 0.41 % at t = 1 s). The slider IS the documented
     speed role and a stateless rate fix does not exist; the shift only touches ~10 % of the columns. No open call needed.
  NOT A DEFECT: C "matrix green" does not compound (40 vs 400 frames: 0.11 % of pixels, mean 0.03/255).

## quantized-ripples

SHADER: quantized-ripples ("Haptic Ripple Field")
IDENTITY: click ripples that travel through the photo as a ring train, displacing it and posterizing it, with fewer colour
  levels on the crests (touch pressure from click speed).
KEEP VERBATIM: stiffness / damping / roughness / decay-mode roles and mappings, the 50-ripple loop with the age <= 3.5 gate,
  pressure from the previous click, decayProfile (linear / exponential / critically damped blend), envelope
  `decay/(1+dist*(3+2*damping))`, deep-water dispersion octave (§12.2D: phase2 and wave2 0.42), crest posterization
  (`crestQ`, 0.42 level factor), the held-pointer fallback when no click ripples exist, `touchTexture`, alpha, A raw
  (effectStrength, shimmer, roughness, alpha) with C unread, ACES on writeTexture only.

ADD
  3. Cel-lit crest bands. The ring field is a height field and HEAD never shades it, so the rings read only as a faint posterize
     offset (and are lost under the grain at the default). The analytic slope of the smooth ring sum (derivative of the same two
     waves: cos(phase)*k + 2*0.42*k*cos(phase2), envelope and pressure kept) is lit from the upper left and quantised to five
     bands (`floor(x*2+0.5)/2`), so the shading is posterised like the picture it sits on: crest faces facing the light step
     brighter, the far faces step darker. Slope uses the nominal smooth phase (no grain), so the bands stay ring-shaped. (native:
     the surface the effect already models; deletion test: remove it and the effect is HEAD, remove the ripples and it is gone.)
  4. Touch dimple. "Haptic": a tap presses the surface in before the first ring leaves. A Gaussian depression at each click
     (sigma = 1.4/stiffness, so it scales with the wavelength), amplitude from the SAME pressure and decay the ring already has,
     enters `interference` as a negative height (so crest posterization and the level offset react to it) and its gradient enters
     the slope (so its rim is cel-lit). Held pointer with no clicks: dimple only while the button is down. (native: contact patch.)
FORBID: replacing the wave sum, new solver, springs, extraBuffer state, thin-film / Cauchy, a gated-front "shockwave" (rejected: at
  the file's own speeds the phase front is 0.25 uv/s against a 0.22 uv wavelength, a physically gated wave never shows a second ring).
A PACKING: raw (effectStrength, shimmer, roughness, alpha), C unread (unchanged).

§12.1 interrogation
1. Deepen the kernel: next-better approximation of a ripple field is not only height but slope (what the eye sees on water).
2. Physics one step further: a finger tap makes a contact depression (dimple) + a ring train; the surface is seen by its slope.
3. Promote an intermediate: `dist`, `dir`, `envelope`, `pressure`, `phase`, `phase2`, `decay` are computed and only used for sine sums.
6. History: C unread, stays unread.

RESCUES (proved on HEAD; listed apart from ideas)
  R1 Strobe: `roughNoise = hash12(floor((uv + (i*0.071, age)) * mix(8,48,roughness)*32))` has `age` inside the floor, so the per-pixel
     grain is re-rolled every frame. PROOF on HEAD (two clicks at age 0.3 / 0.7 s, defaults, frames 16 ms apart): 26.8 % of pixels
     change by > 4/255 (25.4 % at Touch Texture 0, 27.3 % at 1). The same frames with `age` removed from the hash (grain frozen in
     space): 3.45 % (the real wave motion); with no grain at all: 3.16 %. Fix: grain frozen in space and per ripple.
  R2 Touch Texture 0 still jittered: `localFreq = stiffness*mix(0.8,1.65,noise)` ignores `roughness`, so the slider's low end is not
     clean rings (25.4 % flicker at 0). Fix: jitter weight `clamp(roughness*2.5, 0, 1)`, so the DEFAULT (0.4) keeps HEAD's full
     frequency jitter and its grain, and 0..0.4 fades it out. Default picture: same grain statistics, now static.
  R3 Texel corners (`uv = gid / res`): + 0.5 (grain is on a 1/(32*N) uv grid, so this shifts which pixel falls in which grain cell).
  NOT RESCUED (flagged): the header says the octave "travels at 1/sqrt(2) the phase speed" but `phase2` uses omega/sqrt(2) with
     wavenumber 2k, i.e. phase speed 0.354 c (deep water would be 0.707 c: omega*sqrt(2)). Qualitatively dispersive either way; left
     alone (KEEP VERBATIM, a re-tune). After the first click the held-pointer fallback never returns (config.y does not fall back to 0):
     that is HEAD design.
