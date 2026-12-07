# NOTES — fork B (interactive-pixel-wind-structure, quantized-ripples)

Cards and §12.1 interrogation: `BRIEFS-forkB.md` (written before the WGSL; its last section lists what the render forced me to change).
Edited: `public/shaders/{interactive-pixel-wind-structure,quantized-ripples}.wgsl`, and
`shader_definitions/{advanced-hybrid/interactive-pixel-wind-structure,interactive-mouse/quantized-ripples}.json`
(`features` + `audio-reactive`, `description`; wind also got `x-meta.upgrade.params`; `params` byte-exact). Nothing else.
Harness: `scripts/shader-minirender.mjs`, `SRC=img` (synthetic photo: two discs + gratings, depth reversed vs the app: 0.9 on the near disc),
384 px / 40 frames unless stated, JSON default params, scratch + PNGs in `/dev/shm/r68/{wind,qr}/`, compare helper `/dev/shm/r68/b/cmp.py`.
"moved" = % of pixels whose max channel differs by > 4/255 (left panel of the PNG, linear, unflipped; both files are image-input, no flip).
Audio runs: constant bass / mid / treble of 0.9 / 0 / 0, 0 / 0.9 / 0, 0 / 0 / 0.9 and 0.8 / 0.6 / 0.6 against 0 / 0 / 0, 256 px / 30 frames.

## interactive-pixel-wind-structure

