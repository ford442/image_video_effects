// ═══════════════════════════════════════════════════════════════════
//  Quantum Liquid-Metal Chronosphere
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-12-14
//  Ideas: persistent capillary-wave skin (multipass ripple field drives the SDF);
//         ripple-thickness thin film; crest caustic glints
//  A packing: rgb = ACES display (C read back as radial echo in the void),
//             a = capillary skin h,hPrev 12-bit pair (written by the -ripple pass)
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

// Math and Noise functions
fn rot(a: f32) -> mat2x2<f32> {
  let s = sin(a);
  let c = cos(a);
  return mat2x2<f32>(c, -s, s, c);
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
  let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
  return mix(b, a, h) - k * h * (1.0 - h);
}

fn hash33(p3_in: vec3<f32>) -> vec3<f32> {
    var p3 = fract(p3_in * vec3<f32>(0.1031, 0.1030, 0.0973));
    p3 = p3 + dot(p3, p3.yxz + 33.33);
    return fract((p3.xxy + p3.yxx) * p3.zyx);
}

// 3D Simplex noise
fn simplex3(p: vec3<f32>) -> f32 {
    let K1 = 0.333333333;
    let K2 = 0.166666667;
    let i = floor(p + (p.x + p.y + p.z) * K1);
    let d0 = p - (i - (i.x + i.y + i.z) * K2);

    let e = step(vec3<f32>(0.0), d0 - d0.yzx);
    let i1 = e * (1.0 - e.zxy);
    let i2 = 1.0 - e.zxy * (1.0 - e);

    let d1 = d0 - (i1 - 1.0 * K2);
    let d2 = d0 - (i2 - 2.0 * K2);
    let d3 = d0 - (1.0 - 3.0 * K2);

    var h = max(0.6 - vec4<f32>(dot(d0, d0), dot(d1, d1), dot(d2, d2), dot(d3, d3)), vec4<f32>(0.0));
    let n = h * h * h * h * vec4<f32>(
        dot(d0, hash33(i) - 0.5),
        dot(d1, hash33(i + i1) - 0.5),
        dot(d2, hash33(i + i2) - 0.5),
        dot(d3, hash33(i + 1.0) - 0.5)
    );
    return dot(n, vec4<f32>(52.0));
}

// Capillary skin from the -ripple pass, stored in C.a as a 12-bit (h, hPrev) pair.
fn skinUnpack(v: f32) -> f32 {
  if (v <= 0.0) { return 0.0; }
  let hi = floor(v / 4096.0);
  return (v - hi * 4096.0) / 4095.0 * 2.0 - 1.0;
}

fn skinAtPx(px: vec2<f32>) -> f32 {
  let res = vec2<i32>(u.config.zw);
  let q = px - 0.5;
  let b = vec2<i32>(floor(q));
  let f = q - floor(q);
  let hi = res - vec2<i32>(1);
  let h00 = skinUnpack(textureLoad(dataTextureC, clamp(b, vec2<i32>(0), hi), 0).a);
  let h10 = skinUnpack(textureLoad(dataTextureC, clamp(b + vec2<i32>(1, 0), vec2<i32>(0), hi), 0).a);
  let h01 = skinUnpack(textureLoad(dataTextureC, clamp(b + vec2<i32>(0, 1), vec2<i32>(0), hi), 0).a);
  let h11 = skinUnpack(textureLoad(dataTextureC, clamp(b + vec2<i32>(1, 1), vec2<i32>(0), hi), 0).a);
  return mix(mix(h00, h10, f.x), mix(h01, h11, f.x), f.y);
}

// Screen pixel a world point projects to (eye at z = 4, rd = (uv, -1)).
fn worldToPx(p: vec3<f32>) -> vec2<f32> {
  let res = u.config.zw;
  return p.xy / max(4.0 - p.z, 0.5) * res.y + 0.5 * res;
}

