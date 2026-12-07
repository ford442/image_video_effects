# BRIEFS — chunk 11, fork f10 (x-ray-reveal, rain)

## Frame graph
- **x-ray-reveal**: single pass, image effect. HEAD A = writeTexture = ACES display RGBA (alpha = reveal mask). C never read;
  nothing else reads A (grep: no nextShader / multipassRegistry entry). Depth out = relief depth. No extraBuffer use
  (HEAD comment already notes the dead spring was removed). HEAD deterministic (two runs 0.0 %).
- **rain**: single pass, image effect. HEAD A = diagnostics (dropletAlpha, motionBlurStrength, mistLayer, finalAlpha), read by
  nothing. writeTexture = ACES display RGBA, alpha = finalAlpha (droplet/mist coverage). Depth out = mixed rain depth.
  No extraBuffer. HEAD deterministic. "rain" appears in other JSONs only as a tag.

## x-ray-reveal — Idea Cards
**Idea 6 (C read): image-intensifier lag.** A fluoroscopy screen/intensifier phosphor keeps glowing after the beam leaves:
when the collimated field moves, the plate where it just was keeps showing a fading x-ray image. State, not colour:
A.r = held field exposure = max(mask, prev·exp(−dt/0.2 s)); only the deficit (held − mask) mixes the (current, recomputed)
x-ray plate into the composite. Per-texel `textureLoad(dataTextureC, coord, 0)`. Valid only with tag in (-203,-202] and
dt ≤ 0.5 s. A still lens: deficit 0 → identical to HEAD.
**Idea 7 (same read): recursive-filter mottle settling.** Real fluoroscopes run a recursive temporal filter: while the field
sits still, frames integrate and quantum mottle drops by ~1/√N; when the field moves, the filter resets and mottle flares.
A.g = dwell time (s), reset by field change |mask − prevMask| (A.b = raw mask). Mottle × mix(1, 0.5, smoothstep(0, 0.6, dwell)).
Admission: not on the ledger (no SATURATED row); domain-native (fluoroscopy). §12.1: subject = x-ray plate; the read holds
exposure/dwell of the plate, never photo colour → cannot smear a still photo.

## rain — Idea Cards
**Idea 4 (C read): drying wet track.** A drop running down leaves a film of water that evaporates: A.r = held wetness =
max(dropletAlpha·k, prev·exp(−dt/τ)), τ ≈ 0.35 s; deficit (held − now) darkens/saturates the photo slightly (wet surfaces
look darker and richer) after ACES, display space, gain ≤ 0.4. Same-texel `textureLoad(dataTextureC, coord, 0)`.
Tag band (-204,-203], clock in A.g. Static photo + no rain → nothing; the track lives only on the rain's own moving layer.
**Idea 5: beaded drop head.** Streaks are cylinders, but a running drop carries a round bead at its leading (lower) end:
a small aspect-correct circle at the head adds a bright rim glint and a stronger lens offset. Measured alone at defaults.
Admission: wet-edge (12) is not saturated and is a different idea (edge darkening of paint); no SATURATED rows used.

## A packing (new)
- x-ray-reveal: (heldField, dwell, rawMask, −202 − 0.99·fract(t/8)); writeTexture keeps HEAD RGBA.
- rain: (heldWet, 0, 0, −203 − 0.99·fract(t/8)); writeTexture keeps HEAD RGBA (finalAlpha). Old diagnostics dropped (unread).
