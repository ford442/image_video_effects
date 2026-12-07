// ═══════════════════════════════════════════════════════════════════
//  Ring Slicer
//  Category: distortion
//  Features: polar-warp, mouse-driven, ring-rotation, fbm-wobble, palette-seams, audio-reactive, mouse-grab-twist, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-11-15, 2026-12-07
//  Ideas: intra-ring shear; kerf at the seam; cooling kerf; turned-groove sheen
//  A packing: state — r = held kerf heat, g,b = 0, a = -199 - 0.99*fract(t/8) (band (-200,-199] tag + frame clock).
//             C (previous A) is read at the same texel. writeTexture = ACES display RGBA (unchanged meaning).
// ═══════════════════════════════════════════════════════════════════
//  Prior pass: kimi-swarm 2026-07-19 (wobble, seam palette, grab-twist).

#include "_prelude.wgsl"

// ── Hashes & Noise (canonical forms) ─────────────────────────────
fn hash12(p: vec2<f32>) -> f32 {
    var p3  = fract(vec3<f32>(p.xyx) * .1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

fn hash21(p: vec2<f32>) -> f32 {
    let h = dot(p, vec2<f32>(127.1, 311.7));
    return fract(sin(h) * 43758.5453123);
}

fn valueNoise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let s = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash21(i),                    hash21(i + vec2<f32>(1.0, 0.0)), s.x),
        mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), s.x),
        s.y
    );
}

fn fbm(p: vec2<f32>, octaves: i32) -> f32 {
    var sum = 0.0; var amp = 0.5; var freq = 1.0;
    for (var i = 0; i < octaves; i++) {
        sum  += amp * valueNoise(p * freq);
        freq *= 2.0;
        amp  *= 0.5;
    }
    return sum;
}

