# BRIEFS — fork D (written before any WGSL edit)

Files: neon-edge-glow (image post, 3rd pass), luma-topography (interactive-mouse image, 3rd pass).
HEAD renders (384x224, thumbnail scene, JSON defaults, t=4): neon meanL .511 / stdL .172 / meanA .251, ~74 ms/frame;
luma meanL .174 / stdL .150 / meanA .208, ~135 ms/frame. Both are healthy pictures (no blank, no NaN).

## neon-edge-glow

SHADER: neon-edge-glow
IDENTITY: a photo whose edges are lit gas-discharge tubes: coloured emission lines, a dark sheath around the tube,
moving striations, a spill pool onto the wall, 60 Hz mains flicker, warm electrode ends.
KEEP VERBATIM: the 4-tap edgeMag, `neonSpectrum` / `mercurySpectrum` (byte-identical), mains flicker formula, tube core +
dark sheath (`tubeGeometry`, `sheath`), positive-column striations (tile-local 8-direction snap), ring-gather spill glow,
`sq()` rescue, electrode sputter, chromatic base, haze, bloom ring, A = ACES display RGBA, alpha formula, param roles
(edgeStrength / glowRadius / neonTint / intensity).

§12.1 interrogation
1. Deepen the kernel: the "tube core" is a coloured line. An overdriven discharge tube photographs with a clipped,
   white-hot core and the gas colour only in the halo (§12.9 M "Tube core and halo", not saturated: <27 files).
2. Follow the physics one step further: the file models mains flicker at 60 Hz. What does a *camera* see on a mains-driven
   tube? A rolling shutter samples the mains cycle row by row, so a slow band of brighter / dimmer tube rolls down the frame.
   (Row-time is why a filmed neon sign has a moving bar.) It is spatial and slow, so it is not a strobe.
3. Promote an intermediate: `edgeMag` is thrown away after the masks; its *magnitude*, not just presence, says how hard
   the discharge is driven. Strongest edges are the overdriven ones.
6. History: A is the display picture and C would compound ACES; nothing new is asked of it.

ADD
  3. White-hot tube core — emission above edgeMag ~0.10..0.34 desaturates toward a warm white keyed to the peak channel,
     so the strongest tubes read as lit glass with colour only in their halo. Halo terms (spill, secondary bloom, sputter)
     are untouched. (§12.9 M tube core and halo; not a saturated row.)
  4. Rolling-shutter mains band — one slow band (1.5 per frame height, 0.3 cycle/s, +-30 % gain) scales every tube
     emission term (line, core, glow, spill, bloom ring, sputter) and alpha excitation; never the underlying photo.
     Constant rate (no audio * time jump), spatial, so no full-frame luma swing. (domain-native: camera vs mains.)
FORBID: new colour spectrum, springs, ripples, a second glow system, anything that changes the 4 param roles.

RESCUES
  R2. Dead hue zones. `tubeT = fract(neonTint*0.8 + x*2 + t*0.08)` runs the whole 0..1 range through `neonSpectrum`, whose
      three lines sit at 0.35 / 0.52 / 0.68 (widths .10-.14): for tubeT < ~0.17 and > ~0.84 every channel is < 0.05, so the
      tube emission is black across ~30 % of the hue sweep (three moving vertical bands at the default; the dark sheath still
      darkens the base there, so edges read as dark lines). Proof on HEAD: analytic (max channel at tubeT = .00/.05/.10/.15 is
      0.000/0.002/0.011/0.053; .85/.90/.95/1.0 is 0.057/0.021/0.006/0.001), and render proof below (column bins).
      Fix: triangle-wave ping-pong of the sweep over the live part of the spectrum, 0.22..0.80, so the colour is continuous
      (no seam, no dead zone). `neonSpectrum` itself is unchanged. Default picture changes loudly: see NOTES.
  Not rescued / flagged: `mains = pow(abs(sin(60*pi*t)),2)` is a temporal 60 Hz term sampled at the frame rate, so it
  aliases (at 25 fps it beats at ~10 Hz, at 144 Hz it flickers at 60 Hz) with a +-17..25 % swing on tube pixels only. It is the
  previous pass's shipped idea; changing it is a re-tune. OPEN CALL for the user. `haze = exp(-depth*2)` is nearer-is-hazier
  under the 0 = near convention (<= 0.1 added, scaled by mids): left alone. Texel-corner sampling (`uv = gid/dims`) is
  already worked around for the spill taps; moving it would change every edge: left alone.