fn surfaceModes(p: vec3<f32>, time: f32) -> vec2<f32> {
  let theta = atan2(p.z, p.x);
  let latitude = atan2(p.y, max(length(p.xz), 0.001));
  let flowSpeed = u.zoom_params.z;
  let surfaceTension = u.zoom_params.y;
  let audio = plasmaBuffer[0].xyz;

  // Idea 1: low and high capillary modes split as surface tension rises.
  let low_mode = sin(theta * 2.0 - time * flowSpeed * 0.65) * cos(latitude * 3.0);
  let high_mode = sin(theta * 7.0 + time * flowSpeed * 1.35) * cos(latitude * 9.0);
  let split = clamp((surfaceTension - 0.1) / 1.9, 0.0, 1.0);
  let capillary = mix(low_mode * 0.13, low_mode * 0.07 + high_mode * 0.055, split) *
    surfaceTension * (1.0 + audio.x * 0.12)
    + low_mode * high_mode * 0.025 * surfaceTension;

  // Idea 2: latitude bands rotate differentially instead of as a rigid shell.
  let differential_rate = 0.45 + 0.75 * pow(abs(sin(latitude)), 1.5);
  let band = 0.5 + 0.5 * sin(latitude * 11.0 + theta * 1.5 -
    time * flowSpeed * differential_rate + audio.y * 0.12);
  return vec2<f32>(capillary, band);
}

fn map(p_in: vec3<f32>, time: f32) -> f32 {
  var p = p_in;
  let fluidDensity = u.zoom_params.x;
  let surfaceTension = u.zoom_params.y;
  let flowSpeed = u.zoom_params.z;

  // Chronosphere domain folding
  let r = length(p);
  let chronoDistortion = sin(r * 4.0 - time * flowSpeed) * 0.2;
  let modes = surfaceModes(p, time);
  let band_ridge = (modes.y - 0.5) * 0.055 * surfaceTension;
  let baseSphere = r - (1.5 + chronoDistortion + modes.x + band_ridge);

  let noiseP = p * (1.0 + fluidDensity * 2.0) + time * flowSpeed * 0.5;
  let displacement = simplex3(noiseP) * surfaceTension;

  var d = baseSphere + displacement;

  // Mouse Gravity Well
  if (u.zoom_config.w > 0.0) {
      // Rescue: pointer is y-down and gen rows present y-up; match the camera's uv scale.
      let aspect = u.config.z / u.config.w;
      let mouse_uv = vec2<f32>((u.zoom_config.y - 0.5) * aspect, 0.5 - u.zoom_config.z);
      let mouse_ray = normalize(vec3<f32>(mouse_uv.x * 2.0, mouse_uv.y * 2.0, 1.0)); // toward the camera
      // Distance from point to ray
      let t_ray = dot(p, mouse_ray);
      let closest_p = mouse_ray * t_ray;
      let dist_to_ray = length(p - closest_p);
      // Idea 3: Rayleigh–Plateau beading — the tendril necks into droplets
      // along the pull ray; higher surface tension = fewer, fatter beads.
      let beadK = mix(14.0, 6.0, clamp((surfaceTension - 0.1) / 1.9, 0.0, 1.0));
      let bead = 0.5 + 0.5 * cos(t_ray * beadK - time * flowSpeed * 1.5);
      let neck = mix(1.0, 3.2, (1.0 - bead) * smoothstep(1.2, 1.8, t_ray));
      let pull = exp(-dist_to_ray * 3.0 * neck) * 0.8;
      d = smin(d, baseSphere - pull, 0.5);
  }

  // Idea 1: persistent capillary-wave skin. Clicks, pointer and bass rain excite a
  // wave-equation field (the -ripple pass); it bends the shell near the surface only.
  if (abs(baseSphere) < 0.35 && p.z > 0.0) {
    d -= skinAtPx(worldToPx(p)) * 0.09 * (0.6 + surfaceTension * 0.4);
  }

  return d;
}

fn calcNormal(p: vec3<f32>, time: f32) -> vec3<f32> {
    let e = vec2<f32>(1.0, -1.0) * 0.5773 * 0.001;
    return normalize(
        e.xyy * map(p + e.xyy, time) +
        e.yyx * map(p + e.yyx, time) +
        e.yxy * map(p + e.yxy, time) +
        e.xxx * map(p + e.xxx, time)
    );
}

