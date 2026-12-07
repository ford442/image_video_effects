// ═══════════════════════════════════════════════════════════════════
//  Chrono Luma Slit Scan
//  Category: post-processing
//  Features: temporal, history-ring, audio-reactive, mouse-driven, click-reactive, upgraded-rgba
//  Upgraded: 2026-10-04, 2026-11-15, 2026-11-22, 2026-12-07
//  Ideas: isochrone contour lines at integer-age seams; scan-runner windows onto the oldest frame; slit-travel smear; raised-cosine shutter; runner wake (scan-beam persistence); long-exposure integration;
//         (2026-12-07) hand slit: while the pointer is held a crosshair of slits follows it and opens onto the oldest frame, so dragging scans through time;
//         focal-plane curtain: rows are exposed in sequence, so the age ramps down the picture and moving verticals lean;
//         hand-slit afterimage; drag time-dilation
//  A packing: state, read back as C next frame — r held hand-slit swath, g that swath's drag-speed fraction,
//             b pointer while held (x on even columns, y on odd; -1 when not held; read at texels (0,0)/(1,0)),
//             a = band tag and frame clock, -127 - 0.99*fract(time/8) in (-128,-127]. writeTexture = ACES display
//             RGBA. The history ring holds the presented (ACES) frame, so every ring read is decoded with the exact
//             ACES inverse before it is mixed; the live frame is never decoded.
//  Floor: history ring wraps at textureNumLayers (8, 4 or 1), not a
//         hardcoded 8 — see HISTORY RING DEPTH below
//  Requires: binding 13 (historyTexture — up to 8-layer ring buffer)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
@group(0) @binding(13) var historyTexture: texture_2d_array<f32>;

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + vec3<f32>(0.03))) / (x * (2.43 * x + vec3<f32>(0.59)) + vec3<f32>(0.14)), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Exact inverse of the catalog ACES fit on [0, 0.98]: y (2.43 x^2 + 0.59 x + 0.14) = 2.51 x^2 + 0.03 x
// is a quadratic in x; the positive root is (B + sqrt(B^2 - 4AC)) / (-2A) with A = 2.43y - 2.51 < 0,
// B = 0.59y - 0.03, C = 0.14y. Without it the ring feeds ACES back through ACES: a static mid-grey
// climbs to about 0.73 and the shadows collapse, whatever the source looks like.
fn acesInverse(y: vec3<f32>) -> vec3<f32> {
  let yc = clamp(y, vec3<f32>(0.0), vec3<f32>(0.98));
  let A = 2.43 * yc - vec3<f32>(2.51);
  let B = 0.59 * yc - vec3<f32>(0.03);
  let C = 0.14 * yc;
  return (B + sqrt(max(B * B - 4.0 * A * C, vec3<f32>(0.0)))) / (-2.0 * A);
}

