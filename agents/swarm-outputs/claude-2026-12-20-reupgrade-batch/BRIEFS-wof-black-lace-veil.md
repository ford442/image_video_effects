# Idea Card: gen-wof-black-lace-veil (2026-12-20, written before the WGSL edit)

HEAD render (SwiftShader, 384 px, t = 4, defaults, guard off): meanL 0.051 stand-in / 0.249 over a photo, nan 0, frameMs 29 / 24. Healthy; §3b found no defect (atan2 only under integer multiples, `normalize` is guarded, gust is a closed form of t and the click stamp). RESCUES: none.

```
SHADER: gen-wof-black-lace-veil
IDENTITY (one sentence): a sheer black lace veil hung from the top of the cast footage — hex tulle, rosettes with eyelets and jet beads, scroll vines, a scalloped corded hem — that sways, pleats, takes a gust down its length and lifts its hem, casts a lace shadow, and catches warm porch / cyan laser sheen on its threads.
KEEP VERBATIM: 4 saved params and roles (Lace, Length, Billow, Face Radius default 0 = off); `_wof.wgsl` face guard (ellipse parked in A texel (0,0), parked by holding the pointer while on, lace trim around the opening, clicks stop sending gusts while on); segment drop envelope (gust at 0.7 of each 10 s, click gust, hem lift); veilLace layers; veilDrape sway / pleat / gust / pointer brush; hem, picots; lace shadow on the footage; ACES on the added light only, clamped to 8; the procedural stand-in portrait; inside the guard the output is the source exactly; A packing display RGBA with texel (0,0) = face centre.
MECHANISM INTERROGATION:
  tactic 3 (promote an intermediate): `lace.x` and `shadowLace` are two samples of the same pattern a few pixels apart; their difference is a thread's lit edge, a rim, for free.
  tactic 2: backlit lace shows bright rims on the filaments the light grazes; coloured stage light that crosses lace is cut by the thread pattern (lace is a gobo), and silk under tension throws ripples from where it is struck.
  tactic 6: nothing needed from C beyond the guard texel.
ADD (3 native ideas):
  1. Backlight laser rim along the filaments — a cyan laser sheet (a slow tilted sweep, ~22 s) crosses the veil and the thread edges it grazes (`lace.x − shadowLace`, no extra lace evaluation) catch a hot rim; on the drop the same rim flares along the gust front (the existing `gustWave` shape), so the segment hit and a click flash the veil's filaments as the hem lifts. Domain-native: rim light on thin filaments, tied to the effect's own drop envelope.
  2. Silk tension ripples — a click throws a damped travelling ring through the cloth from the point struck (fold height, so it warps the lace and moves the sheen), and a held pointer pulls radial tension creases around the fingertip. Both stop while the face guard is on, as the gusts do. Zero at rest. Domain-native.
  3. Crimson / cyan stage-gel bleed on bass hits — on a bass hit the thread sheen shifts to the stage gels and a wash of the same gel falls through the lace holes onto the footage, cut by the thread pattern (`1 − shadowLace`, so the lace acts as a gobo), crimson one side, cyan the other. Zero in silence. Domain-native.
FORBID on this file: new springs or extraBuffer state, IQ palettes, a second lace layer, particles, changing the lace pattern / hem / drape, re-tuning the gust or the guard, any change that touches the source inside the guard, tone-mapping the footage.
A PACKING: display RGBA with texel (0,0) = (0, 0, face centre) — unchanged.
PARAMS: no new params (no free uniform slot). Idea 1 rides Lace opacity and the existing drop envelope, 2 rides clicks / held pointer, 3 rides audio. Ideas 2 and 3 are zero at rest and in silence; idea 1 is a modest ambient sweep.
```
