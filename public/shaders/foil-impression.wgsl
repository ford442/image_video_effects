// ═══════════════════════════════════════════════════════════════════
//  foil-impression
//  Category: interactive-mouse
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Upgraded: 2026-10-27, 2026-12-07
//  Ideas: brushed streaks along relief; crinkle at the press; anisotropic catchlight; foil skip on steep slopes; die impression memory; foil pinholing
//  A packing: state (held die press, clock = time mod 8 s, 0, tag -164.5); C read per texel. writeTexture = ACES display RGBA.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// Hash function
fn hash(p: vec2<f32>) -> f32 {
    var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
    p3 = p3 + dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

fn noise(p: vec2<f32>) -> f32 {
    var i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i + vec2<f32>(0.0, 0.0)), hash(i + vec2<f32>(1.0, 0.0)), u.x),
               mix(hash(i + vec2<f32>(0.0, 1.0)), hash(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}

fn fbm(p: vec2<f32>) -> f32 {
    var v = 0.0;
    var a = 0.5;
    var shift = vec2<f32>(100.0);
    var rot = mat2x2<f32>(cos(0.5), sin(0.5), -sin(0.5), cos(0.5));
    var x = p;
    for (var i = 0; i < 5; i++) {
        v = v + a * noise(x);
        x = rot * x * 2.0 + shift;
        a = a * 0.5;
    }
    return v;
}

fn getLuma(color: vec3<f32>) -> f32 {
  return dot(color, vec3<f32>(0.299, 0.587, 0.114));
}

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let dims = vec2<i32>(textureDimensions(writeTexture));
  if (global_id.x >= u32(dims.x) || global_id.y >= u32(dims.y)) {
    return;
  }
  let coord = vec2<i32>(global_id.xy);
  var uv = vec2<f32>(coord) / vec2<f32>(dims);
  let aspect = f32(dims.x) / f32(dims.y);
  let time = u.config.x;
  let audio = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.0));

  // Params
  let radius = mix(0.05, 0.5, u.zoom_params.x);
  let roughness = u.zoom_params.y; // Frequency of foil noise
  let relief = u.zoom_params.z; // Strength of image emboss
  let color_mix_amt = u.zoom_params.w;

  var mouse = u.zoom_config.yz;
  let mouse_aspect = vec2<f32>(mouse.x * aspect, mouse.y);
  let uv_aspect = vec2<f32>(uv.x * aspect, uv.y);

  let dist = distance(uv_aspect, mouse_aspect);
  let held = select(0.0, 1.0, u.zoom_config.w > 0.5);
  var clickFront = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let event = u.ripples[i];
    let age = max(time - event.z, 0.0);
    clickFront += exp(-age * 1.8) * exp(-abs(length((uv - event.xy) * vec2<f32>(aspect, 1.0)) - age * 0.35) * 64.0);
  }
  let press_live = smoothstep(radius, radius * 0.5, dist) * (0.55 + held * 0.9) + clickFront * 0.35;

  // ── Idea 5: die impression memory — after the die lifts, the board keeps the impression and relaxes back.
  // Held press is state in A (not colour); real-time decay, validity tag in A.a, dt ≤ 0.5 s.
  let prevC = textureLoad(dataTextureC, coord, 0);
  let tNow8 = fract(time / 8.0) * 8.0;
  var keep = 0.0;
  if (prevC.a > -165.0 && prevC.a <= -164.0) {
    let dtP = fract((tNow8 - prevC.g) / 8.0) * 8.0;
    if (dtP > 0.0 && dtP <= 0.5) { keep = exp(-dtP / 0.45); }
  }
  let pressHeld = max(press_live, clamp(prevC.r, 0.0, 1.5) * keep);
  let press_factor = press_live + (pressHeld - press_live) * 0.85;

  // 1. Generate Foil Normal
  // High frequency noise
  let noise_freq = mix(10.0, 100.0, roughness);
  // Calculate noise gradient for normal
  let eps = 0.001;
  let n_val = fbm(uv * noise_freq);
  let n_x = fbm((uv + vec2<f32>(eps, 0.0)) * noise_freq) - n_val;
  let n_y = fbm((uv + vec2<f32>(0.0, eps)) * noise_freq) - n_val;

  var foil_normal = normalize(vec3<f32>(-n_x * 20.0, -n_y * 20.0, 1.0));

  // 2. Generate Image Relief Normal
  // Sample neighbors for Sobel
  let px = 1.0 / vec2<f32>(dims);
  let l_x1 = getLuma(textureSampleLevel(readTexture, u_sampler, uv - vec2<f32>(px.x, 0.0), 0.0).rgb);
  let l_x2 = getLuma(textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(px.x, 0.0), 0.0).rgb);
  let l_y1 = getLuma(textureSampleLevel(readTexture, u_sampler, uv - vec2<f32>(0.0, px.y), 0.0).rgb);
  let l_y2 = getLuma(textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(0.0, px.y), 0.0).rgb);

  let dx = (l_x1 - l_x2) * mix(1.0, 10.0, relief);
  let dy = (l_y1 - l_y2) * mix(1.0, 10.0, relief);

  let image_normal = normalize(vec3<f32>(dx, dy, 1.0));

  // 3. Mix Normals
  // Combine: Where pressed, we see Image Normal. Where not, Foil Normal.
  let final_normal = normalize(mix(foil_normal, image_normal, press_factor));

  // 4. Color
  let img_color_sample = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let img_color = img_color_sample.rgb;
  let foil_base = vec3<f32>(0.7, 0.7, 0.75); // Silver

  // If pressed, show more image color. If not, silver.
  let target_color = mix(foil_base, img_color, color_mix_amt);
  let pressedAlbedo = mix(foil_base, target_color, press_factor);
  // ── Idea: foil skip. Steep emboss slopes miss the die and show the paper.
  let steep = smoothstep(0.12, 0.55, 1.0 - image_normal.z);
  var final_albedo = mix(pressedAlbedo, vec3<f32>(0.94, 0.91, 0.84), steep * (0.2 + 0.8 * press_factor));
  // ── Idea 6: foil pinholing — sparse spots where the foil failed to transfer show the board beneath.
  let pinCell = floor(vec2<f32>(coord) / 3.0);
  let pinHole = step(0.9965, hash(pinCell + vec2<f32>(7.3, 1.9))) * (1.0 - press_factor);
  final_albedo = mix(final_albedo, img_color * 0.55 + vec3<f32>(0.25, 0.23, 0.2), clamp(pinHole, 0.0, 1.0) * 0.8);

  // 5. Lighting
  let light_dir = normalize(vec3<f32>(0.5 + sin(time * 0.8) * 0.4, -0.5 + cos(time * 0.6) * 0.35, 1.0));
  let view_dir = vec3<f32>(0.0, 0.0, 1.0);
  let half_dir = normalize(light_dir + view_dir);

  let NdotL = max(0.0, dot(final_normal, light_dir));
  let NdotH = max(0.0, dot(final_normal, half_dir));

  let spec_pow = mix(30.0, 10.0, press_factor);
  let spec = pow(NdotH, spec_pow) * 0.8;

  // Idea 1: anisotropic brushed-metal streaks — the brushing direction bends
  // to follow the local image-relief gradient where the foil is pressed,
  // instead of a fixed diagonal, so streaks visibly wrap around embossed
  // features (a true anisotropic brush, not a flat overlay pattern).
  let reliefTangent = normalize(vec2<f32>(-dy, dx) + vec2<f32>(1e-4));
  // ── Idea: brushed streak. The highlight widens along the brush tangent.
  let alongBrush = abs(dot(half_dir, normalize(vec3<f32>(reliefTangent, 0.0))));
  let aniso = pow(max(NdotH, 0.0), mix(46.0, 7.0, alongBrush));
  let brushFreq = mix(80.0, 260.0, roughness);
  let brushCoordFixed = (uv.x + uv.y) * brushFreq;
  let brushCoordRelief = dot(uv, reliefTangent) * brushFreq;
  let brushCoord = mix(brushCoordFixed, brushCoordRelief, press_factor);
  let brushed = sin(brushCoord - time * (4.0 + audio.y * 7.0));
  let spectral = 0.5 + 0.5 * cos(vec3<f32>(0.0, 2.094, 4.188) + brushed * 2.0 + time + audio.z * 2.0);
  var col = final_albedo * (0.3 + 0.7 * NdotL) + vec3<f32>(spec * 0.45 + aniso * 0.7) + spectral * (abs(brushed) * 0.08 + clickFront * 0.22 + audio.x * 0.08) * (0.3 + relief);

  // Idea 2: crinkle micro-fold shimmer — an extra high-frequency noise
  // octave gated right at the press boundary (where press_factor transitions
  // from silver to image), like foil catching light along a crease fold.
  let foldBand = 4.0 * press_factor * (1.0 - press_factor);
  let foldNoise = fbm(uv * noise_freq * 3.0 + time * 0.5);
  col = col + vec3<f32>(1.0, 0.95, 0.85) * foldBand * foldNoise * foldNoise * 0.6;

  // Tone mapping / clamp
  col = aces(max(col, vec3<f32>(0.0)));

  textureStore(writeTexture, coord, vec4<f32>(col, img_color_sample.a));
  textureStore(dataTextureA, coord, vec4<f32>(pressHeld, tNow8, 0.0, -164.5));

  // Pass through depth
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
