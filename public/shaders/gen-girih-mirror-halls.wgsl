// ═══════════════════════════════════════════════════════════════════════════════
//  gen-girih-mirror-halls
//
//  Category: generative
//  Created: 2026-12-13
//  Upgraded: 2026-12-21
//  Ideas: bevelled strap seams split light into a stained-glass fringe;
//         the held pointer is a hand lantern that rakes the seams and a
//         click throws a flash down the hall; a brass inlay line in each
//         strap shimmers on the mids and glances off the mirror shards
//  A packing: pre-ACES display RGBA (not read back)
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
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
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
  // Lights for the seams. `screen` and the pointer share one space here.
  let asp2 = vec2<f32>(aspect, 1.0);
  let toDoor = normalize((vp - screen) * asp2 + vec2<f32>(1e-4, 0.0));
  let toHand = (mouse - screen) * asp2;
  let handDir = normalize(toHand + vec2<f32>(1e-4, 0.0));
  let handLight = select(0.0, exp(-dot(toHand, toHand) / 0.07), down);
  // Flash: a click throws a front down the hall. Last four clicks only.
  var flashLight = 0.0;
  let nRip = min(u32(u.config.y), 50u);
  for (var c = 0u; c < min(nRip, 4u); c = c + 1u) {
    let rp = u.ripples[nRip - 1u - c];
    let age = t - rp.z;
    if (rp.z <= 0.0 || age < 0.0 || age > 3.0) { continue; }
    let cd = length((rp.xy - screen) * asp2);
    let fx = (cd - age * 0.5) / 0.07;
    flashLight = max(flashLight, exp(-fx * fx) * exp(-age * 1.2) * smoothstep(0.0, 0.05, age));
  }
  // Far tiles are smaller than a pixel: the seam detail fades out there.
  let nearFade = smoothstep(30.0, 6.0, persp);

  var strap = 0.0;
  var lane = 0.0;
  var seamDoor = vec3<f32>(0.0);
  var seamHand = vec3<f32>(0.0);
  var seamAll = vec3<f32>(0.0);
  var inlay = 0.0;
  for (var k = 0; k < 5; k = k + 1) {
    let ang = f32(k) * 0.62831853;
    let dir = vec2<f32>(cos(ang), sin(ang));
    let s = dot(plane, dir);
    let sd = fract(s) - 0.5;
    let line = abs(sd);
    strap = max(strap, smoothstep(strapW, strapW * 0.25, line));
    lane = lane + floor(s);
    // Seam dispersion: the bevel where strap meets glass. Red, green and blue
    // leave it at slightly different distances, so a lit seam shows a fringe.
    let sw = (vec3<f32>(line) - strapW * vec3<f32>(0.72, 1.0, 1.32)) / (strapW * 0.15 + 0.003);
    let band = exp(-sw * sw);
    let bevel = dir * sign(sd);
    let fd = max(dot(bevel, toDoor), 0.0);
    let fh = max(dot(bevel, handDir), 0.0);
    seamDoor += band * fd * fd;
    seamHand += band * fh * fh;
    seamAll += band;
    // Brass inlay: a thin metal line down the middle of the strap, with a
    // shimmer that runs along it. Each family is out of step with the next.
    let along = dot(plane, vec2<f32>(-dir.y, dir.x));
    let core = smoothstep(strapW * 0.3, strapW * 0.1, line);
    inlay += core * (0.5 + 0.5 * sin(along * 7.0 - t * 1.6 + f32(k) * 1.3));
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

  // Seam light: treble lets the doorway rake the seams that face it, the held
  // lantern lights the ones turned to the pointer, a flash lights all it crosses.
  let prism = vec3<f32>(1.7, 1.0, 1.6);
  let seamLight = seamDoor * clamp(treble, 0.0, 1.0) * exp(-r * 2.2) * 1.1
    + seamHand * handLight * 1.6
    + seamAll * flashLight * 0.7;
  col = col + prism * min(seamLight, vec3<f32>(3.0)) * nearFade;
  col = col + vec3<f32>(1.2, 0.85, 0.5) * (handLight * 0.12 + flashLight * 0.1);

  // Brass shimmer on the inlay, and its glance in the shards between the straps.
  let brass = vec3<f32>(1.25, 0.86, 0.34);
  let glance = pow(0.5 + 0.5 * sin(j.x * 6.2831853 + t * 1.1 + lane), 6.0);
  col = col + brass * mids * nearFade * (min(inlay, 1.5) * 1.1
    + glance * (1.0 - strap) * (1.0 - crack) * (0.12 + 0.5 * mirror));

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
