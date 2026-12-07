# BRIEFS — chunk 9, fork f4 (film-cross-process, bismuth-crystallizer)

## film-cross-process (band (-151,-150], tag -150 − 0.99·fract(t/8))
Frame graph: single pass, image source → per-channel S-curves, skew, shadow teal, grain, vignette, XPro highlight crossover,
enlarger lens + click rings → ACES display RGBA to writeTexture. HEAD wrote the same display RGBA to A; nothing read C.
Alpha = semantic (source alpha + cross luma + bass); depth = pass-through. Not in multipassRegistry, no nextShader chain.
HEAD spring state lives in extraBuffer[133..138] (zeroed each frame) → spring is dead but deterministic (every workgroup
starts at rawMouse with vel 0) → open call, not a rescue.

Idea Card — **dye-layer development lag** (C read). Subject: colour film has three stacked emulsion layers that form dye at
different rates; on moving content the red record (bottom cyan-forming layer) trails, magenta less, yellow (top) not at all.
State: A.rgb = lagged dye densities AFTER the curves/skew/teal (the film's dye image, bounded 0..1) and BEFORE grain, so the
per-frame grain is never smeared and a still photo converges to HEAD exactly. τ = (0.10, 0.05, 0) s real time; tag/clock
in A.a; dt ≤ 0.5 s; history clamped to live ± 0.3 so cuts snap. Formula family: per-channel exponential lag (not saturated).
Note: history is mixed in dye-density space (bounded 0..1, pre-ACES). These are not HDR scene values — the grade clamps
every channel to [0,1] before this point — so the read cannot run away.

Idea Card — **edge-fog light piping** (replaces a first-draft "bromide drag", which needed 1–2 extra source taps and
timed 1.28–1.57x on this very cheap shader). Stray light pipes along the film base from the rebate and fogs the long frame
edges warm orange-magenta, strongest at the border and gone 7 % in, with a slow wave along the edge. ALU only.

## bismuth-crystallizer (band (-152,-151], tag -151.5)
Frame graph: single pass, hopper-crystal terraces centred on the mouse, rotating at 0.2 rad/s; iridescence + metal Fresnel
mix over the image → ACES display to writeTexture; HEAD copied display RGBA into A, never read. Alpha = semantic
transmission; depth = pass-through. Not chained.

Idea Card — **fresh-oxide wake** (C read). As the crystal turns (or is dragged), the bright terrace lip moves on; the metal it
just exposed flashes the first thin-oxide colour (straw-gold) and fades as the film thickens. State: A = (held lip, clock
mod 8 s, 0, tag). held = max(rimNow, prev·exp(−dt/0.22 s)); deficit drawn after ACES as straw-gold at gain 0.4·mix. Single per-texel read.

Idea Card — **growth striations**. Hopper faces carry fine growth bands parallel to the step; a gentle ±6 % brightness
ripple across each terrace face (between riser and well), ALU only. thin-film / fresnel are SATURATED, so neither is used
for the new ideas.
