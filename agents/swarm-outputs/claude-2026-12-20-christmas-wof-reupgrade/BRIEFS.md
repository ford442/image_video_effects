# Idea Cards: Christmas + Weeks on Fire second pass (2026-12-20, written before any WGSL edit)

Four Dec 13 shader-day files, second pass. One rule holds for all four.

**Params:** there are no new params. The uniform has only `zoom_params.xyzw`, and every file already saves all four (`extra_params` has no engine wiring). So the four saved params stay byte-exact, and each new idea is driven by a slider the file already has, by audio, by the pointer or by existing state. Each idea scales to zero with its slider wherever that makes sense.

HEAD renders (SwiftShader minirender, 256 px, 30 frames to t = 3, defaults): all four compile, nan 0, verr null. Snowglobe meanL 0.207 (gen) / 0.293 (img); gingerbread 0.402 (t = 3) / 0.442 (T0 = 600); laser snake 0.094 / 0.412; porchlight duel 0.115 / 0.493. None blank or broken, so no rescue is needed before ideas.

---

```
SHADER: gen-snowglobe-refraction
IDENTITY (one sentence): the picture (or a moonlit village) inside a water-filled glass sphere on a wooden plinth, refracted like a lens, with flakes in seven depth layers and a drift you shake loose.
KEEP VERBATIM: sphere-lens refract() per channel to the mid plane; Schlick Fresnel + roomEnv + window glint; 7 flake layers (rigid per-layer swirl, curl drift, DOF); drift height field in A.g with angle of repose; shake energy E / airborne S / swirl state in A(0,0), A(1,0); 4 params and their roles; hybrid source probe; village fallback.
ADD (4 native ideas):
  1. Chromatic Fresnel rim dispersion: the per-channel IOR spread grows toward grazing incidence (1 - nz)^2, so the picture splits into rainbow fringes at the rim, and a thin spectral band sits just inside the rim highlight. It belongs because the globe is a dispersive water lens. HEAD has uniform 0.03 dispersion. Scales with Refraction, so 0 gives clean glass.
  2. Lens caustic on the table: the water ball focuses the room lamp (the same L as the glint) into a warm focal spot on the table beside the plinth, with a red-outside chromatic ring. Its sharpness follows the ball-lens focal length (IOR from Refraction). Shaking sloshes the water, so the spot defocuses, wobbles and breaks into flickering lobes with E. It belongs because a real snow globe throws exactly this caustic.
  3. Spindrift over the drift: fine powder skims along the drift surface and swirls off its crest. Driven by treble + mids (audio) and by shake energy; mids also erode the drift a little. Belongs: it is the existing drift, made audio-reactive.
  4. Drag-handed vortex: the shake vortex now turns the way you drag. The cross product of the pointer offset from the globe centre and the drag velocity sets a smoothed spin sign, kept in A(2,0).r. Clicks and bass keep the last handedness, and the default +1 is HEAD's direction.
FORBID on this file: spring cursors, ripple rings, IQ palettes, replacing the flake lattice, any new extraBuffer state.
A PACKING: existing raw state, never tone-mapped. A(0,0) and A(1,0) as HEAD; A(2,0).r = spin sign (new); A(x,y>=1).g = drift height.
RESCUES: none.
```

```
SHADER: gen-gingerbread-sdf-village
IDENTITY (one sentence): a raymarched gingerbread village on moonlit snow around a frosted tree, warm candy-glass windows, icing roofs with sprinkles, an orbiting camera.
KEEP VERBATIM: lotAt / sdCottage / sdSquare / map geometry and lot hashing; materials 1–8 and palette; moon lighting, soft shadow, AO, window spill, tree glow; camera orbit + pointer; 4 params and roles; HDR pre-ACES in A, not read back.
ADD (4 native ideas):
  1. Curling chimney smoke: every built cottage's chimney (the existing SDF chimney, transformed out of its lot frame) breathes a plume that leans downwind and curls as it rises, with puffs travelling up it. Ray-to-plume closest approach, occluded by the scene, moonlit grey with a warm underside from the windows. Scales with Window Glow (a lit hearth smokes).
  2. Frosted-window candlelight: each pane gets frost crystals creeping in from its edges and a flickering candle hotspot low in the pane, scattered wider where the frost is thick. Replaces the flat pane fill and keeps the muntins and flick. Belongs: the windows are candy glass in a snowbound village.
  3. Parallax snow planes: the four flake layers now slide against the camera orbit by their depth (near planes faster), and two finer far planes are added behind them. So pointer orbiting and the slow circle read as depth, not as a screen overlay. Keeps HEAD's occlusion test per layer.
  4. Audio twinkle on icing and windows: sugar glints on roof frost and wall piping twinkle in the moonlight (amplitude from treble, rate constant), and on bass the windows pulse ring by ring outward from the square.
FORBID on this file: new geometry types, palette swaps, ripple rings, spring cursors, a second camera.
A PACKING: unchanged. HDR display RGB (pre-ACES) + coverage alpha, not read back.
RESCUES: none.
```

