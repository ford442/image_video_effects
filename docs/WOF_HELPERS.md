# Weeks on Fire helpers: face guard and drop envelope

`public/shaders/_wof.wgsl` holds two shared helpers for the Episode 3 hybrids
(effects that sit on a cast still or a Grok clip): a **face guard** that keeps
faces still while the spectacle reacts, and a **drop envelope** that turns a
click or an audio onset into a one-shot hit, with an optional **segment phase**
so a shader can build, hit and settle inside one 6, 10 or 15 second clip.

```wgsl
#include "_prelude.wgsl"
#include "_wof.wgsl"
```

The library is bundled into the app like the prelude (see
`src/contracts/wgsl_include.json` `bundledLibraries`), so the include resolves
on the CDN, the storage API and blob: sources alike. It is hand-written:
edit `_wof.wgsl`, then run `npm run shaders:libs` to refresh the bundle.

Everything is stateless. `extraBuffer` is rewritten every frame and there is no
delta-time uniform (`docs/SHADER_UPGRADE_BATCH.md` §3b), so the envelopes are
closed-form functions of `u.config.x` and the click stamps in `u.ripples`. The
helpers never touch A, B, C or `extraBuffer`.

## Face guard

A hand-placed ellipse. Grok framing is locked per clip, so a fixed ellipse is
steadier than any detector.

| Call | Returns |
|---|---|
| `FaceGuard(center, radii, feather)` | The ellipse. `center` and `radii` in the uv you sample `readTexture` with (0..1, y = 0 at the top). `feather` is the fade width outside the edge, in uv. |
| `FACE_GUARD_OFF` | Zero radii: no guard. |
| `faceGuardMask(uv, g)` | 0 inside the ellipse, 1 beyond the feather, smooth between. Off returns 1. |
| `faceGuardAmount(uv, g, strength)` | The mask scaled by a 0..1 strength. Strength 0 returns 1 (no guard). |
| `faceGuardApply(original, effected, mask)` | `mix(original, effected, mask)` on vec4: the untouched source inside, the effect outside. |
| `faceGuardFlipY(g)` | The same guard with y flipped, for a gen-* file whose storage row 0 is shown at the bottom. |

Placing it: pause the clip on a frame, read the face centre and half-width as
fractions of the frame, and remember radii are per axis. On a 16:9 frame a
round face needs `radii.y ≈ radii.x * 16 / 9`. Two faces: `min()` two masks.

Default off: the shader's own constant can hold the measured ellipse, but the
slider that switches it on (`faceGuardAmount`'s strength) is appended and
defaults to 0, so saved presets keep their look.

Multiply only the spectacle by the mask (displacement, glow, particles, colour
shift). Lighting spill can stay unguarded if it should still wash over a face.

## Drop envelope

| Call | Returns |
|---|---|
| `dropEnvelope(age, attack, decay)` | 0 before the hit, a smooth rise to 1 over `attack` seconds, then an exponential tail that is about 5 % after `decay` more seconds. |
| `dropFromClicks(t, attack, decay)` | The envelope of the strongest recent click at time `t` (pass `u.config.x`). A click is the manual `hit`. |
| `dropLastHit()` | The newest click as `(uv.x, uv.y, startTime)`, or `(-1, -1, -1)` before the first one. Use it to aim the hit. |
| `dropAmount(t, attack, decay, cue)` | `max` of the click envelope and a 0..1 `cue` (a slider the modulation bus drives, or 0). |

**Audio onset.** A shader cannot keep the per-sample state an onset follower
needs, so onsets come from the modulation bus (`docs/MODULATION.md`): open the
∿ menu on the slider you pass as `cue` and route either `audio` band
`onset` (jumps to 1, decays in about 120 ms) or an `adsr` with gate
`{from:'onset'}` for your own attack and decay. With no route the slider sits
at its default; keep that default 0 so the drop only fires on clicks.

Typical values: attack 0.02 to 0.05 s, decay 0.4 to 1.5 s.

## Segment phase

| Call | Returns |
|---|---|
| `SEGMENT_6S`, `SEGMENT_10S`, `SEGMENT_15S` | Grok segment lengths in seconds. |
| `segmentPhase(t, len, offset)` | Free-running 0 → 1 every `len` seconds. In an offline render `u.config.x` is the job's media time, so offset 0 locks it to a clip that starts at 0. |
| `segmentPhaseFromClick(t, len)` | 0 → 1 since the newest click, held at 1 after the segment. Click as the clip starts to sync it live. Before any click it falls back to `segmentPhase(t, len, 0)`. |
| `segmentBuild(phase, hitAt)` | An arc that rises 0 → 1 up to `hitAt` (a phase) and falls back to 0 by the end. |
| `segmentDrop(phase, hitAt, len, attack, decay)` | The drop envelope placed at `hitAt` inside the segment. |

Pick one job for clicks per shader: if clicks sync the segment, do not also
feed them to `dropFromClicks`, or every sync click fires a drop. Use
`segmentDrop` or a mod-bus `cue` for the hit instead.

## Worked example

A minimal hybrid: a cyan edge glow that builds over a 10 s segment, fires on a
click or an onset routed to p3, and stays off the face. p1 to p3 are its own
params; p4 is the appended face-guard switch, default 0. The vitest suite
(`src/shaderlib/wofHelpers.test.ts`) validates this block under naga, so it
stays compilable.

```wgsl
#include "_prelude.wgsl"
#include "_wof.wgsl"

// Measured on the Episode 3 porch frame (16:9): centre, half-size, feather.
const GUARD = FaceGuard(vec2<f32>(0.52, 0.34), vec2<f32>(0.07, 0.125), 0.03);

fn aces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let res = u.config.zw;
  if (f32(gid.x) >= res.x || f32(gid.y) >= res.y) {
    return;
  }
  let uv = (vec2<f32>(gid.xy) + 0.5) / res;
  let t = u.config.x;
  let src = textureSampleLevel(readTexture, u_sampler, uv, 0.0);

  // Edge strength from a 2-tap luminance gradient.
  let px = 1.0 / res;
  let l = dot(src.rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  let lx = dot(textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(px.x, 0.0), 0.0).rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  let ly = dot(textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(0.0, px.y), 0.0).rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  let edge = clamp(length(vec2<f32>(lx - l, ly - l)) * 8.0, 0.0, 1.0);

  // Build over the segment, hit on a click or on p3 (route an onset to it).
  let phase = segmentPhase(t, SEGMENT_10S, 0.0);
  let build = segmentBuild(phase, 0.6);
  let hit = dropAmount(t, 0.03, 0.8, u.zoom_params.z);
  let glow = edge * (u.zoom_params.x * build + u.zoom_params.y * hit);

  // Keep the face still: the glow fades to zero inside the guard.
  let mask = faceGuardAmount(uv, GUARD, u.zoom_params.w);
  let lit = src.rgb + vec3<f32>(0.1, 0.9, 1.0) * min(glow * mask, 4.0);

  let outColor = vec4<f32>(aces(lit), src.a);
  textureStore(writeTexture, vec2<i32>(gid.xy), outColor);
  textureStore(dataTextureA, vec2<i32>(gid.xy), outColor);
}
```
