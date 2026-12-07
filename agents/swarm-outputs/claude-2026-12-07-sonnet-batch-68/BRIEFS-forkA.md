# BRIEFS — fork A (written before any WGSL edit)

Files: `chronos-brush-explosion`, `cursor-aura-explosion` (twins; both image-input, pointer maps directly, nothing flipped).
Both were upgraded 2026-11-01 and 2026-12-06 (sonnet/batch-66). Everything in their `Ideas:` / `REPAIR:` lines is KEEP VERBATIM.
Headline need of this batch: `plasmaBuffer[` reads at HEAD = 0 in both. So: native audio + 2 new native ideas each.
Notes of the previous pass read: `/root/iv-sonnet-batch-66/agents/swarm-outputs/claude-2026-12-06-sonnet-batch-66/{BRIEFS,NOTES}-forkC.md`.

## HEAD, as rendered (SwiftShader, 384 sq, SRC=img, JSON defaults, 40 frames / 4 s; `/dev/shm/r68/<id>/head_*.png`)
- chronos, stroke held 0.2 -> 0.7 at y 0.5: meanL .503, stdL .177, meanA .075, nan 0. A pill-shaped stroke whose interior is a prism channel
  scramble (green / pink / yellow swirls) with a pale rim and a cyan tail at the start. Outside the stroke the picture is the source.
- aura, pointer parked at (0.5, 0.5): meanL .504, stdL .158, meanA 1.0, nan 0. A disc of scrambled colour, a magenta primary ring,
  a pale green second bow just outside, two white sundog cores on the ring at 9 and 3 o'clock.
- Known from batch 66 and not touched here: aura's prism deflection `k/dist` is huge (a channel scramble, not a fringe); the ripple
  shock `dir` is a corrected-space vector added in uv (mild skew); chronos frozen == live on a static still, so a frozen stroke is
  only visible through its prism and rim.

### §3b checklist on both (HEAD)
1 seams: none new (rings are radial, palette is cosine so `fract` wraps are seamless). 2 strobe: `sin(time*3)*0.02` radius breath
(0.48 Hz) and the ring hue drift are slow; nothing full-frame. 3 NaN: `normalize` is behind `select(.., rDist > 0.001)`, `prismDisplace`
guards `dist` with `max`; render nan = 0. 4 pointer: image-input mapping is right; off-canvas (-1,-1) gives no brush / no aura
(exp and smoothstep tails are ~0 at that distance, checked by hand for the sundog Gaussians). 5 n/a. 6 time: only constant-rate
`time * k`; no audio, no slider multiplies time. 7 dead inputs: no `extraBuffer` state, no `plasmaBuffer[1..]`, `config.y` is the ripple
count (documented) not audio. 8 texel-centre uv already repaired. 9 alpha is semantic in both; ACES on display only (chronos A is raw
freeze RGBA, aura A is the ACES display and C is unread).
=> No new rescue needed. This is an idea + audio pass.

---

## chronos-brush-explosion

SHADER: chronos-brush-explosion
IDENTITY: a time-freeze brush. Hold and drag: the photo under the brush is frozen into C, the stroke thaws at the Decay rate, its thawing
rim splits into a prism around the pointer, meltwater bends the picture along the thaw edge, a stroke that dwelt is frozen deeper, clicks
send chromatic rings through the frozen canvas.
KEEP VERBATIM: brush mask + hold gate, `mix(0.9, 1.0, decay)` thaw rate, rim thaw `mix(1, 0.90, rim)`, rim prism share, 3 prism taps,
ripple block (30 / 2.5 s / 0.05 / hold x2.5), `frozenAt` exact C loads, the live-fallback `mix(live, frozen, smoothstep(a_tap))`, edge
saturation boost, spectral glow, meniscus (slope of C.a), freeze depth (cap 4), semantic alpha, depth pass-through,
A = raw freeze RGBA (rgb frozen photo, a coverage and depth), ACES on writeTexture only. REPAIR terms R1-R4 of batch 66.