```
SHADER: gen-laser-snake-edge-crawl
IDENTITY (one sentence): neon snakes of energy carried along the picture's own Sobel contours, spilling cyan light, rearing and firing fan beams on a drop.
KEEP VERBATIM: Sobel/lap edge field on sqrt luma; energy advection along the edge tangent with mask decay; emitter cells; palette by id; ring halo + spill; drop = max(bass onset envelope, click drop, 12 s segment hit); rear copy + skyward fan beams; _wof.wgsl FaceGuard (default off, held pointer places it); procedural backyard; source + ACES(added) - ACES(source) composite; 4 params.
ADD (3 native ideas):
  1. Phosphor edge-spill trails: a second, slower field in A.b (free in HEAD) that does not advect. Where a snake has passed, the edge keeps a fading phosphor afterglow (about 2.6 s) with a slight 4-tap bleed. Drawn teal-green, scaled by Spill & Beams and the face guard.
  2. Coil forks on drops: during a bass drop (and more weakly any drop) each snake forks into a braided double helix. Two strands displaced across the edge normal by ±sin(arc phase) sample the snake field, in the counter colour of the snake's id.
  3. Pointer beam lock-on: with the guard off, holding the pointer (or the newest click, for its drop) pulls the fan beams to converge on the pointer from every snake within range, with a lock reticle glow at the target. The march direction per pixel is toward the target, so the beams are exact rays into it.
FORBID on this file: spring cursors, ripple rings, a new palette, replacing the advected field, new extraBuffer state.
A PACKING: raw sim state, never tone-mapped. r = energy, g = colour id, b = phosphor (new), a = 0. Texels (0,0), (1,0) as HEAD; their b is not phosphor (fieldAt masks them).
RESCUES: none.
```

```
SHADER: gen-wof-porchlight-laser-duel
IDENTITY (one sentence): a warm porch lamp (upper left) and a cyan laser rig (right) fight over the frame across a ragged front that crackles where they meet.
KEEP VERBATIM: front position (balance, swell, volley shove, wobble, bass, held drag); god rays; warm/cyan relight + rims; 6-beam fan; seam core + crackle + splash; segment / click / bass volley; FaceGuard (default off) with centre in A(0,0).zw; source-never-tone-mapped composite; procedural backyard; 4 params.
ADD (3 native ideas):
  1. Lamp motes and moths: dust motes drift in the porch lamp's cone and light up where the god rays pass, and three moths circle the bulb with wing-beat glints. Porch side only, scaled by Porchlight × lamp power, so the volley stutter dims them too.
  2. Chromatic interference sparks: in the seam band, hyperbolic interference fringes from the path difference |x - lamp| - |x - rig| (two sources, so the fringes are true hyperbolas) take spectral colour. Sparks also spit out of the seam on both sides in short falling arcs, denser on the volley.
  3. Pointer-aimed volley parry: a click aims the volley fan at the click point, and the fan points at the held pointer while it is held (guard off). Where the beams land on the aim point, a parry flare bursts with a ring that expands on the click.
FORBID on this file: spring cursors, generic ripple rings, IQ palettes, replacing the front model.
A PACKING: unchanged. Display RGBA, texel (0,0) = (0, 0, face centre x, face centre y).
RESCUES: none.
```