// ── Color helpers ────────────────────────────────────────────────
fn cosPalette(t: f32) -> vec3<f32> {
    return vec3<f32>(0.5) + vec3<f32>(0.5) * cos(6.2831853 * (t + vec3<f32>(0.0, 0.33, 0.67)));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
    return;
  }
  var uv = vec2<f32>(global_id.xy) / resolution;
  var mousePos = u.zoom_config.yz;
  let mouseDown = clamp(u.zoom_config.w, 0.0, 1.0);
  let time = u.config.x;

  // Params (normalized before use) — labels preserved from catalog
  let density = mix(2.0, 22.0, clamp(u.zoom_params.x, 0.0, 1.0));   // Ring Count
  let speed = (clamp(u.zoom_params.y, 0.0, 1.0) - 0.5) * 4.0;       // Rotation Speed
  let chaos = clamp(u.zoom_params.z, 0.0, 1.0);                     // Chaos
  let mouseInfluence = clamp(u.zoom_params.w, 0.0, 1.0);            // Mouse Follow

  // Audio (subtle; silent when no audio buffer is wired)
  var bass = 0.0;
  var mids = 0.0;
  if (arrayLength(&plasmaBuffer) > 0u) {
      bass = clamp(plasmaBuffer[0].x, 0.0, 1.5);
      mids = clamp(plasmaBuffer[0].y, 0.0, 1.5);
  }

  var center = vec2<f32>(0.5, 0.5);
  let aspect = resolution.x / max(resolution.y, 0.001);

  if (mouseInfluence > 0.1 && mousePos.x >= 0.0) {
      center = mix(center, mousePos, mouseInfluence);
  }

  var dVec = uv - center;
  dVec.x *= aspect;

  let r = length(dVec);
  let a = atan2(dVec.y, dVec.x);

  // ── Organic wobble: warp the radius used for ring slicing ──────
  // Angular noise coordinate lives on the unit circle so the wobble
  // wraps seamlessly at the ±π atan2 boundary.
  let wobbleCoord = vec2<f32>(cos(a), sin(a)) * 2.0 + vec2<f32>(r * 3.0, -r * 2.0);
  let wobble = fbm(wobbleCoord + vec2<f32>(time * 0.12, -time * 0.09), 3) - 0.5;
  let rSliced = max(r + wobble * 0.08 * chaos, 0.0);

  let ringIndex = floor(rSliced * density);

  let direction = select(-1.0, 1.0, (ringIndex % 2.0) == 0.0);

  let randFactor = hash12(vec2<f32>(ringIndex, 1.0));
  let chaosSpeed = mix(1.0, 0.5 + randFactor * 2.0, chaos);

  // ── Rotation: base spin + bass pulse + mouse-down grab-twist ───
  let ringPos = fract(rSliced * density);
  // ── Idea 1: intra-ring shear ───────────────────────────────────
  // Chaos still scales the wobble. Across one ring, the inner lip leads.
  let shear = (ringPos - 0.5) * chaos * 0.7;
  let angleOffset = time * speed * direction * chaosSpeed * (1.0 + bass * 0.5) * (1.0 + mouseDown * 1.5);
  let grabTwist = mouseDown * 1.2 / (r * 6.0 + 1.0);
  let newAngle = a + angleOffset + grabTwist + shear;

  let newX = r * cos(newAngle);
  let newY = r * sin(newAngle);

  let warpedUV = vec2<f32>(newX / aspect, newY) + center;

  let finalUV = fract(warpedUV);

  var color = textureSampleLevel(readTexture, u_sampler, finalUV, 0.0);

  // ── Seam glow: smooth bands tinted by a drifting cosine palette ─
  let seamDist = min(ringPos, 1.0 - ringPos);
  let edgeWidth = 0.03 + 0.09 * chaos;
  let seam = 1.0 - smoothstep(0.0, edgeWidth, seamDist);
  // ── Idea 2: kerf ───────────────────────────────────────────────
  // The cut itself goes dark. The palette glow still sits on it.
  let kerf = smoothstep(edgeWidth * 0.55, 0.0, seamDist);
  color = vec4<f32>(color.rgb * (1.0 - kerf * (0.42 + chaos * 0.35)), color.a);
  let seamStrength = (0.15 + 0.85 * chaos) * (1.0 + mids * 0.8);
  let seamColor = cosPalette(ringIndex * 0.13 + time * 0.05 + mids * 0.15);
  color = vec4<f32>(color.rgb + seamColor * seam * seamStrength * 0.35, color.a);

  // ── Idea 4: turned-groove sheen — each ring is a lathe-turned band: fine circumferential grooves inside the ring catch
  // a fixed key light as a soft anisotropic streak that turns with the ring's own angle.
  let grooves = 0.5 + 0.5 * sin(ringPos * 40.0);
  let key = max(cos(newAngle - 0.8), 0.0);
  let key2 = key * key;
  let sheen = key2 * key2 * key2 * grooves * (1.0 - seam);
  color = vec4<f32>(color.rgb * (1.0 + sheen * 0.06), color.a);

  let mapped = acesToneMap(max(color.rgb, vec3<f32>(0.0)));
  let alpha = clamp(color.a * 0.45 + seam * 0.4 + kerf * 0.2, 0.0, 1.0);

  // ── Idea 3: cooling kerf — the seam is a fresh saw cut: where the cut just was (pointer drags the centre, the wobble
  // drifts) the kerf keeps glowing and cools (tau 0.12 s, real time) from orange to dull red. Only the deficit
  // (held - now) is drawn, after ACES, on writeTexture only; A holds the heat state, never colour.
  let coord = vec2<i32>(global_id.xy);
  let heatNow = clamp(seam * seam * seamStrength, 0.0, 1.5);
  let prevS = textureLoad(dataTextureC, coord, 0);
  let clock = fract(time / 8.0) * 8.0;
  let inBand = prevS.a <= -199.0 && prevS.a > -200.0;
  let prevClock = clamp(-199.0 - prevS.a, 0.0, 0.99) / 0.99 * 8.0;
  let dtS = fract((clock - prevClock) / 8.0) * 8.0;
  let decayed = select(0.0, clamp(prevS.r, 0.0, 1.5) * exp(-dtS / 0.12), inBand && dtS <= 0.5);
  let heldHeat = max(heatNow, decayed);
  let ember = clamp(heldHeat - heatNow, 0.0, 1.0);
  let emberRGB = mix(vec3<f32>(0.55, 0.06, 0.02), vec3<f32>(1.0, 0.45, 0.1), ember);
  let shown = min(mapped + emberRGB * ember * 0.3, vec3<f32>(1.0));
  color = vec4<f32>(shown, alpha);

  textureStore(writeTexture, coord, color);
  textureStore(dataTextureA, coord, vec4<f32>(heldHeat, 0.0, 0.0, -199.0 - 0.99 * (clock / 8.0)));

  let d = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, vec2<i32>(global_id.xy), vec4<f32>(d, 0.0, 0.0, 0.0));
}
