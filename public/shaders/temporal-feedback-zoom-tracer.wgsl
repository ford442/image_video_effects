// ═══════════════════════════════════════════════════════════════════
//  Temporal Feedback Zoom Tracer
//  Category: post-processing
//  Features: mouse-driven, audio-reactive, temporal, history-ring,
//            fbm-trail-jitter, chromatic-trail-separation,
//            mouse-driven-zoom-focus, noise-warp, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-10-30 (prev 2026-10-04), 2026-11-22, 2026-11-29, 2026-12-07
//  Ideas: nested monitor bezels; recursion hue drift; field lag; feedback-camera falloff; keystone camera tilt (projective warp); auto-exposure loop gain; rolling shutter along the rotation; interlace gap on the older field; monitor phosphor persistence; refresh hum bar
//  Rescue (2026-11-22): clock-ring / spectral phase no longer multiplies session time by audio (bounded phase offset instead). ACES grades the live photo once as it enters (including the exposure meter's source taps). The persisted tunnel is not graded again — the ring copies presented color.
//  A packing: display RGB (phosphor state: shown colour incl. afterglow), A.a = -52 - 0.99*alpha (validity band (-53,-52])
//  Floor: history ring wraps at textureNumLayers (8, 4 or 1), not a
//         hardcoded 8 — see HISTORY RING DEPTH below
//  Requires: binding 13 (historyTexture — up to 8-layer ring buffer)
//
//  Reads the most recent history frame through an affine warp
//  (zoom + rotation centred on mouse or canvas centre) then blends it
//  with the current frame.  FBM jitter and chromatic RGB separation are
//  applied to the history trail, while mouse position controls the
//  zoom focus point and audio bass adds zoom energy.
//
//  zoom_params layout:
//    x = zoom power       (0→1.0×, 1→1.012×)
//    y = rotation         (0→-0.003rad, 1→+0.003rad)
//    z = persistence      (0→0.92, 1→0.99)
//    w = current blend    (0→0.05, 1→0.40)
//
//  extraBuffer layout:
//    [0]=bass  [1]=mid  [2]=treble  [3]=reserved  [4]=historyHead
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=zoom, y=rotation, z=persistence, w=blend
@group(0) @binding(13) var historyTexture: texture_2d_array<f32>;

const PI: f32 = 3.14159265358979323846;
const HUM_RATE: f32 = 0.11;

// Live photo only. The tunnel is previous presented color and must not be graded again.
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// ── Hash & FBM noise ─────────────────────────────────────────────
fn hash21(p: vec2<f32>) -> f32 {
  let h = dot(p, vec2<f32>(127.1, 311.7));
  return fract(sin(h) * 43758.5453123);
}

fn valueNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let a = hash21(i);
  let b = hash21(i + vec2<f32>(1.0, 0.0));
  let c = hash21(i + vec2<f32>(0.0, 1.0));
  let d = hash21(i + vec2<f32>(1.0, 1.0));
  let u = f * f * (3.0 - 2.0 * f);
  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

fn fbm(p: vec2<f32>, octaves: i32) -> f32 {
  var sum = 0.0;
  var amp = 0.5;
  var freq = 1.0;
  for (var i = 0; i < octaves; i = i + 1) {
    sum = sum + amp * valueNoise(p * freq);
    freq = freq * 2.0;
    amp = amp * 0.5;
  }
  return sum;
}

fn rgbToLuma(rgb: vec3<f32>) -> f32 {
  return dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
}

// Hue rotation about the grey axis (Rodrigues), applied once per feedback pass.
fn hueRotate(c: vec3<f32>, angle: f32) -> vec3<f32> {
  let k = vec3<f32>(0.57735027);
  let ca = cos(angle);
  return c * ca + cross(k, c) * sin(angle) + k * dot(k, c) * (1.0 - ca);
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
  return textureSampleLevel(historyTexture, u_sampler, uv, i32(layer), 0.0);
}