KEPT VERBATIM: Strength / Turbulence / Trails / Shift roles and mappings, the 3x3-smoothed Sobel structure tensor and eigenvector flow, coherence
gate, 6-tap LIC, held-pointer gust + pointer vortex, ripple turbulence, cross-gust braid, the 72x54 speck grid + slow twinkle (tap 0 of the new dash
is HEAD's speck), chroma split, feedback trail at `uv - offset*0.5`, alpha from coherence, saved params. A packing unchanged: pre-ACES display
RGBA in A, ACES on writeTexture only. New terms enter `color` before the convex trail mix, where the specks already were.

IDEAS (pointable as `// ── Idea 6` / `// ── Idea 7`; no §12.2 row claimed, both domain-native, no saturated formula):
- Idea 6 dashed saltation: the speck hash read at 3 taps stepped upwind along `eigenvec` (`dashStep` from Strength = wind speed), weights 1 / .68 / .36.
- Idea 7 eddy cascade: second turbulence octave (x2.3 frequency, x1.7 drift, 2-D, base weight 0.35) beside the HEAD octave.
AUDIO (`plasmaBuffer[0].xyz`, clamped 0..1; each band a different mechanism, all 0 at silence, constant-rate drift, no time*audio):
- bass = gust cells: `gust = 1 + 0.6*bass*(2*noise(uv*2.2 + drift) - 0.7)` multiplies the wind offset (patches of faster and slower wind).
- mid = eddy depth: eddy weight `0.35 + 0.55*mid`.
- treble = grit lift: speck threshold `0.78 - 0.14*treble`, dash step `+ 0.6*treble`.

NUMBERS
- HEAD -> NEW at defaults, silence, pointer drifting, t = 4: 44.7 % moved, meanL .524 -> .535 (the dashes add grit), stdL .143 -> .143, NaN 0.
  Idea 6 off vs on 27.9 %; idea 7 off vs on 23.4 %. THE DEFAULT PICTURE CHANGES: the streak texture is a little finer, the grit blocks have tails.
- 300 frames (C-as-colour compounding check, the file feeds A back through the trail): HEAD meanL .513 / stdL .145, NEW .515 / .145 (23.6 % of
  pixels differ), NEW with constant audio .8/.6/.6 .518 / .136. No compounding: the trail is a convex mix and the new terms are added before it.
- t = 600 s (256 px / 30 frames): HEAD .512 / .141, NEW .515 / .141, 27.4 % differ, NaN 0. No drift term added.
- Audio vs silence: bass 38.7 %, mid 30.4 %, treble 48.6 %, all three 62.1 %; meanL silent .537, bass .536, mid .538, treble .551, all .547.
  Treble 0.9 is the extreme (a first version moved 55 % and was trimmed). Band changes are spatial (patches, eddies, grit), not full-frame luma swings.
- Sliders 0 -> 1 (silence): Strength 98.1 %, Turbulence 93.0 %, Trails 100 %, Shift 95.5 %. No dead slider (dead-slider audit: 0 new).
- Cost: the file is tap-bound (108 taps for the tensor). Interleaved paired rounds on a loaded box: 125/128, 72/73, 62/123, 168/228 ms (HEAD/NEW):
  noisy; the paired rounds at the quiet end read 1.01-1.02x. Added work: 4 hashes per noise x 3 noises + 2 speck taps, against 108 texture taps.
GATES: precommit 1/1 (naga OK, bindgroup compatible), extraBuffer 0 violations (no extraBuffer use), dead sliders 0 new.

OPEN CALLS
1. Not changed: `eigenvec` is the eigenvector of lambda1, i.e. the gradient direction (across edges), so the LIC streaks smear across edges although the
   header says "along the flow". It is the file's established look; flipping it would be a reimagining.
2. Not changed: texel corners (`uv = gid / res`) and the turbulence offset being `vec2(n)` (diagonal only) at HEAD; the new eddy octave is 2-D.

## quantized-ripples ("Haptic Ripple Field")

KEPT VERBATIM: the four param roles and mappings, the 50-ripple loop with the age <= 3.5 gate, pressure from the previous click, `decayProfile`,
`envelope`, the dispersion octave, crest posterization, cel bands (`cel * 0.17`, five bands), touch dimple (`pitW` 0.9), the frozen grain + `jitterW`
repair, held-pointer fallback (no ripples), `touchTexture`, alpha, saved params. A packing unchanged: raw (effectStrength, shimmer, roughness, alpha),
C unread, ACES on writeTexture only.

IDEAS (`// ── Idea 5` / `// ── Idea 6`; domain-native, no §12.2 row claimed):
- Idea 5 wall reflection: nearest of the four mirror images of each ripple (image-source method in aspect space), reflection coefficient 0.55, same
  envelope / pressure / decay, into `interference`, `energy`, `displacement` and `slope` (its crests are cel-lit); skipped for a faded ring.
- Idea 6 shoaling: depth under the tap sampled once per ripple (`non_filtering_sampler`), `localFreq` and the cel wavenumber scaled by
  `1 - 0.35 * (depthHere - depthAtTap)` (app depth 0 = near = shallow); flat depth changes nothing; faded rings skip the read and fade the bend in.
AUDIO (all 0 at silence; amplitude only, constant rate):
- bass = speaker swell from the pointer (frame centre when off canvas): long concentric wave, mostly through slope / displacement / energy (see the
  confetti finding below).
- mid = ring-down: `damping * (1 - 0.3*mid)` before `decayProfile` and `envelope`.
- treble = capillary wavelets: third wave per ripple (x2.2 wavenumber, x2.4 rate, amplitude 0.2*treble) behind a uniform `treble > 0.001` branch.

NUMBERS (two taps at age 0.15 / 0.45 s, t = 3, defaults, silence)
- HEAD -> NEW: 48.3 % moved, meanL .492 -> .490, stdL .180 -> .182, NaN 0. THE DEFAULT PICTURE CHANGES after a tap. Idea 5 alone vs HEAD (shoaling
  zeroed) 31.6 %; idea 6 alone vs HEAD (wall zeroed) 38.3 %; wall off vs on (shoal on) 33.9 %; shoal off vs on (wall on) 46.9 %. The harness depth map
  has hard steps (+-0.8 at the discs), so shoaling is much louder here than on a smooth estimated depth map.
- A single tap right at the wall (x = .10, age .25 s): wall off vs on 3.8 %, HEAD vs NEW 5.4 %: modest, one fresh ring has little energy left to reflect.
- No clicks, pointer held, silence: HEAD vs NEW 0.00 %, pixel identical (the fallback and the audio terms are untouched at silence).
- Audio vs silence (256 px / 30 frames): bass 52.3 %, mid 35.6 %, treble 29.0 %, all three 55.7 %; meanL .490 -> .487 / .486 / .490 / .484.
  Frames 16 ms apart (same taps aged 0.30 vs 0.316 s): HEAD 6.1 %, NEW 8.7 %, NEW with all bands 15.7 % (the capillary wavelets move fast and are
  local; meanL changes by 0.001). No full-frame luma swing.
- Sliders 0 -> 1 (256 px / 30 frames, fresh taps, measured on the version before the reflection coefficient 0.4 -> 0.55 and the ring-amplitude gate):
  Stiffness 80.0 %, Damping 84.7 %, Touch Texture 45.9 %, Decay Mode 18.9 %. No dead slider (audit: 0 new).
- t-drift: none (ages are bounded by the 3.5 s gate; the swell is `time * 1.2` at a constant rate).
- Cost, UNRESOLVED: the box was at load 13-30 from sibling forks, the same shader ranges 33-139 ms between rounds. 14 interleaved rounds at 192 px:
  2 taps min / p25 / median ratio NEW:HEAD 1.17 / 1.53 / 1.45; 6 taps 0.70 / 1.12 / 0.96. By instruction count the added work per live ring is one depth
  read, one sin, one cos, one sqrt and a few dots (about +40 % of the loop), so 1.2-1.5x on SwiftShader is expected and may be over the 1.3x cap with a
  few taps. Mitigations already in: treble branch, faded-ring gate for the wall and the depth read. Re-time on a quiet machine before merging.
GATES: precommit 1/1 (naga OK, bindgroup compatible), extraBuffer 0 violations, dead sliders 0 new.

FINDING (render-caught, fixed): the first swell went entirely into `interference`; the 256 px render showed frame-wide confetti under bass, because
`floor(rgb*levels + interference*0.75)` meets HEAD's frozen grain (the dark-area speckle is HEAD's own). Routed mostly through slope / displacement /
energy instead, with a slope gain so the five cel bands can see a long wave. A residual dark-area speckle under bass is HEAD's grain, not new.

OPEN CALLS
1. Carried over from batch 66 (not changed): the default picture after a tap is busy (`cel * 0.17`, `pitW` 0.9). The two new ideas make it a little busier.
2. Shoaling strength 0.35 is a taste call: halve it (0.175) if bent rings read as damage on photos with a hard-edged depth map.
3. Cost (above): re-time quietly; if over 1.3x, drop the per-ripple depth read first (replace by a global 0.5 reference) and keep the wall.
4. Not changed, noted: with at least one click ever made, `rippleCount > 0` stays true and the held-pointer fallback never runs again (rings after the
   3.5 s gate are gone); the bass swell works in both states because it does not depend on the fallback.
