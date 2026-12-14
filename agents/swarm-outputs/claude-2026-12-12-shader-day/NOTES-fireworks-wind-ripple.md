# Notes: gen-fireworks-wind-ripple re-upgrade (2026-12-14)

Card: `BRIEFS-fireworks-wind-ripple.md`.

## Kept verbatim
Every earlier idea, the mouse shell, the four saved params (byte-exact; JSON only gained words
in `description`), ACES.

## Ideas in the diff
- Idea 5: `shockLight` summed in the refraction loop, `shockFlare` / `shockHot` on the primary
  star glow and colour.
- Idea 6: the `topY` ribbon block after the ascent glow.

## Rescues in the diff
- R1: the trail block at the end (`fresh`, `trail`, screen blend).
- R2: `df` in `sparkPosWind`; the gust-band estimate `estP` follows the same curve.

## Sliders (edit, JSON min to max, 224 px, 8 frames at t = 604.5, % of pixels moving > 2 %)
Wind Energy 40.3, Ripple Sensitivity 0.0 (it acts only on clicks; the sweep had none; a held
click at 384 px shows the flare), Trail Length 21.6, Color Drift 42.2.

## Cost
lavapipe, 224 px, strip from t = 600: HEAD 83.9 ms, edit 89.2 ms (about 1.06 x).

## Proof limits
Software GPU only; nan = 0. The advection offset is in pixels, so trails look longer in the
small test renders than on a full-size canvas; checked at 384 and 512 px too. Real-GPU look
and the feel of the shorter trails at 60 fps still need a look in the app.