// ── History ring read (#1307) ────────────────────────────────────
// Every ring read goes through here. Ages clamp to the oldest layer the ring
// actually holds; age 0 is the live frame — which is all a 1-layer ring has
// (the host never writes a 1-layer ring, so its layer 0 is stale). On an
// 8-layer ring this is the same layer lookup as before. Mirrors
// temporal-slit-scan.wgsl frameAt.
fn frameAt(uv: vec2<f32>, head: u32, depth: u32, age: u32, current: vec4<f32>) -> vec4<f32> {
  let a = min(age, depth - 1u);
  if (a == 0u) { return current; }
  let layer = (head + depth - a) % depth;
  let ring = textureSampleLevel(historyTexture, u_sampler, uv, i32(layer), 0.0);
  return vec4<f32>(acesInverse(ring.rgb), ring.a);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let res   = vec2<f32>(u.config.z, u.config.w);
  let coord = vec2<i32>(global_id.xy);
  if (coord.x >= i32(res.x) || coord.y >= i32(res.y)) { return; }

  let uv   = (vec2<f32>(global_id.xy) + 0.5) / res;
  let time = u.config.x;
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  let held = step(0.5, u.zoom_config.w);
  let mouse = u.zoom_config.yz;

  let spreadBase = clamp(u.zoom_params.x * (1.0 + bass * 0.3), 0.0, 1.0);
  let spread = spreadBase * mix(1.0, 0.55, held * exp(-dot(uv - mouse, uv - mouse) * 8.0));
  let warpAmt    = u.zoom_params.y * 0.04 * (1.0 + mids * 0.5 + treble * 0.25);
  let lumaGamma  = 0.1 + u.zoom_params.z * 0.9;
  // Floor: the ring only ever re-reads its own output, so at Original Blend = 0 nothing live ever
  // enters it and HEAD fades to black (meanL 0.05 after 60 frames, 0.12 at 0.02). 0.04 keeps it fed.
  let origBlend  = max(u.zoom_params.w, 0.04);

  let historyHead = u32(extraBuffer[4]);

  let current = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let luma    = dot(current.rgb, vec3<f32>(0.2126, 0.7152, 0.0722));

  let slitBandH = pow(max(0.0, sin(uv.y * 48.0 - time * (14.0 + bass * 6.0))), 14.0);
  let slitBandV = pow(max(0.0, sin(uv.x * 52.0 - time * (18.0 + treble * 8.0))), 12.0);
  let scanRunner = slitBandH * 0.5 + slitBandV * 0.5;
  // ── Idea (2026-12-07): hand slit. While the pointer is held, a crosshair of two thin slits (one
  // vertical, one horizontal, widths in picture-height units) follows it and opens onto the oldest
  // frame exactly like the sweeping runners do; dragging scans through time. Off-canvas (-1,-1) = none.
  let handOn = held * select(0.0, 1.0, mouse.x >= 0.0 && mouse.y >= 0.0);
  let hdx = (uv.x - mouse.x) * (res.x / res.y) / 0.014;
  let hdy = (uv.y - mouse.y) / 0.014;
  let handSlit = max(exp(-hdx * hdx), exp(-hdy * hdy)) * handOn;

  // Last frame's state (C = previous A): per-texel swath, and the pointer at texels (0,0)/(1,0).
  // Only a ring of 3+ layers can open a window, so shallower rings skip the reads (uniform branch).
  let clockNow = fract(time / 8.0);
  let aspectR = res.x / res.y;
  var swath = 0.0;
  var swathSpeed = 0.0;
  if (textureNumLayers(historyTexture) >= 3u) {
    let prevC = textureLoad(dataTextureC, coord, 0);
    let c00 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
    let c10 = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
    let dtC = fract(clockNow - (-127.0 - prevC.a) / 0.99) * 8.0;
    let validC = prevC.a <= -127.0 && prevC.a > -128.0 && dtC <= 0.5;
    let dtP = fract(clockNow - (-127.0 - c00.a) / 0.99) * 8.0;
    let ptrOk = c00.a <= -127.0 && c00.a > -128.0 && dtP > 0.0 && dtP <= 0.5
      && c00.b >= 0.0 && c10.b >= 0.0 && handOn > 0.5;
    let ptrPrev = select(mouse, vec2<f32>(c00.b, c10.b), ptrOk);
    let sx = max(max(min(ptrPrev.x, mouse.x) - uv.x, uv.x - max(ptrPrev.x, mouse.x)), 0.0) * aspectR / 0.014;
    let sy = max(max(min(ptrPrev.y, mouse.y) - uv.y, uv.y - max(ptrPrev.y, mouse.y)), 0.0) / 0.014;
    let sweepNow = max(exp(-sx * sx), exp(-sy * sy)) * handOn;
    let dragSpeed = select(0.0, length((mouse - ptrPrev) * vec2<f32>(aspectR, 1.0)) / max(dtP, 1e-3), ptrOk);
    let speedNow = smoothstep(0.05, 1.2, dragSpeed);
    let swathPrev = select(0.0, clamp(prevC.r, 0.0, 1.0) * exp(-dtC / 0.4), validC);
    swath = max(sweepNow, swathPrev);
    swathSpeed = select(select(0.0, clamp(prevC.g, 0.0, 1.0), validC), speedNow, sweepNow >= swathPrev);
  }

  let lumaMapped = pow(clamp(luma, 0.0, 1.0), lumaGamma);
  let lumaAdjusted = clamp(lumaMapped + scanRunner * 0.08, 0.0, 1.0);

  // ── HISTORY RING DEPTH (floor fix, 2026-09-21) ───────────────────
  // The ring is at most 8 layers; after the VRAM probe the runtime may
  // allocate 8, 4 or 1, and it wraps its write head at the ALLOCATED
  // count (renderer/webgpu/frame.ts). A hardcoded ring depth of 8 asked
  // for layers that do not exist on a 4- or 1-layer device and WGSL
  // clamped them to the last layer: scrambled frame order, silently.
  // reach = oldest age this ring can actually supply (0 on a 1-layer ring).
  let histDepth = max(textureNumLayers(historyTexture), 1u);
  let reach   = histDepth - 1u;
  let maxAge  = 1u + u32(spread * f32(max(reach, 1u) - 1u));
  let ageLuma = 1.0 + (1.0 - lumaAdjusted) * f32(maxAge - 1u);
  // Idea 2 — runner time-windows: inside the sweeping scan bands the age jumps to the
  // oldest frame the ring holds, so the runners scan old time across the picture.
  let windowOpen = step(1.5, f32(reach));
  let bandGate = max(smoothstep(0.3, 0.75, scanRunner), handSlit) * windowOpen;
  // ── Idea 1: runner wake (scan-beam persistence) ─────────────────
  // A scanning beam keeps a decaying trace behind it. Each runner's phase (the same phase that
  // drives slitBandH / slitBandV) gives d = 0 at the beam and d -> 1 just behind it (the runners
  // travel toward +y / +x); exp(-5 (1-d)) is a sharp leading edge on the side the runner has just
  // passed and an exponential tail back toward the luma age. The window onto the oldest frame
  // therefore drags a fading trail instead of a symmetric blip.
  let dH = fract((uv.y * 48.0 - time * (14.0 + bass * 6.0) - 1.5707963) / 6.2831853);
  let dV = fract((uv.x * 52.0 - time * (18.0 + treble * 8.0) - 1.5707963) / 6.2831853);
  let wake = exp(-5.0 * (1.0 - max(dH, dV)));
  let windowGate = max(bandGate, 0.6 * wake * windowOpen);
  // ── Idea (2026-12-07): focal-plane curtain. A slit camera exposes its frame row by row; the age
  // gets a top-to-bottom ramp (up to 2.4 frames at full Temporal Spread), so lower rows come from
  // older frames and a moving vertical edge leans. It rides the luma age only (not the windows, not
  // the long-exposure gate), changes nothing on a static scene, and stays inside the ring.
  let curtain = uv.y * 2.4 * spread * windowOpen;
  let ageTrail = 1.0 + swathSpeed * (f32(max(reach, 1u)) - 1.001);
  let trailGate = clamp(swath - windowGate, 0.0, 1.0) * windowOpen;
  let ageBase = min(ageLuma + curtain, f32(max(reach, 1u)) - 0.001);
  let ageHead = mix(ageBase, f32(max(reach, 1u)) - 0.001, windowGate);
  // ── Idea (2026-12-07): hand-slit afterimage (C read). Dragging the held crosshair sweeps its two slits
  // across the picture (swept between last frame's pointer and this one, so a fast drag leaves no gaps);
  // the swept swath is held per texel in A and closes in real time (tau 0.4 s, frame clock in A.a), so the
  // path keeps looking into the past for a moment after the slit has moved on. History counts only with
  // our band tag and a gap of at most 0.5 s.
  // ── Idea (2026-12-07): drag time-dilation. The swath remembers how fast it was swept (A.g): a slow drag
  // opens onto the frame just gone, a fast flick onto the oldest frame the ring holds. The live crosshair
  // itself keeps opening onto the oldest frame, as before.
  let ageFlt = mix(ageHead, ageTrail, trailGate);
  let age     = clamp(u32(ageFlt), 1u, max(reach, 1u));
  let ageFrac = fract(ageFlt);

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  var warpOffset = vec2<f32>(0.0);

  let rippleCount = min(u32(u.config.y), 50u);
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let ripple  = u.ripples[i];
    let rDist   = length(uv - ripple.xy);
    let elapsed = time - ripple.z;
    if (elapsed > 0.0 && elapsed < 2.0) {
      let wave   = sin(rDist * 30.0 - elapsed * 8.0) * exp(-rDist * 6.0 - elapsed * 1.5);
      warpOffset = warpOffset + normalize(uv - ripple.xy + vec2<f32>(0.0001)) * wave * warpAmt;
    }
  }
  warpOffset = warpOffset + (depth - 0.5) * vec2<f32>(sin(time * 0.3), cos(time * 0.2)) * warpAmt * 0.5;

  let sampleUV  = clamp(uv + warpOffset, vec2<f32>(0.0), vec2<f32>(1.0));

  // frameAt clamps both ages to `reach`; on a 1-layer ring both are the live frame.
  let frameA = frameAt(sampleUV, historyHead, histDepth, age, current);
  let frameB = frameAt(sampleUV, historyHead, histDepth, age + 1u, current);

  // ── Idea 4: raised-cosine shutter ──────────────────────────────
  // The two frames overlap like a slit exposure. Isochrones below still key off raw ageFrac.
  let shutter = 0.5 - 0.5 * cos(clamp(ageFrac, 0.0, 1.0) * 3.14159265);
  let slitShot = mix(frameA, frameB, shutter);
  // ── Idea 2: long-exposure integration ───────────────────────────
  // A slit exposes longer where the scene is darker, and a longer exposure integrates more of
  // what happened. Where the chosen age is deep (>= ~2 frames) the colour becomes the mean of
  // the frame at that age and a shallower one (about 0.6 of it), weighted by how deep the age
  // is, so dark regions show the blur of the span instead of one frozen frame.
  let ageM = max(1u, u32(f32(age) * 0.6));
  let tapM = frameAt(sampleUV, historyHead, histDepth, ageM, current);
  let expo = 0.8 * smoothstep(1.5, 5.0, ageLuma) * (1.0 - windowGate);
  let slitColor = mix(slitShot, (slitShot + tapM) * 0.5, expo);

  // ── Idea 3: slit-travel smear ──────────────────────────────────
  // A horizontal band travels in y, a vertical band in x. Two taps along that travel, same age.
  let travel = vec2<f32>(slitBandV, slitBandH);
  let travelLen = max(length(travel), 1e-4);
  let stepUv = travel / travelLen * (0.006 * spread);
  let smearA = frameAt(clamp(sampleUV - stepUv, vec2<f32>(0.0), vec2<f32>(1.0)), historyHead, histDepth, age, current);
  let smearB = frameAt(clamp(sampleUV + stepUv, vec2<f32>(0.0), vec2<f32>(1.0)), historyHead, histDepth, age, current);
  let smeared = mix(slitColor, (smearA + smearB) * 0.5, clamp(travelLen * 1.6, 0.0, 0.65) * spread);
  var output   = mix(smeared, current, origBlend);

  // Idea 1 — isochrones: thin contours where the luma-chosen age crosses a whole frame,
  // drawing the luma→time map as a topographic chart (absent on a 1–2 layer ring).
  let seamDist = min(ageFrac, 1.0 - ageFrac);
  let iso = (1.0 - smoothstep(0.0, 0.07, seamDist)) * step(2.5, f32(maxAge)) * (1.0 - windowGate) * (1.0 - origBlend);
  output = vec4<f32>(output.rgb * (1.0 - iso * 0.45) + vec3<f32>(0.10, 0.11, 0.13) * iso * (0.6 + treble * 0.4), output.a);
  // ACES on the display write only. No light is added here on purpose: the history ring holds this
  // frame, so anything injected per frame would be re-read at ~0.9 gain and pile up (a 150-frame
  // static scene went from meanL 0.42 to 0.62 with a lamp on the runners).
  let motionD  = length(slitColor.rgb - current.rgb);
  let alpha    = clamp(0.6 + motionD * 2.0 + bass * 0.2 + scanRunner * 0.1, 0.0, 1.0);
  let finalOut = vec4<f32>(aces(max(output.rgb, vec3<f32>(0.0))), alpha);

  textureStore(writeTexture, coord, finalOut);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  let ptrCh = select(-1.0, select(mouse.y, mouse.x, (coord.x & 1) == 0), handOn > 0.5);
  textureStore(dataTextureA, coord, vec4<f32>(swath, swathSpeed, ptrCh, -127.0 - 0.99 * clockNow));
}