AUDIO (floor, written in this effect's nouns; every mapping is a bounded offset, silence = HEAD):
  - bass HOLDS TIME: the thaw rate is `mix(0.9, 1.0, clamp(decay + 0.30 * bass, 0, 1))`. The kick freezes the thaw for a moment, so a
    stroke outlives the beat it was drawn on and then melts between beats. Decay slider keeps its role (it sets the base rate).
  - mids SLOSH THE MELTWATER: the meniscus offset (slope of coverage, Idea 3) is scaled by `1 + 1.6 * mid`: the film of meltwater on the
    thaw edge is shaken by the body of the sound.
  - treble SHIVERS THE SHARDS: the fracture shards of Idea 5 are shifted by up to `(1 + 1.5 * treble)` x their rest offset: ice
    chattering at the high end. (Nothing happens to a stroke that never got deep; that is the honest reading of "treble = finest detail".)

ADD (2 new, findable by `// ── Idea 5` and `// ── Idea 6`):
  5. FRACTURE SHARDS IN THE DEEP FREEZE (§12.9G Voronoi cell walls; only 3x3 F1/F2, no new state). Idea 4 already stores a freeze DEPTH in C.a
     (1..4) under dwell. Where that depth is above 1 the frozen layer cracks into shards (cell size ~ 1/16 of the frame height): each shard
     of the FROZEN taps is shifted a couple of pixels by its own hash, and the cell walls show as a pale cold seam. `deep = smoothstep(1,
     2.4, a)`, so a flick stays clean and a slow stroke or a held click cracks, then heals as the depth thaws. Display only: A is not
     touched. Why on THIS effect: depth-under-dwell is the file's own quantity and nothing in the picture used it above 1 except the tail length.
  6. STALE-FRAME CHILL. `frozen - live` is the one intermediate the file computes and throws away: it is exactly how far the held frame has
     fallen behind the live scene. A frozen region that is out of sync with the picture under it takes a cool, slightly desaturated cast in
     proportion to that lag (`mix(color, luma * (0.80, 0.93, 1.10), 0.45 * lag)`). On a static still the lag is 0 (picture = HEAD); on video
     a held stroke visibly "ages" as the live scene moves on. Why on THIS effect: it makes the freeze legible (open call b of batch 66).
FORBID: a second dispersion row, ghosts, springs, new ripple fronts, a particle shatter, Beer-Lambert ice absorption (saturated row).
A PACKING: raw freeze RGBA unchanged (rgb frozen photo, a coverage / depth <= 4). The bass hold changes only the multiplier applied
before the store; nothing from audio or the new ideas is written beyond that.

§12.1 interrogation
1. Kernel: freeze = copy under a disc, thaw = decay of C.a. The next-better thaw is one the music can hold; the next-better "deep" freeze is
   one that visibly cracks.
2. Physics one step: thick ice cracks into plates that refract each seam; a lagging photo looks old/cold. (Both a real ice or film technician would name.)
3. Intermediates thrown away: `canvasState.a` above 1 (only used to lengthen a tail); `frozen - live` per channel.
6. History: C read as raw freeze RGBA, no new channel, no extraBuffer.
Admission (§12.4): shards consume C.a depth + uv; chill consumes the taps already loaded. No new solver, binding, state or spring.
Deletion test: remove either idea -> exactly the HEAD effect; keep only either -> not a freeze brush.
Cost note: shard field is 9 hash cells inside `if (deep > 0.002)`; the chill is a handful of ALU ops on loaded taps.

---

## cursor-aura-explosion

SHADER: cursor-aura-explosion
IDENTITY: a glowing cursor aura that is a prism: a disc round the pointer where R/G/B come from different places, a cosine-palette ring on
its edge, a second reversed bow with Alexander's dark band, sundogs on the ring, a core that spends the photo, click shock rings.
KEEP VERBATIM: breathing radius `x*0.5 + sin(time*3)*0.02`, mask, limb dispersion, 3 taps, ripple block (30 / 2.5 s / 0.03 / hold),
edge high-pass, mix 0.6 / saturation 1.5, ring + `ringHue = fract(dist*5 + time*0.5)`, secondary bow + Alexander band (Idea 3), sundogs
(Idea 4), core + violet glow (Idea 2), alpha structure, depth pass-through, A = ACES display RGBA (C unread).

AUDIO (floor; different mapping from chronos on purpose):
  - bass SWELLS THE AURA: `currentRadius += 0.04 * bass * smoothstep(0.02, 0.08, radius)`. The disc, the ring, both bows, the sundogs and
    the new arc all sit on `currentRadius`, so the whole halo breathes out on the kick; gated so Radius = 0 stays an empty aura.
  - mids ANSWER IN THE SECOND BOW: the reversed bow brightens (`x (1 + 1.0 * mid)`) and Alexander's band deepens (`x (1 + 0.8 * mid)`).
  - treble GLITTERS THE ICE: fine hash cells twinkling on a slow per-cell phase, multiplied into the sundog tails, the parhelic circle and
    the tangent arc (the ice-crystal features), `x treble`. Not a full-frame term, no per-frame hash re-roll.

ADD (2 new, findable by `// ── Idea 5` and `// ── Idea 6`):
  5. PARHELIC CIRCLE. The faint white horizontal band that a real sundog display draws through the sun and both sundogs and on across the
     sky. The sundog tails of Idea 4 already run outward along the horizon; this is the line that connects them to the cursor and the rest
     of the frame: `exp(-0.5 (dy / 0.006)^2) * exp(-|dx| / 0.55)`, weaker inside the ring. Domain-native (halo optics), no §12 claim.
  6. UPPER TANGENT ARC. The bright wings that sit on top of a 22-degree halo: a parabola `y = R + 1.2 x^2 / R` tangent to the ring at its top
     point, sharp on its inner (red) edge, tailing outward to blue-white, wings fading out by |x| = R. It sits on `currentRadius`, so Radius
     and the bass swell move it. Domain-native (halo optics), no §12 claim.
FORBID: another dispersion tap, thin-film, Fresnel, ghosts, springs, more ripple rings, a new palette for the existing ring, a lens flare.
A PACKING: ACES display RGBA (unchanged); C unread.

§12.1 interrogation
1. Kernel: the aura is "ring + prism disc"; batch 66 made the ring a two-bow rainbow and added the sundogs. The ice-halo family those sundogs
   belong to has two more members a technician would name: the parhelic circle and the tangent arcs.
2. Physics one step: sundogs without the line they are strung on, and a 22-degree halo without its top arcs, are an incomplete halo display.
3. Intermediates: `sdAcross` (height above the horizon through the cursor) and `bowR` / `dist` already exist and parametrise both.
5. Device artifacts (atmospheric optics): parhelic circle, upper tangent arc, supernumerary bows; the first two chosen (visible at defaults, cheap).
6. History: none used, none added.
Admission: both consume quantities that exist (`sdAcross`, `uvCorrected`, `mouseCorrected`, `bowR`, `intensity`, `bowGate`). Deletion test passes.

## Batch de-duplication note (fork A)
No §12 row is claimed twice; chronos names §12.9G Voronoi walls, aura names none (domain-native). Audio roles per band differ in every band:
bass = thaw hold (time) vs radius swell (space); mids = meltwater slosh vs second bow; treble = shard shiver vs ice glitter. None of the
saturated rows (cauchy, beer-lambert, flare-ghosts, fresnel, ripple-front, inverse-square, spring, sdf-curvature, domain-twist, step-ao,
thin-film, orbit-trap) is used.

---

## Addendum — changes made while implementing (cards above were written first and are not rewritten)
- chronos, treble: the first render showed the shard shiver alone moves 0.00 % of the frame on a smooth photo (a 2-5 px shift of a
  gradient is invisible). Treble now ALSO flares the seams (`seam light x (1 + 1.2 treble)`). Same band, same noun (the fracture network
  answers the high end); not a new idea.
- chronos, Idea 6: the lag is read at the un-shifted G tap (`fzG0` vs the live pixel there), not from the shard-shifted taps, otherwise the
  shards of Idea 5 would read as "stale" wherever the photo has an edge. The live G read became a whole-pixel read (`liveGrgb`), so the
  cost is one extra C load only inside the deep freeze.
- aura, bass: the HEAD ring hue is `fract(dist * 5 + ...)`, a function of radius, so a swell recoloured the rings on every kick
  (magenta -> cyan at bass .8). `swell` is now subtracted inside both ring hues: a kick moves the rings and does not recolour them. At
  silence `swell = 0` and the expression is HEAD's.
- No idea was dropped. No new rescue was needed (see the §3b checklist above).
