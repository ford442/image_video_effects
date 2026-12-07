// ═══════════════════════════════════════════════════════════════════
//  Temporal Slit Scan
//  Category: post-processing
//  Features: mouse-driven, audio-reactive, temporal, history-ring, upgraded-rgba
//  Complexity: Low
//  Upgraded: 2026-07-30, 2026-09-21, 2026-11-01, 2026-12-07
//  Ideas: sub-frame layer interpolation; slit exposure integration; highlight reciprocity; spatial slit width; long-exposure light trails (dataTextureC); Harris-shutter channel stagger
//  Rescue: the ring holds this effect's OWN past output (frame.ts copies writeTex into layer head), so columns older than ~2 frames
//          never saw the live input: on a real 8-layer ring the far 2/3 stayed black (zero ring) or froze, and history was re-ACESed
//          every lap. Ring taps are now display colour mixed with aces(current) in display space, with a leaky refresh.
//  A packing: rgb = held highlight excess (light-trail state, 0..1), a = clock tag in (-118,-117] (writeTexture keeps ACES display
//             RGBA + HEAD's alpha; C = previous A, read at the same texel)
//  Floor: history ring wraps at textureNumLayers (8, 4 or 1), not a
//         hardcoded 8 — see HISTORY RING DEPTH below
//  Requires: binding 13 (historyTexture — up to 8-layer ring buffer)
//  Created: 2026-05-23
//  By: Copilot
//
//  Classic slit-scan time-smear (Radiohead "Street Spirit" style).
//  Each column (or row) samples a different point in the history ring:
//  one edge = current frame; opposite edge = 7 frames ago.
//  This stretches the temporal axis across the spatial axis, creating
//  a flowing painterly smear on any moving content.
//
//  Batch 18 upgrades (Optimizer):
//   1. MOUSE SCAN PIVOT — the mouse position along the scan axis becomes
//      the "live edge": that column/row shows the current frame and age
//      ramps away from it in BOTH directions (tent map). With no mouse
//      input the classic fixed edge ramp is used (blend, branchless).
//   2. CLICK TEMPORAL TEARS — each live ripple tears time locally:
//      pixels near the click reach deeper into the history ring, with a
//      radial falloff decaying over ~1.5 s. Clicks smear time on demand.
//   3. PER-COLUMN SPECTRAL JITTER — each scan column jitters its history
//      offset by up to one extra frame, driven by FFT bins
//      (plasmaBuffer[(col % 8) + 1].x weighted by mids), so the smear
//      shimmers with the spectrum while staying smooth (sub-frame cap).
//
//  zoom_params layout:
//    x = axis (0→horizontal scan, >0.5→vertical scan)
//    y = temporal spread (0→1 frame, 1→7 frames, default 1.0→max)
//    z = reverse direction (0→normal, >0.5→reversed L↔R)
//    w = blend with original (0→pure slit, 1→original, default 0.0)
//
//  extraBuffer layout (READ-ONLY here; engine owns [0..4]):
//    [0]=bass  [1]=mid  [2]=treble  [3]=reserved  [4]=historyHead
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=axis, y=spread, z=reverse, w=origBlend
@group(0) @binding(13) var historyTexture: texture_2d_array<f32>;