// ── Chromatic history sample ─────────────────────────────────────
fn sampleHistoryChromatic(uv: vec2<f32>, head: u32, depth: u32, age: u32, current: vec4<f32>, shift: f32) -> vec3<f32> {
  let r = frameAt(uv + vec2<f32>(shift, 0.0), head, depth, age, current).r;
  let g = frameAt(uv, head, depth, age, current).g;
  let b = frameAt(uv - vec2<f32>(shift, 0.0), head, depth, age, current).b;
  return vec3<f32>(r, g, b);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let res   = vec2<f32>(u.config.z, u.config.w);
  let coord = vec2<i32>(global_id.xy);
  if (coord.x >= i32(res.x) || coord.y >= i32(res.y)) { return; }

  let uv = (vec2<f32>(global_id.xy) + 0.5) / res;
  let time = u.config.x;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  // Clamp and normalize params
  let zp_x = u.zoom_params.x; let zp_y = u.zoom_params.y; let zp_z = u.zoom_params.z; let zp_w = u.zoom_params.w; let zp = clamp(vec4<f32>(zp_x, zp_y, zp_z, zp_w), vec4<f32>(0.0), vec4<f32>(1.0));
  let zoomFactor  = 1.0 + zp.x * 0.012 * (1.0 + bass * 0.5);
  let rotAngle    = (zp.y - 0.5) * 0.006 + mids * 0.001;
  let persistence = 0.92 + zp.z * 0.07;
  let blendAmt    = 0.05 + zp.w * 0.35;

  // Mouse-driven zoom focus (defaults to centre when mouse at 0.5)
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let focus = mix(vec2<f32>(0.5), mouse, 0.7);

  // FBM trail jitter evolves slowly with time
  let noiseUV = uv * 8.0 + time * 0.15;
  let jitterStrength = 0.003 + zp.x * 0.006;
  let jitter = vec2<f32>(
    fbm(noiseUV + vec2<f32>(0.0, 12.34), 3) - 0.5,
    fbm(noiseUV + vec2<f32>(56.78, 0.0), 3) - 0.5,
  ) * jitterStrength * (1.0 + bass * 0.5);

  // Affine warp: zoom + rotation about focus point
  let uvC = uv - focus;
  let cosR = cos(rotAngle);
  let sinR = sin(rotAngle);
  let rotated = vec2<f32>(
    cosR * uvC.x - sinR * uvC.y,
    sinR * uvC.x + cosR * uvC.y,
  );
  // ── Idea 5: keystone camera tilt (projective warp) ───────────────
  // A camera is never square to its monitor: the loop's warp is projective, so each pass
  // magnifies one side of the frame more than the other and the tunnel leans and spirals
  // instead of marching straight out. Hand-held sway (two incommensurate sines) plus the
  // pointer's offset from centre (the pointer already aims this camera) set the lean.
  let tiltAmp = 0.012 + zp.x * 0.03;
  let tilt = tiltAmp * vec2<f32>(sin(time * 0.37), sin(time * 0.23 + 1.3)) + (mouse - vec2<f32>(0.5)) * 0.03;
  let keystone = 1.0 + dot(rotated, tilt);
  // ── Idea 1: rolling shutter ─────────────────────────────────────
  // The rotation arrives later on later rows. The offset is the rotation
  // tangent times how far Rotation sits from centre, so the centre detent
  // is square and the slider still owns the twist.
  let shutter = (uv.y - 0.5) * (zp.y - 0.5) * 0.09;
  let tangent = vec2<f32>(-sinR, cosR);
  let warpedRaw = rotated / (zoomFactor * keystone) + focus + jitter + tangent * shutter;
  let warpedUV = clamp(warpedRaw, vec2<f32>(0.0), vec2<f32>(1.0));
  // Reads that leave the frame (rotation pushes corners out) fall to a dark surround
  // instead of HEAD's clamped edge smear.
  let edgeD = min(min(warpedRaw.x, 1.0 - warpedRaw.x), min(warpedRaw.y, 1.0 - warpedRaw.y));
  let inFrame = smoothstep(-0.002, 0.002, edgeD);

  // ── HISTORY RING DEPTH (floor fix, 2026-09-21) ───────────────────
  // The ring is at most 8 layers; after the VRAM probe the runtime may
  // allocate 8, 4 or 1, and it wraps its write head at the ALLOCATED
  // count (renderer/webgpu/frame.ts). A hardcoded ring depth of 8 asked
  // for layers that do not exist on a 4- or 1-layer device and WGSL
  // clamped them to the last layer: scrambled frame order, silently.
  let histDepth = max(textureNumLayers(historyTexture), 1u);
  let historyHead = u32(extraBuffer[4]);
  // 1-layer ring: frameAt hands back the live frame (the host never writes it).
  let currentLin = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let current = vec4<f32>(acesToneMap(max(currentLin.rgb, vec3<f32>(0.0))), currentLin.a);

  // Chromatic trail separation scales with zoom power
  let chromaShift = 0.001 + zp.x * 0.008;
  // ── Idea 1: field lag ───────────────────────────────────────────
  // Even rows read one ring age older than odd rows, so the tunnel
  // carries an interlace comb the way a camera filming a monitor does.
  let olderAge = min(2u, histDepth - 1u);
  let fieldAge = select(1u, olderAge, (global_id.y & 1u) == 0u);
  // Idea 2 — recursion hue drift: every pass rotates the history hue a little (mids widen
  // it), so the tunnel's depth layers walk through the spectrum like analog feedback.
  let hueStep = 0.035 + mids * 0.05;
  var histWarp = hueRotate(sampleHistoryChromatic(warpedUV, historyHead, histDepth, fieldAge, current, chromaShift), hueStep) * inFrame
               + vec3<f32>(0.015) * (1.0 - inFrame);
  // ── Idea 2: feedback-camera falloff ─────────────────────────────
  // The camera pointed at the monitor darkens toward its own corners.
  // Applied to the warped history only, so each nested copy carries it.
  let aspect = res.x / max(res.y, 1.0);
  let camR = length((uv - focus) * vec2<f32>(aspect, 1.0));
  let cosTheta = 1.0 / sqrt(1.0 + camR * camR * 4.0);
  let camFall = cosTheta * cosTheta * cosTheta * cosTheta;
  histWarp = histWarp * mix(1.0, camFall, 0.55);
  // ── Idea 6: auto-exposure loop gain ─────────────────────────────
  // The camera filming the monitor meters its own picture. Spot-meter the newest ring frame
  // and the live frame at two points straddling the focus (where the camera is aimed) and
  // scale the re-read history by sqrt(Lsrc / Lhist): negative feedback with a one-frame delay,
  // so it settles without hunting, lifts the tunnel the per-pass falloff and persistence
  // darken, tracks the source's own level (a dark video is not boosted past itself) and pumps
  // when a bright object enters. The upper clamp keeps the loop gain at the focus
  // (persistence x (1 - blend) x gain) under 0.93 (at high persistence the gain can only hold or dim), so the vanishing point can glow but never
  // runs away. A 1-layer ring meters the live frame against itself (gain 1).
  var meterHist = 0.0;
  var meterSrc = 0.0;
  for (var gi = 0; gi < 2; gi = gi + 1) {
    let g = clamp(focus + (f32(gi) - 0.5) * vec2<f32>(0.3, -0.22), vec2<f32>(0.02), vec2<f32>(0.98));
    let srcTap = textureSampleLevel(readTexture, u_sampler, g, 0.0).rgb;
    let srcGrade = acesToneMap(max(srcTap, vec3<f32>(0.0)));
    meterHist = meterHist + rgbToLuma(frameAt(g, historyHead, histDepth, 1u, vec4<f32>(srcGrade, 1.0)).rgb);
    meterSrc = meterSrc + rgbToLuma(srcGrade);
  }
  let gainCap = clamp(0.93 / (persistence * (1.0 - blendAmt)), 1.0, 1.4);
  let expoGain = clamp(sqrt((meterSrc + 0.04) / (meterHist + 0.04)), 0.9, gainCap);
  histWarp = histWarp * expoGain;
  // ── Idea 2: interlace gap ───────────────────────────────────────
  // Even rows are already the older field. A filmed monitor shows that as
  // a dark gap, not only as a one-age time offset.
  let olderField = select(0.0, 1.0, (global_id.y & 1u) == 0u);
  histWarp = histWarp * (1.0 - olderField * 0.14);
  // ── Idea 10: refresh hum bar ────────────────────────────────────
  // The camera's frame rate and the filmed monitor's refresh never quite match, so a dark
  // soft bar rolls slowly up the filmed screen. It lives in the MONITOR's rows (the warped
  // coordinate), so every nested copy shows the bar where it was when that copy was filmed:
  // the tunnel carries a staircase of bars. Darken-only (loop gain only drops); real-time roll.
  let barD = warpedRaw.y - fract(0.3 - time * HUM_RATE);
  let barW = barD - round(barD);
  let humBar = exp(-(barW * barW) / 0.016);
  histWarp = histWarp * (1.0 - 0.35 * humBar);

  // Blend: weighted history + current
  var output = mix(histWarp * persistence, current.rgb, blendAmt);

  // Idea 1 — nested monitor bezels: on a 3 Hz tick a thin bright bezel is injected at the
  // zoom focus; the zoom-in recursion carries each one outward (rotating with the warp), so
  // the tunnel fills with nested screens streaming toward the viewer.
  let bezelHalf = vec2<f32>(0.075 / aspect, 0.075) * (1.0 + bass * 0.25);
  let bq = abs(uv - focus) - bezelHalf;
  let bezelDist = abs(max(bq.x, bq.y));
  let bezelTick = 1.0 - smoothstep(0.0, 0.1, fract(time * 3.0));
  let bezel = (1.0 - smoothstep(0.0012, 0.0035, bezelDist)) * bezelTick * (0.35 + zp.x * 0.65);
  output = mix(output, vec3<f32>(0.92, 0.95, 1.0), bezel * 0.8);
  let motionMag = length(histWarp - current.rgb);

  // Preserve input alpha, adding motion-driven echo alpha
  let alpha = clamp(current.a * 0.6 + motionMag * 4.0 + bass * 0.25 + 0.25, 0.0, 1.0);
  let finalOut = vec4<f32>(output, alpha);
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

  
    var clickFront = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let event = u.ripples[i];
        let age = max(time - event.z, 0.0);
        clickFront += exp(-age * 1.8) * exp(-abs(length((uv - event.xy) * vec2<f32>(u.config.z/u.config.w, 1.0)) - age * 0.38) * 58.0);
    }
    
    // Rescue: audio sets a bounded phase OFFSET, not a rate. `time * (5 + treble * 7)` moves the phase by
    // time * d(treble) radians, so after a minute every audio wobble re-scrambled the rings.
    let clockRings = sin(length(uv - focus) * 95.0 - time * 5.0 - treble * 4.0);
    let spectral = 0.5 + 0.5 * cos(vec3<f32>(0.0, 2.094, 4.188) + clockRings * 3.0 + time * 0.8 + mids * 2.0);

    let finalRGB = finalOut.rgb + spectral * (abs(clockRings) * 0.1 + clickFront * 0.25);
    // ── Idea 9: monitor phosphor persistence ──────────────────────────
    // The filmed monitor is a CRT: its phosphors keep glowing after the beam moves on, red
    // (P22 europium) longest, blue shortest. C is last frame's SHOWN colour at this exact
    // pixel (the ring is the warped camera lag; this is the screen's own, unwarped). Only bright
    // strokes leave afterglow, and only where the new frame is darker (max), so a still frame
    // is untouched. Per-frame decay (open call). A tagged band rejects zero / foreign C.
    let prevC = textureLoad(dataTextureC, clamp(coord, vec2<i32>(0), vec2<i32>(res) - vec2<i32>(1)), 0);
    let phosphorOk = select(0.0, 1.0, prevC.a <= -52.0 && prevC.a > -53.0);
    let held = clamp(prevC.rgb, vec3<f32>(0.0), vec3<f32>(1.5)) * vec3<f32>(0.94, 0.9, 0.8);
    let glowGate = smoothstep(0.3, 0.65, rgbToLuma(prevC.rgb)) * phosphorOk;
    let shown = max(finalRGB, mix(finalRGB, held, glowGate));
    textureStore(writeTexture, coord, vec4<f32>(shown, finalOut.a));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, vec4<f32>(shown, -52.0 - 0.99 * finalOut.a));
}
