# Notes: gen-fireworks-audio-symphony re-upgrade (2026-12-14)

Card: `BRIEFS-fireworks-audio-symphony.md`.

## Kept verbatim
Every earlier idea, the mouse shell, the four saved params (byte-exact; JSON only gained words
in `description`), ACES, the existing latch texels (0..5,0) and the bass envelope at (6,0).

## Ideas in the diff
- Idea 1: `octaveBand()`, the `specX` latch texels (10+2s, 11+2s), `shapeLo/shapeHi`,
  `silhouette()` on primary star speed. Orientation is `acos(dir.y)`, so the bass end sits at
  the bottom of the burst (checked with a synthetic bass-only and treble-only spectrum).
- Idea 2: the `h = 2, 3` pistil loop with `midShare` / `airShare` from the latched spectrum.

## Rescues in the diff
- R1: `sparkPos` uses `reach = 1 - exp(-(2.6 + drag 4) t)`.
- R2: `shellCount = 4.4 + zoom.x * 2.6`, eight shell slots with `shellGate`, fixed
  `baseCycle = 2.553` (HEAD's cycle at the 0.6 default), `latchX()` maps slots 6 and 7 to
  texels 7 and 8 so the bass envelope at (6,0) is untouched.

## Sliders (edit, JSON min to max, 224 px, 8 frames at t = 604.5, % of pixels moving > 2 %)
Launch Density 3.4, Bass Drive 32.3, Mids Layering 1.1, Treble Sparkle 0.0 (the treble layer
only runs above a treble level the test audio did not reach; it is HEAD's code, unchanged).

## Cost
lavapipe, 224 px, 90 frames from t = 607.5, flat spectrum: HEAD 63.7 ms, edit 77.3 ms
(about 1.2 x). A per-shell bounding disc skips the primary and pistil loops for pixels well
outside the burst (0.25 beyond, where a star's glow tail is under 1e-4); the output is
bit-identical with and without it.

## Proof limits
Software GPU only; nan = 0 in every run. Real-GPU frame cost and how strongly the shapes read
with real music still need a look in the app.