fn aces(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

const MAX_OFFSET: u32    = 7u;   // maximum history age to reach on a full ring

// ── HISTORY RING DEPTH (floor fix, 2026-09-21) ─────────────────────
// The ring is at most 8 layers; after the VRAM probe the runtime may
// allocate 8, 4 or 1, and it wraps its write head at the ALLOCATED count
// (renderer/webgpu/frame.ts). HEAD wrapped at a hardcoded 8, so on a
// 4-layer device ages 4..7 asked for layers that do not exist and WGSL
// clamped them to the last layer: scrambled frame order, silently. On an
// 8-layer device everything below is bit-identical to HEAD's lookup.
fn frameAt(uv: vec2<f32>, head: u32, depth: u32, age: u32, current: vec4<f32>) -> vec4<f32> {
  let a = min(age, depth - 1u);
  if (a == 0u) { return current; }
  let layer = (head + depth - a) % depth;
  return textureSampleLevel(historyTexture, u_sampler, uv, i32(layer), 0.0);
}

// ── Idea 1: sub-frame layer interpolation ──────────────────────────
// HEAD rounded the age to a whole frame, so the "continuous" time ramp
// was really eight hard bands with a seam at every step. Blending the two
// neighbouring layers by the fractional age lets time flow smoothly
// across the image.
fn frameAtAge(uv: vec2<f32>, head: u32, depth: u32, age: f32, current: vec4<f32>) -> vec4<f32> {
  let a0 = floor(max(age, 0.0));
  let c0 = frameAt(uv, head, depth, u32(a0), current);
  let c1 = frameAt(uv, head, depth, u32(a0) + 1u, current);
  return mix(c0, c1, age - a0);
}
// Rescue: per-frame share of the live input leaked into every aged column (the ring recursion's refresh).
const SLIT_LEAK: f32     = 0.35;
// Idea 5 tuning: display knee for "highlight", real-time trail lifetime, trail gain.
const TRAIL_KNEE: f32    = 0.55;
const TRAIL_TAU: f32     = 0.35;
const TRAIL_GAIN: f32    = 0.8;
// Idea 6: how far the red/blue weights lean to the younger/older exposure tap.
const HARRIS_LEAN: f32   = 0.15;
const TEAR_FRAMES: f32   = 3.0;  // extra history depth a click tear can reach
const TEAR_RADIUS: f32   = 0.35; // uv-space radius of a click tear
const TEAR_DECAY: f32    = 1.5;  // seconds a tear stays alive

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let res   = vec2<f32>(u.config.z, u.config.w);
  let coord = vec2<i32>(global_id.xy);
  if (coord.x >= i32(res.x) || coord.y >= i32(res.y)) { return; }

  let uv = (vec2<f32>(global_id.xy) + 0.5) / res;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;

  // ── Parameters ───────────────────────────────────────────────────
  // bass widens the temporal spread for more smear on beats
  let useVertical = u.zoom_params.x > 0.5;
  let spread      = clamp(u.zoom_params.y * (1.0 + bass * 0.3), 0.0, 1.0); // 0–1 → 0–7 frames
  let doReverse   = u.zoom_params.z > 0.5;
  let origBlend   = u.zoom_params.w;

  // ── Scan position (branchless select style) ──────────────────────
  var scanPos = select(uv.x, uv.y, useVertical);
  scanPos = select(scanPos, 1.0 - scanPos, doReverse);

  // ── 1. Mouse scan pivot (tent map) ───────────────────────────────
  // The mouse position along the scan axis selects the column/row that
  // shows the LIVE frame; history age ramps away from it both ways.
  let mouseUV   = vec2<f32>(u.zoom_config.y, u.zoom_config.z);
  let mouseDown = u.zoom_config.w > 0.5;
  // Treat (0,0)+not-down as "no mouse yet": fall back to classic edge ramp
  let hasMouse  = mouseDown || (mouseUV.x + mouseUV.y) > 0.002;
  var pivot = select(mouseUV.x, mouseUV.y, useVertical);
  pivot = select(pivot, 1.0 - pivot, doReverse);

  // Classic ramp: age = 1 at scanPos=0 (oldest), 0 at scanPos=1 (live)
  let rampAge = 1.0 - scanPos;
  // Tent map: age = 0 at the pivot, rising to 1 at the farthest edge
  let tentAge = clamp(abs(scanPos - pivot) * 2.0, 0.0, 1.0);
  let age01   = select(rampAge, tentAge, hasMouse);

  // Full spread reaches the oldest layer the ring actually holds.
  let histDepth = max(textureNumLayers(historyTexture), 1u);
  let maxAge    = f32(histDepth - 1u);
  let reach     = min(f32(MAX_OFFSET), maxAge);
  let maxOffset = u32(spread * reach + 0.5);
  var offsetF   = age01 * f32(maxOffset);

  // ── 2. Click temporal tears ──────────────────────────────────────
  // Each live ripple locally deepens the history offset near its click
  // point: a radial tear that reaches further back in the ring and
  // decays over ~TEAR_DECAY seconds. Clicks smear time locally.
  var tear = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let rp     = u.ripples[i];
    let rDist  = distance(uv, rp.xy);
    let rAge   = u.config.x - rp.z;
    if (rAge >= 0.0 && rAge < TEAR_DECAY) {
      let radial = smoothstep(TEAR_RADIUS, 0.0, rDist);
      let decay  = 1.0 - rAge / TEAR_DECAY;
      tear = max(tear, radial * decay * decay); // ease-out decay
    }
  }
  offsetF = offsetF + tear * TEAR_FRAMES;

  // ── 3. Per-column spectral jitter ────────────────────────────────
  // Each scan column jitters its history offset by up to ONE extra
  // frame, driven by its FFT bin weighted by mids. Sub-frame cap keeps
  // the smear smooth while the spectrum makes it shimmer.
  let scanCol  = select(global_id.x, global_id.y, useVertical);
  let binIdx   = (scanCol % 8u) + 1u; // engine FFT bins live in plasmaBuffer[1..]
  let spectral = plasmaBuffer[binIdx].x * mids;
  offsetF = offsetF + clamp(spectral, 0.0, 1.0);

  // ── Resolve final history offset ─────────────────────────────────
  let ageF = clamp(offsetF, 0.0, maxAge);

  let historyHead = u32(extraBuffer[4]);
  let currentRaw = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  // Rescue: ring layers are past DISPLAY output, so age 0 must be display too (no second ACES lap on history).
  let current = vec4<f32>(aces(max(currentRaw.rgb, vec3<f32>(0.0))), currentRaw.a);

  // ── Idea 2: slit exposure integration ──────────────────────────────
  // A real slit-scan camera integrates light for as long as the slit is
  // open, so each column is a short average over time rather than one
  // instant. A 1-2-1 box over neighbouring ages, widened by spread, makes
  // moving things smear along time the way they do on film. The width
  // fades to zero at the live pivot so the live column stays crisp.
  // (Idea 1 removes seams ACROSS columns; this adds exposure WITHIN one.)
  // ── Idea 3: highlight reciprocity ───────────────────────────────
  // A hot subject streaks longer through the same open slit. The live
  // pivot still shuts the shutter (ageF ~ 0).
  let centerAge = frameAtAge(uv, historyHead, histDepth, ageF, current);
  let centerLuma = dot(centerAge.rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  let shutter = (0.35 + spread * 0.9) * smoothstep(0.0, 1.0, ageF) * (1.0 + clamp(centerLuma, 0.0, 1.5) * 0.85);
  let tapYoung = frameAtAge(uv, historyHead, histDepth, clamp(ageF - shutter, 0.0, maxAge), current);
  let tapOld   = frameAtAge(uv, historyHead, histDepth, clamp(ageF + shutter, 0.0, maxAge), current);
  // ── Idea 6: Harris-shutter channel stagger ───────────────────────
  // A Harris shutter exposes red, green and blue at different moments: a
  // still subject stays neutral, a moving one splits into colour fringes.
  // Red leans to the younger exposure tap, blue to the older one (the
  // weights still sum to 1 per channel, so static content is untouched).
  let wYoung = vec3<f32>(0.25 + HARRIS_LEAN, 0.25, 0.25 - HARRIS_LEAN);
  let wOld   = vec3<f32>(0.25 - HARRIS_LEAN, 0.25, 0.25 + HARRIS_LEAN);
  var scanColor = vec4<f32>(tapYoung.rgb * wYoung + centerAge.rgb * 0.5 + tapOld.rgb * wOld,
                            tapYoung.a * 0.25 + centerAge.a * 0.5 + tapOld.a * 0.25);
  // ── Idea 4: spatial slit width ───────────────────────────────────
  // Temporal Spread is also a physical slit: the neighbor column shares
  // a little of this age. Spread 0 leaves the columns independent.
  let axisStep = select(vec2<f32>(1.0 / max(res.x, 1.0), 0.0), vec2<f32>(0.0, 1.0 / max(res.y, 1.0)), useVertical);
  let neighborAge = frameAtAge(clamp(uv + axisStep, vec2<f32>(0.0), vec2<f32>(1.0)), historyHead, histDepth, ageF, current);
  scanColor = mix(scanColor, neighborAge, spread * 0.12);
  // Rescue: leaky refresh. Each aged column takes SLIT_LEAK of the live frame, so the ring recursion
  // (age a reads output that itself read age a) converges to the input on still content and keeps
  // decaying echoes of motion, instead of freezing / staying black. Zero at the live pivot.
  scanColor = mix(scanColor, current, SLIT_LEAK * smoothstep(0.0, 1.0, ageF));

  let output = mix(scanColor, current, origBlend);
  let slitDiff = length(scanColor.rgb - current.rgb);
  // Tears flash slightly in alpha so a fresh click reads as a time-rift
  let alpha = clamp(slitDiff * 3.0 + (1.0 - origBlend) * 0.5 + bass * 0.2 + tear * 0.15, 0.0, 1.0);
  let disp = clamp(output.rgb, vec3<f32>(0.0), vec3<f32>(1.0));

  // ── Idea 5: long-exposure light trails (dataTextureC) ──────────────
  // An open slit drags every moving light into a streak that outlives the
  // ring's 7 frames. A holds the highlight excess above the display knee,
  // held with a real-time exp(-dt/TAU) decay; only the deficit (held - now)
  // is drawn, so a still highlight adds nothing and nothing can smear.
  // A.a carries the clock in this shader's own tag band (-118,-117]; a
  // foreign or stale C (dt > 0.5 s) is ignored.
  let clock = u.config.x - floor(u.config.x / 8.0) * 8.0;
  let hl = max(disp - vec3<f32>(TRAIL_KNEE), vec3<f32>(0.0)) / (1.0 - TRAIL_KNEE);
  let prevC = textureLoad(dataTextureC, coord, 0);
  let tagOk = prevC.a <= -117.0 && prevC.a > -118.0;
  let prevClock = (-117.0 - prevC.a) / 0.999 * 8.0;
  let dtC = fract((clock - prevClock) / 8.0) * 8.0;
  let keep = select(0.0, exp(-dtC / TRAIL_TAU), tagOk && dtC <= 0.5);
  let held = max(hl, clamp(prevC.rgb, vec3<f32>(0.0), vec3<f32>(1.0)) * keep);
  let trail = (held - hl) * (1.0 - TRAIL_KNEE) * TRAIL_GAIN;
  let finalOut = vec4<f32>(min(disp + trail, vec3<f32>(1.0)), alpha);
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeTexture, coord, finalOut);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, vec4<f32>(held, -117.0 - clock / 8.0 * 0.999));
}