fn palette(t: f32) -> vec3<f32> {
    let a = vec3<f32>(0.5, 0.5, 0.5);
    let b = vec3<f32>(0.5, 0.5, 0.5);
    let c = vec3<f32>(1.0, 1.0, 1.0);
    let d = vec3<f32>(0.263, 0.416, 0.557);
    return a + b * cos(6.28318 * (c * t + d));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let coord = vec2<i32>(id.xy);
    let resolution = vec2<f32>(u.config.zw);
    if (f32(coord.x) >= resolution.x || f32(coord.y) >= resolution.y) { return; }

    let uv = (vec2<f32>(coord) - 0.5 * resolution) / resolution.y;
    let time = u.config.x;
    let iridescenceShift = u.zoom_params.w;
    let audio = plasmaBuffer[0].xyz;

    let ro = vec3<f32>(0.0, 0.0, 4.0);
    let rd = normalize(vec3<f32>(uv, -1.0));

    var t = 0.0;
    var d = 0.0;
    for(var i = 0; i < 100; i++) {
        let p = ro + rd * t;
        d = map(p, time);
        if (d < 0.001 || t > 10.0) { break; }
        t += d;
    }

    var color = vec3<f32>(0.05, 0.05, 0.06); // Dark void background
    var alpha = 0.04;
    let hit = t < 10.0;

    if (hit) {
        let p = ro + rd * t;
        let n = calcNormal(p, time);
        let modes = surfaceModes(p, time);

        let viewDir = normalize(ro - p);
        let ndotv = max(dot(n, viewDir), 0.0);

        // Iridescent Thin-film interference
        let baseColor = vec3<f32>(0.1, 0.1, 0.15);

        // Lighting
        let lightDir = normalize(vec3<f32>(1.0, 1.0, 1.0));
        let diffuse = max(dot(n, lightDir), 0.0);
        let specular = pow(max(dot(reflect(-lightDir, n), viewDir), 0.0), 32.0);

        // Fresnel
        let fresnel = pow(1.0 - ndotv, 3.0);

        // Idea 2: ripple-thickness thin film — crests are thicker film, so the
        // interference colour slides along the palette with the skin height.
        let spx = worldToPx(p);
        let skin = skinAtPx(spx);
        let iridescence = palette(ndotv * 2.0 + time * 0.2 + iridescenceShift + skin * 0.6);
        color = baseColor * diffuse + iridescence * fresnel + vec3<f32>(1.0) * specular;

        // Idea 3: crest caustic glints — sharp convex crests focus the key light.
        let curv = skinAtPx(spx + vec2<f32>(1.5, 0.0)) + skinAtPx(spx - vec2<f32>(1.5, 0.0))
                 + skinAtPx(spx + vec2<f32>(0.0, 1.5)) + skinAtPx(spx - vec2<f32>(0.0, 1.5)) - 4.0 * skin;
        let glint = smoothstep(0.02, 0.08, -curv) * (0.4 + 0.6 * diffuse);
        color += vec3<f32>(1.0, 0.96, 0.88) * glint * 0.55;

        // Differential bands tint and polish the existing thin-film material.
        let band_edge = pow(abs(modes.y * 2.0 - 1.0), 5.0);
        let band_color = palette(iridescenceShift + modes.y * 0.7 + time * 0.06);
        color += band_color * band_edge * (0.18 + fresnel * 0.42 + audio.z * 0.08);
        let liquidRim = pow(1.0 - ndotv, 7.0) * (0.65 + 0.35 * modes.y);
        color += iridescence * liquidRim * 0.4;

        // Ambient Occlusion pseudo
        let ao = clamp(map(p + n * 0.5, time) * 2.0, 0.0, 1.0);
        color *= ao;
        alpha = clamp(0.2 + fresnel * 0.5 + specular * 0.2 + band_edge * 0.22, 0.0, 1.0);
    }

    // Ethereal bloom / glow (basic distance based)
    let glow = exp(-t * 0.15) * 0.2 * palette(time * 0.1);
    color += glow;

    var display = vec4<f32>(acesToneMap(max(color, vec3<f32>(0.0))), alpha);

    // Idea 4: chrono echo shells — exact C loads from a radially contracted
    // coord, so earlier frames expand outward; a pulsing gain bands them into shells.
    if (!hit) {
        let center = 0.5 * resolution;
        let echoScale = 0.985 - u.zoom_params.z * 0.004;
        let srcF = center + (vec2<f32>(coord) - center) * echoScale;
        let src = clamp(vec2<i32>(srcF), vec2<i32>(0), vec2<i32>(resolution) - vec2<i32>(1));
        let prev = textureLoad(dataTextureC, src, 0);
        let shellGain = 0.9 * (0.72 + 0.28 * sin(time * u.zoom_params.z * 2.2 + audio.x * 1.5));
        display = vec4<f32>(max(display.rgb, prev.rgb * shellGain), display.a);
    }
    let source_depth = textureLoad(readDepthTexture, coord, 0).r;
    let depth = select(source_depth, clamp(1.0 - t / 10.0, 0.0, 1.0), hit);
    textureStore(writeTexture, coord, display);
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    // A.rgb carries the display for the echo; A.a hands the skin field to the next frame.
    textureStore(dataTextureA, coord, vec4<f32>(display.rgb, textureLoad(dataTextureC, coord, 0).a));
}