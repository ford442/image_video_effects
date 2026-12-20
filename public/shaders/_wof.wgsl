// ═══════════════════════════════════════════════════════════════════
//  _wof.wgsl — Weeks on Fire hybrid helpers: face guard + drop envelope
//
//  Hand-written, not generated. scripts/generate_shader_libs.py copies it
//  into the app bundle (src/wasm/bridge/wgslLibraries.ts), so the include
//  resolves on every host, the storage API included.
//
//  @requires prelude
//
//  Use it with:
//      #include "_prelude.wgsl"
//      #include "_wof.wgsl"
//
//  Guide and worked example: docs/WOF_HELPERS.md
//
//  Everything here is stateless. extraBuffer is rewritten every frame and
//  there is no delta-time uniform (docs/SHADER_UPGRADE_BATCH.md §3b), so the
//  envelopes are closed-form functions of absolute time and the click stamps
//  in u.ripples. Nothing is read from or written to A, B, C or extraBuffer.
//
//  Names this file declares (a shader that includes it must not reuse them):
//    FaceGuard, FACE_GUARD_OFF, faceGuardMask, faceGuardAmount,
//    faceGuardFlipY, faceGuardApply,
//    dropEnvelope, dropFromClicks, dropLastHit, dropAmount,
//    SEGMENT_6S, SEGMENT_10S, SEGMENT_15S, segmentPhase,
//    segmentPhaseFromClick, segmentBuild, segmentDrop
// ═══════════════════════════════════════════════════════════════════

// ── Face guard ──────────────────────────────────────────────────────
//
// A hand-placed ellipse that fades the effect to zero over a face, so the
// cast stays still while the spectacle reacts around them. Hand-placed on
// purpose: Grok framing is locked per clip, and a fixed ellipse never
// flickers the way a detector would.
//
// center and radii are in the uv you sample readTexture with (0..1,
// y = 0 at the top of the image). radii are per axis, so on a 16:9 frame a
// round face needs radii.y ≈ radii.x * 16/9. feather is the width of the
// fade outside the ellipse, in uv units of the smaller radius' axis.

struct FaceGuard {
  center: vec2<f32>,
  radii: vec2<f32>,
  feather: f32,
};

/// Zero radii: the guard is off and faceGuardMask returns 1 everywhere.
const FACE_GUARD_OFF = FaceGuard(vec2<f32>(0.5, 0.5), vec2<f32>(0.0, 0.0), 0.0);

/// Effect amount at uv: 0 inside the ellipse, 1 beyond the feather, smooth
/// between. Radii <= 0 (FACE_GUARD_OFF) returns 1, so a guard costs nothing
/// until it is placed.
fn faceGuardMask(uv: vec2<f32>, g: FaceGuard) -> f32 {
  if (g.radii.x <= 0.0 || g.radii.y <= 0.0) {
    return 1.0;
  }
  // 1.0 on the ellipse edge; scaled back to uv by the smaller radius so the
  // feather reads as a distance outward from the edge.
  let d = length((uv - g.center) / g.radii);
  let outside = (d - 1.0) * min(g.radii.x, g.radii.y);
  if (g.feather <= 0.0) {
    return select(0.0, 1.0, outside > 0.0);
  }
  return smoothstep(0.0, g.feather, outside);
}

/// faceGuardMask scaled by a 0..1 strength, so a slider can switch the
/// guard on. strength 0 returns 1 (no guard); append that slider defaulting
/// to 0 so saved presets keep their look.
fn faceGuardAmount(uv: vec2<f32>, g: FaceGuard, strength: f32) -> f32 {
  return mix(1.0, faceGuardMask(uv, g), clamp(strength, 0.0, 1.0));
}

/// The same guard with y flipped. Use it in a gen-* file whose storage row 0
/// is presented at the bottom of the screen (docs/GENERATIVE_SOURCE.md), when
/// the ellipse was measured on the screen.
fn faceGuardFlipY(g: FaceGuard) -> FaceGuard {
  return FaceGuard(vec2<f32>(g.center.x, 1.0 - g.center.y), g.radii, g.feather);
}

/// Composite helper: the untouched source inside the guard, the effect
/// outside. Alpha blends too, so the next slot sees the same coverage.
fn faceGuardApply(original: vec4<f32>, effected: vec4<f32>, mask: f32) -> vec4<f32> {
  return mix(original, effected, clamp(mask, 0.0, 1.0));
}

