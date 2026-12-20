# Idea Card: gen-wof-deadpan-pizza-freeze (2026-12-20, written before the WGSL edit)

HEAD render (SwiftShader, 384 px, t = 4, defaults, guard off): meanL 0.103 stand-in / 0.523 over a photo, meanA 0.32 / 0.56 (alpha is semantic coverage by design), nan 0, frameMs 14 / 19. Healthy; §3b found no defect (the snap logic is C-read with exact `textureLoad`, hit is a closed form, `faceC` follows the pointer only while held). RESCUES: none.

```
SHADER: gen-wof-deadpan-pizza-freeze
IDENTITY (one sentence): a deadpan freeze-frame gag: the plate (the bound picture, or a delivery guy with a pizza box) is snapped at the start of each 10 s segment and held still while a porch light, orbiting ticks, motes and a hit flash keep moving around it.
KEEP VERBATIM: 4 saved params and roles (Hold = snap persistence / recapture, Spectacle = amount of moving light, Decay = tail length and mote size, Face Radius default 0 = off); the snap / refresh logic (`prev.a`, hold < 0.42, phase < 0.02) and the held plate; the guard (ellipse follows the pointer while it is down, rim line when on); porch lamp, ring + ticks, motes, hit ray; the hit envelope (clicks via `dropFromClicks` + segment drop at 0.68); ACES on the output only; alpha; depth; A packing: rgb = held plate (pre-ACES), a = 1 once captured, texel (0,0) = (face centre xy, init flag, 0).
MECHANISM INTERROGATION:
  tactic 2: a held frame is an exposure of one instant; the natural counter-device is a slit that lets a thin strip of time through (slit-scan / time-slice), and a freeze that "snaps" shows as fracture lines and a flash.
  tactic 3: `hit` is an envelope but the file never keeps the hit's age; the age (segment drop or newest click) gives a growth front for free.
  tactic 5: the gag is stillness against a world that keeps moving, so the world needs its own motion cues, audio-driven, kept off the subject.
  tactic 6: the held plate in C is the thing to refract / displace for a fracture, never to modify (A keeps the undisplaced plate).
ADD (4 native ideas):
  1. Slit-scan laser pass — once per segment (phase 0.08 → 0.62, before the hit) a neon scan line sweeps down the held frame; a thin slit around it shows the live frame in place of the held plate (so on a moving source a strip of time runs across the freeze; on the stand-in the guy is shown at a swaying pose in the slit). Cyan-white core, magenta halo. Domain-native (time-slice).
  2. Freeze fractures — at the hit, ice cracks run out from the subject along jittered radial lines (even wedge count, per-line wobble, so no seam) with a growth front from the hit age; the wedges between them shift the held plate by a few texels for display only (a shard slide), so the plate looks fractured while A stores it undisplaced. Multiplied by the face guard, so the ellipse is never displaced or cracked. Domain-native.
  3. Comic freeze-snap flash — on each hit, a short cold flash (decay ~0.1 s, peak luma +0.3 so it is not a full-frame strobe), a burst of speed lines and a shock ring that expands from the subject. Clicks and the segment hit both trigger it; zero at rest. Domain-native.
  4. Background chaos on the audio — the world moves while the subject does not: bands of neon light streaks race across the background at bass / treble level, masked away from the subject (an ellipse anchored on the face-centre marker, so it follows the Face Radius ellipse when parked). Zero in silence. §12.9K band-to-scale mapping (bass → wide slow lanes, treble → fine fast ones).
FORBID on this file: new springs or extraBuffer state, changing the snap logic or what A stores for the plate, IQ palettes, Cauchy / Beer-Lambert rows, anything displacing or lighting inside the face ellipse, a strobing full-frame flash.
A PACKING: unchanged — rgb = held plate (pre-ACES, undisplaced), a = captured flag, texel (0,0) = (face centre, 1, 0). Shard slide and every spectacle layer are display only and never stored.
PARAMS: no new params (no free uniform slot). Every new layer is multiplied by Spectacle and the face guard; 1 rides the segment clock, 2 and 3 ride `hit` (Decay lengthens their tails), 4 rides audio (zero in silence).
```
