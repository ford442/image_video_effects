# BRIEFS — chunk 11, fork f6 (hybrid-spectral-sorting, gamma-ray-burst)

## hybrid-spectral-sorting — band (-195,-194]
Frame graph: single pass. A = ACES display RGBA (copy of writeTexture), read by nothing; alpha = luma/band-energy
translucency; depth = input depth × (1 − 0.2·bandEnergy). No chain (`grep` hits only a chunks_used note in
hybrid-spectral-decomposed.json, no runtime link). C = previous A (never read at HEAD).
HEAD: deterministic (two moving-pointer runs 0.0 %). N vs N−1 62 % px >1/255 (bandEnergy = fbm(time) animates every band).

Idea Card 5 — **peak-hold band caps** (C read). Subject: a spectrum analyser. Its bars rise instantly and their peak
markers fall back slowly (peak-hold ballistics). The per-band energy is row-uniform, so the held peak lives in one texel
per row: `textureLoad(dataTextureC, vec2(0, y), 0)`, A.r = held peak, A.a = tag + clock. held = max(now,
prev·exp(−dt/τ)), τ ≈ 0.35 s, valid only with the tag in band and dt ≤ 0.5 s. Only the deficit (held − now) is drawn:
a thin cap just inside the band gutter in the band's spectral colour, after ACES, writeTexture only. A still photo
stays sharp: the state is a scalar, never colour.
Idea Card 6 — **Hann-window bin profile.** Each analyser bin has a raised-cosine window, so the spectral tint is
strongest mid-band and tapers to the band edges (weight 2·hann, area-average 1, so the overall tint stays the same).
§12.1: native (spectral analysis), not a mode switch, no new params, no SATURATED formula.

## gamma-ray-burst — band (-196,-195]
Frame graph: single pass. A = diagnostic (burst, dopplerBeaming, magneticSpiral, alpha), read by nothing; writeTexture
is ACES display RGBA; alpha = extinction-weighted jet intensity; depth = input + 0.08·jetIntensity. No chain.
HEAD extraBuffer[133..138] pointer spring: zeroed every frame; two identical moving-pointer HEAD runs are 0.0 %
different → dead but deterministic → open call, not a rescue.

Idea Card 3 — **GRB afterglow** (C read). Subject: a gamma-ray burst's prompt flash is followed by a fading afterglow
that reddens as the shocked shell cools. Per texel `textureLoad(dataTextureC, coord, 0)`: A.r = held burst emission,
max(now, prev·exp(−dt/τ)), τ ≈ 0.35 s, valid only with the tag in band and dt ≤ 0.5 s. Only the deficit is drawn,
after ACES, writeTexture only, in a colour that goes from warm white to deep red as the remnant ages (ratio
deficit/held). The rotating spiral wings, a moving pointer and bass/click bursts leave a cooling trail; a still frame
with no burst motion adds nothing.
Idea Card 4 — **counter-jet de-boosting.** A bipolar jet: the approaching side (screen up) is Doppler-boosted and the
receding counter-jet dimmed. Wing emission × (1 + 0.4·cos(angle − axis)); angle-average 1, so the total stays.
§12.1: native (relativistic jets), no new params, no SATURATED formula.