// ── Drop envelope ───────────────────────────────────────────────────
//
// A one-shot trigger: fast attack, tunable decay. Sources:
//   - a click (manual `hit`): every click stamps u.ripples[i].z with its
//     start time, newest last, so the envelope is a closed form of its age;
//   - an audio onset: route the modulation bus (docs/MODULATION.md) to one
//     of the shader's params, either `audio` band `onset` or an `adsr` with
//     gate `{from:'onset'}` for your own attack and decay, and pass that
//     param as `cue` to dropAmount. The onset follower runs on the CPU
//     with real per-sample state, which a shader cannot keep.

/// 0 before the hit (age < 0), rises to 1 over `attack` seconds (a smooth
/// ramp; attack <= 0 is instant), then falls with an exponential tail that
/// is about 5 % after `decay` more seconds.
fn dropEnvelope(age: f32, attack: f32, decay: f32) -> f32 {
  if (age < 0.0) {
    return 0.0;
  }
  let a = max(attack, 0.0);
  if (age < a) {
    return smoothstep(0.0, 1.0, age / a);
  }
  return exp(-3.0 * (age - a) / max(decay, 1e-3));
}

/// Envelope of the strongest recent click at time t (pass u.config.x).
/// Walks the click stamps newest first and stops at the first one too old
/// to matter, so a 50-click history costs one or two iterations.
fn dropFromClicks(t: f32, attack: f32, decay: f32) -> f32 {
  let n = min(u32(u.config.y), 50u);
  let horizon = max(attack, 0.0) + 3.0 * max(decay, 1e-3);
  var e = 0.0;
  for (var k = 0u; k < n; k = k + 1u) {
    let start = u.ripples[n - 1u - k].z;
    let age = t - start;
    if (age > horizon) {
      break;
    }
    e = max(e, dropEnvelope(age, attack, decay));
  }
  return e;
}

/// The newest click as (uv.x, uv.y, start time), or (-1, -1, -1) when there
/// has been none. Use it to aim the hit (snakes rear toward the click).
fn dropLastHit() -> vec3<f32> {
  let n = min(u32(u.config.y), 50u);
  if (n == 0u) {
    return vec3<f32>(-1.0, -1.0, -1.0);
  }
  return u.ripples[n - 1u].xyz;
}

/// One drop value for the frame: the stronger of a click hit and a
/// 0..1 `cue` (a mod-bus-driven param, or 0 for clicks only).
fn dropAmount(t: f32, attack: f32, decay: f32, cue: f32) -> f32 {
  return max(dropFromClicks(t, attack, decay), clamp(cue, 0.0, 1.0));
}

// ── Segment phase ───────────────────────────────────────────────────
//
// 0 → 1 across one Grok segment, so a shader can build → hit → settle
// inside a single clip.

const SEGMENT_6S: f32 = 6.0;
const SEGMENT_10S: f32 = 10.0;
const SEGMENT_15S: f32 = 15.0;

/// Free-running phase, looping every `len` seconds from `offset`. In an
/// offline render u.config.x is the job's media time, so offset 0 locks the
/// phase to a clip that starts at 0. Live, it runs on the renderer clock.
fn segmentPhase(t: f32, len: f32, offset: f32) -> f32 {
  return fract((t - offset) / max(len, 1e-3));
}

/// Phase since the newest click, held at 1 once the segment is over: click
/// as the clip starts to sync it live. Falls back to segmentPhase(t, len, 0)
/// before the first click. A shader that uses clicks for this should not
/// also use them for dropFromClicks, or every sync click fires a drop.
fn segmentPhaseFromClick(t: f32, len: f32) -> f32 {
  let n = min(u32(u.config.y), 50u);
  if (n == 0u) {
    return segmentPhase(t, len, 0.0);
  }
  return clamp((t - u.ripples[n - 1u].z) / max(len, 1e-3), 0.0, 1.0);
}

/// Build-and-settle arc: rises 0 → 1 from the segment start to `hitAt`
/// (a phase, 0..1), then falls back to 0 by the end of the segment.
fn segmentBuild(phase: f32, hitAt: f32) -> f32 {
  let h = clamp(hitAt, 1e-3, 0.999);
  if (phase < h) {
    return smoothstep(0.0, h, phase);
  }
  return 1.0 - smoothstep(h, 1.0, phase);
}

/// The drop envelope placed at `hitAt` inside the segment, with attack and
/// decay in seconds (len is the segment length in seconds).
fn segmentDrop(phase: f32, hitAt: f32, len: f32, attack: f32, decay: f32) -> f32 {
  return dropEnvelope((phase - hitAt) * len, attack, decay);
}
