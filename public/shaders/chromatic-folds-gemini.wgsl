// ═══════════════════════════════════════════════════════════════════
//  Chromatic Folds Gemini
//  Category: artistic
//  Features: mouse-driven, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-11-10, 2026-12-06, 2026-12-07
//  Ideas: branch-cut hue jump where the fold wraps; darkening at fold zeros; prismatic fold dispersion; origami crease lighting; crease fibre; hinge scuff; valley fold; paper tooth
//  A packing: pre-ACES display RGB in A (C is color history)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// --- (RGB/HSV, hash, mod functions - unchanged) ---
fn rgb2hsv(c: vec3<f32>) -> vec3<f32> {
  let K = vec4<f32>(0.0, -1.0/3.0, 2.0/3.0, -1.0);
  var p = mix(vec4<f32>(c.b, c.g, K.w, K.z), vec4<f32>(c.g, c.b, K.x, K.y), step(c.b, c.g));
  let q = mix(vec4<f32>(p.x, p.y, p.w, c.r), vec4<f32>(c.r, p.y, p.z, p.x), step(p.x, c.r));
  let d = q.x - min(q.w, q.y);
  let e = 1.0e-10;
  return vec3<f32>(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

fn hsv2rgb(h: f32, s: f32, v: f32) -> vec3<f32> {
  let c = v * s;
  let h6 = h * 6.0;
  var x = c * (1.0 - abs(fract(h6) * 2.0 - 1.0));
  var rgb = vec3<f32>(0.0);
  if (h6 < 1.0)      { rgb = vec3<f32>(c, x, 0.0); }
  else if (h6 < 2.0) { rgb = vec3<f32>(x, c, 0.0); }
  else if (h6 < 3.0) { rgb = vec3<f32>(0.0, c, x); }
  else if (h6 < 4.0) { rgb = vec3<f32>(0.0, x, c); }
  else if (h6 < 5.0) { rgb = vec3<f32>(x, 0.0, c); }
  else               { rgb = vec3<f32>(c, 0.0, x); }
  return rgb + vec3<f32>(v - c);
}

fn foldHue(h: f32, pivot: f32, strength: f32) -> f32 {
  let delta = h - pivot;
  return fract(pivot + sign(delta) * pow(abs(delta), strength));
}

fn hash21(p: vec2<f32>) -> f32 {
  let h = dot(p, vec2<f32>(127.1, 311.7));
  return fract(sin(h) * 43758.5453123);
}

fn wrapMod(x: f32, y: f32) -> f32 {
  if (y == 0.0) { return x; }
    return x - y * floor(x / y);
}

// ✨ GEMINI UPGRADE: Vortex function
fn applyVortex(uv: vec2<f32>, center: vec2<f32>, strength: f32, time: f32) -> vec2<f32> {
    let diff = uv - center;
    var r = length(diff);
    let angle = atan2(diff.y, diff.x);
    let new_angle = angle + strength / (r + 0.1) * sin(r * 10.0 - time);
    return center + vec2<f32>(cos(new_angle), sin(new_angle)) * r;
}

// ───────────────────────────────────────────────────────────────────────────────
//  Main compute entry point
// ───────────────────────────────────────────────────────────────────────────────
const PI: f32 = 3.14159265359;

fn aces_tonemap(color: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((color * (a * color + b)) / (color * (c * color + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = u.config.zw;
  if (f32(gid.x) >= dims.x || f32(gid.y) >= dims.y) { return; }
  var uv = vec2<f32>(gid.xy) / dims;
  let time = u.config.x;
  
  let foldStrength = u.zoom_params.x * 1.5 + 0.5;
  let pivotHue = u.zoom_params.y;
  let satScale = u.zoom_params.z * 0.5 + 0.75;
  let depthInfluence = u.zoom_params.w;
  // RESCUE: HEAD read zoom_config.x (= TIME) as noise amount, so the jitter grew without
  // bound and scrambled the frame to flat grey after a few minutes; it also read mouse X/Y as
  // feedback / ripple strength. Use the mid values of HEAD's intended ranges instead.
  let noiseAmount = 0.0015;
  let feedbackStrength = 0.875;
  let rippleStrength = 0.0025;
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let vortexStrength = u.zoom_params.x * 0.1; // Tied to fold strength

  let srcColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;
  let depthVal = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

  // ✨ GEMINI UPGRADE: Apply vortex to UV
  // RESCUE: vortex was centred on ripples[0] (= (0,0) with no click); the advertised
  // mouse-driven vortex now sits under the pointer.
  var work_uv = applyVortex(uv, mouse, vortexStrength, time);

  // ✨ GEMINI UPGRADE: Fractal folding (3 layers)
  var totalDisp = vec2<f32>(0.0);
  for (var i: i32 = 0; i < 3; i = i + 1) {
    let scale = pow(2.0, f32(i));
    let texel = 1.0 / (dims * scale);
    // RESCUE: uv*2 / uv*4 ran off the texture (clamped → zero gradient outside the top-left
    // quadrant). Mirror-repeat so every octave folds the whole frame.
    let fuv = vec2<f32>(1.0) - abs(fract(work_uv * scale * 0.5) * 2.0 - vec2<f32>(1.0));
    
    let h = rgb2hsv(textureSampleLevel(readTexture, u_sampler, fuv, 0.0).rgb).x;
    let hR = rgb2hsv(textureSampleLevel(readTexture, u_sampler, fuv + vec2<f32>(texel.x, 0.0), 0.0).rgb).x;
    let hL = rgb2hsv(textureSampleLevel(readTexture, u_sampler, fuv - vec2<f32>(texel.x, 0.0), 0.0).rgb).x;
    let hU = rgb2hsv(textureSampleLevel(readTexture, u_sampler, fuv + vec2<f32>(0.0, texel.y), 0.0).rgb).x;
    let hD = rgb2hsv(textureSampleLevel(readTexture, u_sampler, fuv - vec2<f32>(0.0, texel.y), 0.0).rgb).x;
    
    let gradX = wrapMod(hR - hL + 1.5, 1.0) - 0.5;
    let gradY = wrapMod(hU - hD + 1.5, 1.0) - 0.5;
    let hueGrad = vec2<f32>(gradX, gradY);
    
    let curvature = pow(max(depthVal, 0.0), 2.0) * depthInfluence;
    totalDisp += hueGrad * foldStrength * 0.05 * (1.0 + curvature) / scale;
  }
  
  // Fold-only vector (before jitter/ripples): the facet that the prism + crease light use.
  let hueFold = totalDisp;
  let hueFoldMag = length(hueFold);
  // RESCUE: hash(uv + time) re-rolled the jitter every frame. Same amplitude, a slow sine.
  let noiseDisp = vec2<f32>(sin(time * 0.8 + work_uv.y * 90.0), cos(time * 0.8 + work_uv.x * 90.0)) * noiseAmount;
  totalDisp += noiseDisp;
  
  // Enhanced ripple effect
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
    var r = u.ripples[i];
    let dist = distance(work_uv, r.xy);
    let t = time - r.z;
    if (t > 0.0 && t < 5.0) { // Longer decay
      let wave = sin(dist * 40.0 - t * 5.0) * sin(t * PI / 5.0);
      let amp = rippleStrength * (1.0 - dist) * pow(1.0 - t / 5.0, 2.0);
      if (dist > 0.001) {
        totalDisp += normalize(work_uv - r.xy) * wave * amp * 2.0;
      }
    }
  }

  let displacedUV = clamp(work_uv + totalDisp, vec2<f32>(0.0), vec2<f32>(1.0));
  // Idea 3: prismatic fold dispersion — each primary follows its own share of the fold vector.
  // The split is a fixed prism width along the fold direction, gated by how much it folds.
  let foldMag = length(totalDisp);
  let facet = hueFold / max(hueFoldMag, 1e-6) * smoothstep(0.0, 0.0008, hueFoldMag);
  let prism = facet * (0.004 + foldStrength * 0.006);
  let dispUV_R = clamp(displacedUV - prism, vec2<f32>(0.0), vec2<f32>(1.0));
  let dispUV_B = clamp(displacedUV + prism, vec2<f32>(0.0), vec2<f32>(1.0));
  let displacedColor = vec3<f32>(
    textureSampleLevel(readTexture, u_sampler, dispUV_R, 0.0).r,
    textureSampleLevel(readTexture, u_sampler, displacedUV, 0.0).g,
    textureSampleLevel(readTexture, u_sampler, dispUV_B, 0.0).b);
  
  var hsv = rgb2hsv(displacedColor);
  let wrapped = foldHue(hsv.x, pivotHue, foldStrength);
  // Branch cut: the existing wrap jumps hue where it crosses an integer.
  let cutDist = min(wrapped, 1.0 - wrapped);
  let branch = smoothstep(0.07, 0.0, cutDist);
  hsv.x = fract(wrapped + branch * 0.5 + sin(time * 0.1) * 0.1);
  // Darken where this fold's displacement collapses.
  // RESCUE: HEAD's 0.02 threshold only cleared while the runaway time-noise inflated foldMag;
  // with a fixed jitter it dimmed ~70% of the frame by 0.7. Measure the fold alone, cap at 0.4.
  let zeroDark = smoothstep(0.0015, 0.0, hueFoldMag);
  hsv.z = hsv.z * (1.0 - zeroDark * 0.4);
  hsv.y = clamp(hsv.y * satScale, 0.0, 1.0);
  // Idea 4: origami crease lighting — the fold vector is a facet tilt; faces turned toward the
  // upper-left key light brighten, faces turned away fall into the crease shadow.
  let keyLight = dot(facet, normalize(vec2<f32>(-0.6, -0.8)));
  let foldedColor = hsv2rgb(hsv.x, hsv.y, hsv.z) * (1.0 + keyLight * 0.55);
  // ── Idea: crease fibre. A fine stripe along the tangent of the fold.
  let tangent = vec2<f32>(-facet.y, facet.x);
  let crease = smoothstep(0.0005, 0.0022, hueFoldMag);
  let fibre = sin(dot(uv, tangent) * 160.0 + dot(uv, facet) * 12.0);
  // ── Idea: valley fold. The face turned away from the key darkens. Mountain folds keep the lamp.
  let valley = crease * smoothstep(0.05, -0.35, keyLight);
  // ── Idea: paper tooth. Stable grain, only in the crease. Flat paper stays the photograph.
  let tooth = hash21(floor(vec2<f32>(gid.xy) / 2.0));
  let creased = foldedColor * (1.0 + fibre * 0.2 * crease) * (1.0 - valley * 0.62) * (1.0 + (tooth - 0.5) * 0.48 * crease);

  let histSize = vec2<i32>(textureDimensions(dataTextureC));
  let prev = textureLoad(dataTextureC, clamp(vec2<i32>(gid.xy), vec2<i32>(0), histSize - vec2<i32>(1)), 0).rgb;
  let prevHue = rgb2hsv(max(prev, vec3<f32>(0.0))).x;
  let hueGap = abs(hsv.x - prevHue);
  let scuff = smoothstep(0.08, 0.2, min(hueGap, 1.0 - hueGap));
  var finalColor = mix(creased, prev, feedbackStrength);
  // ── Idea: hinge scuff. Where this hue and the stored hue disagree, the crease pales.
  finalColor = mix(finalColor, vec3<f32>(0.92, 0.90, 0.84), scuff * crease * 0.4);
  let foldAlpha = clamp(0.3 + foldMag * 6.0 + branch * 0.4, 0.0, 1.0);

  textureStore(writeTexture, vec2<i32>(gid.xy), vec4<f32>(aces_tonemap(finalColor), foldAlpha));
  textureStore(writeDepthTexture, vec2<i32>(gid.xy), vec4<f32>(depthVal, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, vec2<i32>(gid.xy), vec4<f32>(finalColor, foldAlpha));
}
