# BRIEFS — fork f6 (opus/cload-sweep-1)

## gen-magnetic-storm
FRAME GRAPH: single pass. A = ACES display RGB + alpha (luma·0.55 + field line + corona + aurora + shock, ×click burst), identical
to writeTexture. Depth = 1 - pole_dist·0.4 (near = 1, HEAD convention kept). HEAD never reads C. No chain (grep: own JSON only;
not in multipassRegistry). C = previous display frame (ACES space).
HEAD render (384², 40 fr, defaults, centre pole): curl field-line bands, pole corona, auroral oval with substorm surge, belt,
magnetopause; meanL 0.402, no NaN; T0=600 + loud audio meanL 0.464, no NaN.
IDENTITY: curl-noise magnetic field lines round a mouse pole with a full magnetosphere / aurora set.
KEEP VERBATIM: all 10 header ideas (+ 2026-11-29 rescues), sliders, ACES display packing, alpha recipe, pole/ripple y flip.
ADD:
 11. Westward-surge afterglow (THE READ) — after a substorm surge passes, the aurora it lit does not go dark at once: 557.7 nm
     green (0.7 s lifetime) quenches first, the 630 nm oxygen red (~110 s) lingers, so the surge leaves a reddening trail behind
     it round the oval. Exact `textureLoad(dataTextureC, c, 0)` at the pixel ROTATED BACK round the pole by a small fixed angle
     (the surge travels to +θ, so history is advected along the oval), clamped in-bounds. Only aurora-hued history counts
     (max(G,R) − B, so cyan field lines, white flares and a foreign/magenta C are rejected), only in the auroral zone, decayed
     per channel (R 0.93, G 0.80, B 0.86), capped at 1.5·now + 0.05 and combined with max() in display space → cannot darken,
     bounded gain < 1, zero C = no-op, static frame = no change.
 12. Transpolar (theta) arc — a sun-aligned auroral arc bridging the polar cap inside the oval from the day side to the night
     side, drifting slowly dawn↔dusk (mids nudge it by a bounded offset); beaded, pale green-white, Storm Power brightens it.
     Native: theta aurora is the polar-cap aurora of a northward-IMF magnetosphere, the one auroral form this file lacks.
FORBID: generic full-frame trails, spring cursor, ripple rings (shock fronts already native), IQ palette.
FORMULA ADMISSION: domain-native; no §12.2 claim. (11 is a §12.9 I per-channel-lag variant, not SATURATED.)
RESCUES: none found (HEAD defaults / T0=600 / loud audio clean).
A PACKING: ACES display RGBA in A (unchanged); now read back as display colour.

## vhs-chroma-bleed
FRAME GRAPH: single pass, image input. A = ACES display RGB + source alpha (= writeTexture). Depth passes through the source
depth. HEAD never reads C. No chain. C = previous display frame.
HEAD render (SRC=img, 384², 40 fr, defaults 0.5,0.2,0.3,1): photo with colour-under bleed, mistracking bar + FM snow, dropout
rows, head-switch band; meanL 0.437, meanA 1, no NaN. T0=600 loud: 0.425, no NaN.
IDENTITY: a VHS playback of the input photo/video: soft late chroma, tracking faults, tape noise.
KEEP VERBATIM: all 8 header ideas + 2026-11-28 rescue, sliders, sample geometry, display packing, source alpha.
ADD:
 9. Recursive chroma noise reducer (THE READ) — late VCRs/TBCs ran a field-recursive DNR on the colour-under chroma: where the
    picture is still, chroma is averaged with the previous field (chroma flicker from dropout rows / crawl settles, colour
    returns to a dropped row gradually), where it moves, a motion detector cuts the recursion — but below its threshold slow
    motion leaves the tell-tale lagging colour ghost. Exact `textureLoad(dataTextureC, coord, 0)`; motion = max(|ΔY|, |ΔCbCr|)
    against thresholds, k ≤ 0.55·(1 − motion), applied to CbCr ONLY (luma, grain and edges untouched) → a still photo stays
    sharp; zero C / foreign C (large ΔY or ΔC) = motion = pass-through; gain < 1.
 10. Luma streaking after highlights — FM luma's poor low-frequency response (DC-restore time constant) leaves a dark tail to
     the right of bright objects and a light tail after dark ones; 4 luma taps to the LEFT (exp-weighted, 3–28 px) give the
     line's recent mean, Y −= k·(mean − Y_local) on the side the tail falls; Chroma Shift scales the RF loading.
FORBID: CRT phosphor persistence (not VHS), generic trails, spring cursor.
FORMULA ADMISSION: 9 = §12.9 I motion mask from history (not SATURATED), domain-native framing; 10 domain-native, no row.
RESCUES: none found.
A PACKING: ACES display RGB + source alpha (unchanged; C now read as display colour).