A PACKING: ACES display RGBA (unchanged).
Formula admission: Idea 3 §12.9 M (tube core and halo): same-noun yes (lit tube), deletion test passes (tube still a
coloured neon line at weak edges). Idea 4 domain-native, no §12 row.

## luma-topography

SHADER: luma-topography
IDENTITY: the photo read as a relief map (brightness = height), lit by a lamp that follows the pointer, with matches struck on
click, elevation contour ink and darker valley pockets.
KEEP VERBATIM: forward-difference normal, depth-aware lamp height, Blinn-Phong diffuse + spec, `1/(1+5d)` attenuation, warm
mid-reactive lamp colour, click fill-light flashes (ripple loop), elevation contours (bands 5..16 by Relief Height), valley
shade (Laplacian), ACES, alpha formula, param roles (height / intensity / shininess / ambient).

§12.1 interrogation
1. Deepen the kernel: lighting is one lamp plus a FLAT `ambient` constant, so away from the pointer the relief disappears
   (HEAD render is a dark photo with a few contour lines). Cartography's answer is Imhof-style hillshading from several
   azimuths (NW-weighted) so the sky-lit terrain stays readable.
2. Physics one step further: contour maps carry index contours (every 5th line heavier) and layer tints (hypsometric tints:
   colour by elevation band). The file already has the intermediate contours but no index and no layer colour.
3. Promote an intermediate: `elev = fract(luma*bands)` / `bands` already exist; the band index `floor(luma*bands)` is discarded.
   It is both the layer index (tint) and, via `round`, the contour number (index lines).
6. History: A = display RGBA; nothing asked of it.

ADD
  3. Imhof sky-light hillshade — the flat ambient term is replaced by an ambient lit from four fixed azimuths (NW 0.4,
     W/N/NE 0.2 each, 45 deg altitude), each normalised so a flat pixel keeps HEAD's `ambient` exactly, with a relief gain
     so the terrain reads without the lamp. ambient = 0 still means no sky light. (§12.1 tactic 1; cartographic native.)
  4. Hypsometric layer tint — each elevation band under the contour ink gets a stepped, subtle tint (cool valley green-blue,
     warm ochre uplands, pale peaks), applied to the albedo before lighting at ~28 %; steps sit under the contour lines and
     are smoothed over the last 12 % of each band so a noisy video pixel on a boundary does not flip. (native)
  5. Index contours — every 5th contour is drawn heavier and wider (cartographic index contour), the others unchanged.
     (native)
FORBID: new light sources, new click effects, springs, a normal-map restyle, new params.

RESCUES
  R1. Inert spring. The header's "spring-weighted light" keeps `sPos / sVel / last-time / init` in `extraBuffer[133..138]`,
      which `writeExtraBuffer` zeroes every frame (src/renderer/webgpu/audioDepth.ts). Every frame the init flag reads 0, so
      thread (0,0) re-seeds the spring at the raw pointer with zero velocity (`accel = 0`) and every other thread uses
      `lightUV = mousePos` directly: the lamp is exactly the raw pointer, the state is dead code and the shader writes
      to a buffer the audit flags. Proof: render HEAD vs the same file with the block removed and `lightUV = mousePos`:
      pixel diff must be 0. A stateless replacement is impossible (the pointer history needed for a lag does not exist, A
      holds display colour with a semantic alpha, no free channel). Fix: remove the dead state, light = pointer; header
      `Ideas:` keeps the old words with a REPAIR clause saying so.
  Not rescued / flagged: depth sign. `pixelPos3D.z = luma*0.2 + depth*0.1` with the comment "near geometry rides higher" is
  inverted under the 0 = near convention, but a missing depth map reads 0, so flipping the sign would change the no-depth
  default lamp tilt. OPEN CALL. Texel-corner sampling (`uv = gid/res`): the normal comes from corner-sampled differences;
  moving to texel centres would sharpen the whole relief: left alone, noted.
A PACKING: ACES display RGBA (unchanged).
Formula admission: no §12.2 row used (all domain-native cartography).
