# BRIEFS — chunk 8, fork f4 (scan-slice, steampunk-gear-lens)

## scan-slice (band (-131,-130], tag -130.5)
Frame graph: single pass, image source. HEAD A = linear finalColor + semantic alpha (no ACES); writeTexture = ACES display +
same alpha; depth = source depth at sampleUV (pass-through, 0 = near). Not in multipassRegistry, no nextShader chain, no C read.
HEAD checklist: spring state in extraBuffer[133..138] — those slots are zeroed every frame (§3b), so the spring never engages
(center = raw mouse every frame). Open call, not fixed (springs are not an upgrade).

Idea Card — **scan-lamp wake** (C read). A line scanner's slit is lit by a cold-cathode lamp; the phosphor-coated lamp glow
does not stop the instant the bar moves on. A holds the lamp line (HEAD's `edge` = maxBand⁸; first try held maxBand and showed 0 % at defaults) as
held = max(now, prev·exp(−dt/0.4 s)); only the deficit (held − now) is drawn, after ACES, as a cyan lamp tint on writeTexture.
The slice bank oscillates (sin(time·0.6+i)) and bass changes the slice count, so it is visible at defaults. Validity: tag in band
and dt ≤ 0.5 s, else history = now (no fade-in, no latch). Cost: one per-texel textureLoad.

Idea Card — **line-sensor fixed-pattern streaks**. A slit camera records each row with the same sensor pixel for the whole
exposure, so per-pixel gain mismatch (PRNU) becomes horizontal streaks across the recorded slice. Inside the slice only:
sliceCol × (1 + 0.07·(hash(row) − 0.5)·2). Fixed pattern (no time) → no strobe.

§12.1: subject = slit scanner; both ideas are mechanisms of a slit scanner; neither re-tunes HEAD's Ideas.
Formula admission: exp decay + hash gain; no SATURATED rows.

## steampunk-gear-lens (band (-132,-131], tag -131.5)
Frame graph: single pass, image source. HEAD A = linear display RGBA (alpha = gear presence semantic); writeTexture = ACES +
alpha; depth = source depth + relief (relief raises the value → farther under "0 = near": inverted-depth open call, not fixed).
Same dead extraBuffer spring (open call). No chain, no registry, no C read.

Idea Card — **tooth persistence blur** (C read). A spinning or dragged brass gear smears its bright teeth/rim on the eye
(persistence of vision): A holds the brass rim luminance (rim·toothLight + flare) as max(now, prev·exp(−dt/0.12 s)); the deficit
is drawn after ACES in brass colour. Rotation comes from clicks (mechanical kick), the Speed slider and bass; drag moves the rim.
Validity as above. Per-texel textureLoad.

Idea Card — **loupe lateral colour**. A single-element brass loupe has lateral chromatic aberration: red magnifies a touch less
than blue, so colour fringes grow toward the rim. Inside the lens only, R and B sample at p_barrel scaled by (1 ∓ 0.03·rho²)
(relative to G; G keeps HEAD's sample) → neutral centre, fringe at the rim, neutral subject stays neutral away from edges.

§12.1: subject = brass gear loupe; both ideas are loupe/gear mechanisms. Formula admission: exp decay; fixed per-channel
magnification ratio (not a Cauchy fit).
