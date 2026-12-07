// ═══════════════════════════════════════════════════════════════════
//  Color Blindness
//  Category: image
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Low
//  Upgraded: 2026-09-06, 2026-11-15, 2026-12-07
//  Ideas: continuous type mix; confusion-axis assist from unused param; luminance restore; type-aligned confusion hatch; seam wipe wake; lost-colour fringe
//  A packing: ACES display RGBA; texel (0,0) holds seam state (r = held seam x, g = clock t mod 8 s, a = tag in (-249,-248])
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn mixMat(a: mat3x3<f32>, b: mat3x3<f32>, t: f32) -> mat3x3<f32> {
  return mat3x3<f32>(
    mix(a[0], b[0], t),
    mix(a[1], b[1], t),
    mix(a[2], b[2], t)
  );
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let resolution = u.config.zw;
  if (gid.x >= u32(resolution.x) || gid.y >= u32(resolution.y)) { return; }

  let uv = vec2<f32>(gid.xy) / resolution;
  let coord = vec2<i32>(gid.xy);
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;

  let typeParam = clamp(u.zoom_params.x, 0.0, 1.0);
  let severity = clamp(u.zoom_params.y * (1.0 + bass * 0.4), 0.0, 1.0);
  let splitMode = u.zoom_params.z > 0.5;
  let assist = clamp(u.zoom_params.w, 0.0, 1.0);

  let original = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let color = original.rgb;

  let protan = mat3x3<f32>(
    vec3<f32>(0.567, 0.558, 0.0),
    vec3<f32>(0.433, 0.442, 0.242),
    vec3<f32>(0.0, 0.0, 0.758)
  );
  let deutan = mat3x3<f32>(
    vec3<f32>(0.625, 0.7, 0.0),
    vec3<f32>(0.375, 0.3, 0.3),
    vec3<f32>(0.0, 0.0, 0.7)
  );
  let tritan = mat3x3<f32>(
    vec3<f32>(0.95, 0.0, 0.0),
    vec3<f32>(0.05, 0.433, 0.475),
    vec3<f32>(0.0, 0.567, 0.525)
  );

  let t = typeParam * 2.0;
  var m = mixMat(protan, deutan, clamp(t, 0.0, 1.0));
  m = mixMat(m, tritan, clamp(t - 1.0, 0.0, 1.0));

  var simulated = mix(color, m * color, severity);

  // ── Idea 1: luminance restore ───────────────────────────────────
  // The matrix changes confusion, not exposure. Source luma is put back.
  let srcL = dot(color, vec3<f32>(0.2126, 0.7152, 0.0722));
  let simL = dot(simulated, vec3<f32>(0.2126, 0.7152, 0.0722));
  simulated = clamp(simulated * (srcL / max(simL, 1e-3)), vec3<f32>(0.0), vec3<f32>(1.0));

  // ── Idea 3: seam wipe wake ──────────────────────────────────────
  // The divider is a comparison wiper. Its held position chases the pointer
  // (tau 0.12 s, real time); the strip it just swept ramps between the two
  // views instead of flipping, with a faint ghost divider. State: C texel (0,0).
  let seamX = u.zoom_config.y;
  let clock = u.config.x - floor(u.config.x / 8.0) * 8.0;
  let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  var dtS = clock - st.g;
  dtS = select(dtS, dtS + 8.0, dtS < 0.0);
  let stValid = st.a <= -248.0 && st.a > -249.0 && dtS <= 0.5;
  let heldX = select(seamX, seamX + (clamp(st.r, -0.2, 1.2) - seamX) * exp(-dtS / 0.12), stValid);
  let wakeW = abs(heldX - seamX);
  let showOriginal = splitMode && (uv.x < seamX);
  var finalColor = select(simulated, color, showOriginal);
  // Uniform branch: the wake costs nothing while the divider is still.
  if (splitMode && wakeW > 0.002) {
    let wakeLo = min(heldX, seamX);
    if (uv.x >= wakeLo && uv.x <= wakeLo + wakeW) {
      // 1 at the held edge (wipe done), 0 at the live seam (old view still showing).
      let caughtUp = 1.0 - clamp(abs(uv.x - heldX) / wakeW, 0.0, 1.0);
      // Swept strip: blend back toward the view it showed before the wiper passed.
      let wasOriginal = select(simulated, color, !showOriginal);
      finalColor = mix(wasOriginal, finalColor, smoothstep(0.0, 1.0, caughtUp));
    }
    let ghost = smoothstep(0.004, 0.0, abs(uv.x - heldX)) * min(wakeW * 12.0, 0.5);
    finalColor = clamp(finalColor + ghost * 0.35, vec3<f32>(0.0), vec3<f32>(1.0));
  }

  // ── Idea 4: lost-colour fringe ──────────────────────────────────
  // A thin band on the simulated side of the seam adds back the colour the
  // deficiency removes, so the comparison edge shows what is lost.
  let fringeD = uv.x - seamX;
  if (splitMode && fringeD >= 0.0 && fringeD < 0.03) {
    finalColor = clamp(finalColor + max(color - simulated, vec3<f32>(0.0)) * smoothstep(0.03, 0.0, fringeD) * 1.2,
                       vec3<f32>(0.0), vec3<f32>(1.0));
  }

  let seamDist = abs(uv.x - u.zoom_config.y);
  let seam = select(0.0, smoothstep(0.004, 0.0, seamDist) * mids, splitMode);
  finalColor = clamp(finalColor + seam, vec3<f32>(0.0), vec3<f32>(1.0));

  let shift = length(simulated - color);
  // ── Idea 2: type-aligned confusion hatch ────────────────────────
  // Protan is nearly horizontal, deutan diagonal, tritan vertical.
  // Assist still sets how much of the hatch is drawn.
  let deutanW = clamp(t, 0.0, 1.0);
  let tritanW = clamp(t - 1.0, 0.0, 1.0);
  var axis = mix(vec2<f32>(1.0, 0.08), vec2<f32>(0.82, 0.35), deutanW);
  axis = mix(axis, vec2<f32>(0.12, 1.0), tritanW);
  let hatch = step(0.55, fract(dot(uv, axis) * 90.0));
  finalColor = mix(finalColor, mix(finalColor, vec3<f32>(shift), hatch * 0.65), assist * smoothstep(0.04, 0.18, shift));

  let display = acesToneMap(finalColor);
  let alpha = clamp(original.a * 0.6 + shift + seam, 0.0, 1.0);
  let outCol = vec4<f32>(display, alpha);

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeTexture, coord, outCol);
  var aOut = outCol;
  if (gid.x == 0u && gid.y == 0u) {
    aOut = vec4<f32>(heldX, clock, 0.0, -248.0 - 0.99 * fract(u.config.x / 8.0));
  }
  textureStore(dataTextureA, coord, aOut);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
