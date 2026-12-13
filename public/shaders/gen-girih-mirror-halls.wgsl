// ═══════════════════════════════════════════════════════════════════════════════
//  gen-girih-mirror-halls
//
//  Category: generative
//  Created: 2026-12-13
//
//  A receding mirror hall, not a flat star-rose. Five line directions (π/5)
//  lay girih straps on the walls. The cells between them are small mirror
//  shards. Tiles shrink toward a warm doorway. With a picture bound, each
//  shard holds a shifted crop of it. With none, the glass is candle-silver.
//  Strap, depth, glint, and mirror are spatial. Nothing multiplies the clock.
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash21(p: vec2<f32>) -> f32 {
  let q = fract(p * vec2<f32>(0.1031, 0.11369));
  let h = q.x * (q.y + 33.33) + q.y * (q.x + 33.33);
  return fract(h);
}

fn hash22(p: vec2<f32>) -> vec2<f32> {
  return vec2<f32>(hash21(p), hash21(p + vec2<f32>(19.1, 7.7)));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let dimsI = vec2<i32>(dims);
  let coord = vec2<i32>(gid.xy);
  if (any(coord >= dimsI)) { return; }

  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let t = u.config.x;
  let strapAmt = u.zoom_params.x;
  let hall = u.zoom_params.y;
  let glintAmt = u.zoom_params.z;
  let mirror = u.zoom_params.w;
  let bass = plasmaBuffer[0].x;
  let treble = plasmaBuffer[0].z;
  let mouse = u.zoom_config.yz;
  let down = u.zoom_config.w > 0.5;

  var srcSum = 0.0;
  for (var i = 0; i < 5; i = i + 1) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = srcSum > 0.02;
  let screen = vec2<f32>(suv.x, select(1.0 - suv.y, suv.y, hasSource));

  var vp = vec2<f32>(0.5 + 0.04 * sin(t * 0.08), 0.46);
  if (down) { vp = mix(vp, mouse, 0.7); }
  // One-point corridor: floor and ceiling rush at the doorway, side walls fold off.
  let zy = screen.y - vp.y;
  let tileScale = mix(1.2, 5.5, hall);
  let persp = tileScale * 0.18 / max(abs(zy), 0.01);
  let x = (screen.x - vp.x) * persp;
  let z = persp;
  var plane = vec2<f32>(x * 0.5, z);
  if (abs(x) > 1.15) {
    plane = vec2<f32>(z * 1.4, (abs(x) - 1.15) * 1.6);
  }
  let r = length(screen - vp);

  let strapW = mix(0.012, 0.07, strapAmt);
  var strap = 0.0;
  var lane = 0.0;
  for (var k = 0; k < 5; k = k + 1) {
    let ang = f32(k) * 0.62831853;
    let dir = vec2<f32>(cos(ang), sin(ang));
    let s = dot(plane, dir);
    let line = abs(fract(s) - 0.5);
    strap = max(strap, smoothstep(strapW, strapW * 0.25, line));
    lane = lane + floor(s);
  }

  let shard = min(abs(fract(plane.x * 2.5) - 0.5), abs(fract(plane.y * 2.5) - 0.5));
  let crack = smoothstep(0.045, 0.01, shard);
  let cell = floor(plane * 2.5);
  let j = hash22(cell + floor(lane));

  let candle = vec3<f32>(0.95, 0.62, 0.28) * exp(-r * 3.2) * (0.55 + 0.25 * sin(t * 0.2 + lane))
    + vec3<f32>(0.12, 0.13, 0.15);
  let silver = vec3<f32>(0.55, 0.58, 0.62) * (0.75 + 0.25 * j.x);
  var glass = mix(candle, silver, 0.45);
  if (hasSource) {
    let refl = clamp(vp + (j - 0.5) * 0.22 + (screen - vp) * (0.35 + 0.4 * j.y), vec2<f32>(0.0), vec2<f32>(1.0));
    let sampleUv = vec2<f32>(refl.x, select(1.0 - refl.y, refl.y, hasSource));
    let shot = textureSampleLevel(readTexture, u_sampler, sampleUv, 0.0).rgb;
    glass = mix(mix(candle, silver, mirror), shot, mirror);
  } else {
    glass = mix(candle, silver, mirror);
  }

  let wood = vec3<f32>(0.16, 0.09, 0.045);
  var col = mix(glass, wood, clamp(strap * 0.92, 0.0, 1.0));
  col = mix(col, wood * 0.45, crack * (1.0 - strap) * 0.85);

  let spark = step(0.985, hash21(cell + floor(vec2<f32>(t * 0.35, lane))));
  let crossing = strap * smoothstep(0.2, 0.85, strap);
  col = col + vec3<f32>(1.35, 1.05, 0.7) * (spark * 0.7 + crossing * 0.35) * glintAmt * (0.45 + treble * 0.8);

  let doorway = exp(-r * r / 0.004);
  col = col + vec3<f32>(1.4, 0.85, 0.4) * doorway * (0.35 + bass * 0.4);
  col = col * (0.42 + 0.58 * smoothstep(0.85, 0.12, r));

  col = clamp(col, vec3<f32>(0.0), vec3<f32>(8.0));
  let luma = dot(col, vec3<f32>(0.2126, 0.7152, 0.0722));
  let alpha = clamp(0.3 + 0.5 * luma + strap * 0.2, 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(acesToneMap(col), alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(r, 0.0, 1.0), 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, vec4<f32>(col, alpha));
}
