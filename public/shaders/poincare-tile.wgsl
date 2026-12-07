// ═══════════════════════════════════════════════════════════════════
//  Hyperbolic Tiling
//  Category: artistic
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-10-19, 2026-11-30, 2026-12-07
//  Ideas: geodesic ink on the sector boundary; vertex cusps where q-rays meet the rim;
//         reflection parity (odd sectors mirror the image); equidistant rings (hyperbolic metric);
//         true {p,q} polygon net (orthogonal-circle inversion folds, bass thickens it);
//         reflection-count tile two-colouring (mids deepen it);
//         isometry wake of the {p,q} net (edges leave a cooling afterimage along the flow, held in A.a → C);
//         tile-generation steps (each inversion generation one value step deeper, Circle-Limit diminution)
//  A packing: A.rgb = ACES display RGB (= writeTexture rgb); A.a = −(net wake) − 1e-4 inside the disk (C.a < 0 is
//             the validity sentinel: zero C / another effect's C read as no wake); 0.4 outside the disk.
//             writeTexture alpha unchanged.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}
// zoom_params: x=Curvature, y=Symmetry, z=AnimSpeed, w=TileScale

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const WAKE_DECAY: f32 = 0.88; // per-frame net-wake decay (frame-rate dependent by construction)
const IDEA_7: f32 = 1.0;
const IDEA_8: f32 = 1.0;

// Complex number operations
fn cmul(a: vec2<f32>, b: vec2<f32>) -> vec2<f32> {
  return vec2<f32>(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x);
}

fn cdiv(a: vec2<f32>, b: vec2<f32>) -> vec2<f32> {
  let denom = b.x * b.x + b.y * b.y;
  return vec2<f32>((a.x * b.x + a.y * b.y) / denom, (a.y * b.x - a.x * b.y) / denom);
}

fn cconj(z: vec2<f32>) -> vec2<f32> {
  return vec2<f32>(z.x, -z.y);
}

fn cabs(z: vec2<f32>) -> f32 {
  return length(z);
}

fn cexp(z: vec2<f32>) -> vec2<f32> {
  var r = exp(z.x);
  return vec2<f32>(r * cos(z.y), r * sin(z.y));
}

fn clog(z: vec2<f32>) -> vec2<f32> {
  return vec2<f32>(log(length(z)), atan2(z.y, z.x));
}

// Möbius transformation: (az + b) / (cz + d)
fn mobius(z: vec2<f32>, a: vec2<f32>, b: vec2<f32>, c: vec2<f32>, d: vec2<f32>) -> vec2<f32> {
  var num = cmul(a, z) + b;
  var den = cmul(c, z) + d;
  return cdiv(num, den);
}

// Hyperbolic translation in Poincaré disk
fn hyperbolicTranslate(z: vec2<f32>, t: vec2<f32>) -> vec2<f32> {
  // Möbius transformation for translation
  var num = z + t;
  var den = cmul(cconj(t), z) + vec2<f32>(1.0, 0.0);
  return cdiv(num, den);
}

// Hyperbolic rotation
fn hyperbolicRotate(z: vec2<f32>, angle: f32) -> vec2<f32> {
  let c = cos(angle);
  let s = sin(angle);
  return vec2<f32>(z.x * c - z.y * s, z.x * s + z.y * c);
}

// Distance in Poincaré disk
fn hyperbolicDist(z1: vec2<f32>, z2: vec2<f32>) -> f32 {
  let delta = cdiv(z1 - z2, vec2<f32>(1.0, 0.0) - cmul(cconj(z2), z1));
  let d = length(delta);
  return 2.0 * atanh(d);
}

fn atanh(x: f32) -> f32 {
  return 0.5 * log((1.0 + x) / (1.0 - x));
}

// Regular polygon tiling parameters
fn getPolyParams(symmetry: f32) -> vec3<f32> {
  // p-gon, q at each vertex
  var p = floor(symmetry * 4.0 + 3.0); // 3 to 7
  var q = floor(symmetry * 2.0 + 3.0); // 3 to 5
  let angle = PI / p;
  return vec3<f32>(p, q, angle);
}

// Map point to fundamental domain
fn toFundamentalDomain(z: vec2<f32>, p: f32, q: f32) -> vec2<f32> {
  var w = z;
  let maxIter = 50;
  
  for (var i = 0; i < maxIter; i = i + 1) {
    // Reflect across edges of hyperbolic polygon
    var angle = atan2(w.y, w.x);
    var sector = floor(angle / (TAU / p) + 0.5);
    var sectorAngle = sector * TAU / p;
    
    // Rotate to first sector
    let c = cos(-sectorAngle);
    var s = sin(-sectorAngle);
    w = vec2<f32>(w.x * c - w.y * s, w.x * s + w.y * c);
    
    // Check if in fundamental domain
    if (w.y >= 0.0 && atan2(w.y, w.x) < PI / p) {
      break;
    }
    
    // Reflect if needed
    if (w.y < 0.0) {
      w.y = -w.y;
    }
  }
  
  return w;
}

// HSV to RGB
fn hsv2rgb(h: f32, s: f32, v: f32) -> vec3<f32> {
  var c = v * s;
  var x = c * (1.0 - abs((h * 6.0) % 2.0 - 1.0));
  let m = v - c;
  
  var rgb: vec3<f32>;
  let hi = i32(floor(h * 6.0)) % 6;
  if (hi == 0) { rgb = vec3<f32>(c, x, 0.0); }
  else if (hi == 1) { rgb = vec3<f32>(x, c, 0.0); }
  else if (hi == 2) { rgb = vec3<f32>(0.0, c, x); }
  else if (hi == 3) { rgb = vec3<f32>(0.0, x, c); }
  else if (hi == 4) { rgb = vec3<f32>(x, 0.0, c); }
  else { rgb = vec3<f32>(c, 0.0, x); }
  
  return rgb + vec3<f32>(m);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let size = vec2<u32>(u32(u.config.z), u32(u.config.w));
  let coord = gid.xy;
  if (coord.x >= size.x || coord.y >= size.y) { return; }
  
  var uv = vec2<f32>(f32(coord.x), f32(coord.y)) / vec2<f32>(f32(size.x), f32(size.y));
  let time = u.config.x;
  
  // Parameters
  let curvature = mix(0.3, 0.95, u.zoom_params.x);
  let symmetry = u.zoom_params.y;
  let animSpeed = mix(0.1, 1.0, u.zoom_params.z);
  let tileScale = mix(0.5, 2.0, u.zoom_params.w);
  
  // Map to centered coordinates (-1 to 1)
  let aspect = u.config.z / u.config.w;
  var z = (uv - vec2<f32>(0.5)) * 2.0;
  z.x = z.x * aspect;
  
  // Scale to disk
  z = z * curvature;
  
  // Check if inside disk
  var r = length(z);
  
  if (r >= 1.0) {
    let edgeColor = aces(vec3<f32>(0.05, 0.05, 0.1));
    let outside = vec4<f32>(edgeColor, 0.4);
    textureStore(writeTexture, vec2<i32>(coord), outside);
    textureStore(dataTextureA, vec2<i32>(coord), outside);
    textureStore(writeDepthTexture, vec2<i32>(coord), vec4<f32>(0.0, 0.0, 0.0, 0.0));
    return;
  }
  
  // Mouse interaction - use as center of transformation
  var mouse = vec2<f32>(u.zoom_config.y, u.zoom_config.z);
  let mouseZ = (mouse - vec2<f32>(0.5)) * 2.0 * curvature * 0.5;
  
  // Animated translation
  let animT = vec2<f32>(
    sin(time * animSpeed * 0.3) * 0.3,
    cos(time * animSpeed * 0.4) * 0.3
  );
  
  // Apply hyperbolic transformations
  var w = z;
  
  // Translate by mouse position
  if (length(mouseZ) < 0.9) {
    w = hyperbolicTranslate(w, mouseZ * 0.5);
  }
  
  // Animated rotation
  w = hyperbolicRotate(w, time * animSpeed * 0.5);
  
  // Apply translation animation
  w = hyperbolicTranslate(w, animT * 0.3);
  
  // Get polygon parameters
  let polyParams = getPolyParams(symmetry);
  var p = polyParams.x;
  var q = polyParams.y;
  
  // Map to fundamental domain (tiling)
  var tiledZ = w;
  var tileIndex = 0.0;
  
  // Simple angular tiling
  var angle = atan2(tiledZ.y, tiledZ.x);
  var sector = floor(angle / (TAU / p) + 0.5);
  tileIndex = sector;
  
  // Reflect to canonical sector
  var sectorAngle = sector * TAU / p;
  var c = cos(-sectorAngle);
  var s = sin(-sectorAngle);
  tiledZ = vec2<f32>(tiledZ.x * c - tiledZ.y * s, tiledZ.x * s + tiledZ.y * c);
  
  // Radial scaling for tile pattern
  let hypR = length(tiledZ);
  let logR = log(hypR + 0.001);
  let tiledR = fract(logR * tileScale + time * animSpeed * 0.2);
  
  // Map to texture UV
  var texUV = vec2<f32>(
    tiledR * cos(atan2(tiledZ.y, tiledZ.x) + tileIndex * 0.5),
    tiledR * sin(atan2(tiledZ.y, tiledZ.x) + tileIndex * 0.5)
  ) * 0.5 + vec2<f32>(0.5);
  
  // Alternative: direct mapping with scaling
  texUV = fract(w * tileScale * 0.5 + vec2<f32>(0.5));

  // Idea 3 — reflection parity. In a reflection-group tiling neighbouring tiles are mirror
  // images: odd sectors sample the image reflected across their own axis (conjugate in the
  // canonical frame, rotated back).
  let parity = step(0.25, abs(fract(sector * 0.5)));
  let mirrorZ = vec2<f32>(tiledZ.x, -tiledZ.y);
  let sCos = cos(sectorAngle);
  let sSin = sin(sectorAngle);
  let wMirror = vec2<f32>(mirrorZ.x * sCos - mirrorZ.y * sSin, mirrorZ.x * sSin + mirrorZ.y * sCos);
  texUV = select(texUV, fract(wMirror * tileScale * 0.5 + vec2<f32>(0.5)), parity > 0.5);
  
  // Ripple effects in hyperbolic space
  for (var i = 0; i < 50; i = i + 1) {
    let ripple = u.ripples[i];
    if (ripple.z > 0.0) {
      let rippleAge = time - ripple.z;
      if (rippleAge > 0.0 && rippleAge < 3.0) {
        let rippleZ = (ripple.xy - vec2<f32>(0.5)) * 2.0 * curvature;
        if (length(rippleZ) < 0.9) {
          let dist = hyperbolicDist(w, rippleZ);
          let wave = sin(dist * 5.0 - rippleAge * 3.0) * 0.02;
          let fade = 1.0 - rippleAge / 3.0;
          texUV = texUV + vec2<f32>(wave * fade);
        }
      }
    }
  }
  
  // Sample source texture
  let sourceColor = textureSampleLevel(readTexture, u_sampler, clamp(texUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, clamp(texUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
  
  // Add tile boundary visualization
  let boundaryDist = min(abs(tiledZ.y), abs(tiledZ.x * tan(PI / p) - abs(tiledZ.y)));
  let boundary = smoothstep(0.01, 0.02, boundaryDist);
  
  // Hyperbolic shading - darken towards edge
  let edgeDarken = 1.0 - pow(r, 4.0);
  
  // Tile coloring based on sector
  let tileHue = fract(tileIndex / p + time * 0.1);
  let tileColor = hsv2rgb(tileHue, 0.3, 0.8);
  
  // Combine
  var finalColor = sourceColor.rgb * boundary * edgeDarken;
  finalColor = mix(finalColor, tileColor * edgeDarken, 0.1);
  
  // Add subtle glow at center
  let centerGlow = exp(-r * 3.0) * 0.2;
  finalColor = finalColor + vec3<f32>(centerGlow);

  // Idea 1 — geodesic ink on the sector boundary.
  let ink = 1.0 - smoothstep(0.0, 0.008, boundaryDist);
  finalColor = mix(finalColor, vec3<f32>(0.03, 0.04, 0.07), ink * 0.85);

  // Idea 2 — vertex cusps: q-fold rays brighten where they meet the disk rim.
  let diskAngle = atan2(z.y, z.x);
  let qCount = max(q, 3.0);
  let qStep = TAU / qCount;
  let qSpoke = abs(fract((diskAngle + 0.5 * qStep) / qStep) - 0.5);
  let cusp = smoothstep(0.045, 0.0, qSpoke) * smoothstep(0.78, 0.98, r);
  finalColor = finalColor + vec3<f32>(0.75, 0.84, 1.0) * cusp;

  // Idea 4 — equidistant rings. Circles at equal hyperbolic distance d = 2·atanh|w| from the
  // moving centre: fixed width in hyperbolic units, so they crowd and thin toward the rim.
  let hypD = 2.0 * atanh(min(length(w), 0.999));
  let ringD = abs(fract(hypD * 1.2 - time * animSpeed * 0.15 + 0.5) - 0.5);
  let ring = (1.0 - smoothstep(0.0, 0.05, ringD)) * edgeDarken;
  finalColor = finalColor + vec3<f32>(0.35, 0.45, 0.65) * ring * 0.22;

  // Idea 5 — true {p,q} polygon net. The regular p-gon of a {p,q} tiling has edges on circles
  // orthogonal to the rim: centre D = cos(pi/q)/k, radius R = sin(pi/p)/k, k = sqrt(cos^2(pi/q) - sin^2(pi/p))
  // (D^2 = 1 + R^2). Fold w into the fundamental domain: rotate into the nearest edge sector, mirror,
  // and invert in the edge circle while outside the central polygon. |dz'/dz| = R^2/|z-c|^2 is
  // accumulated so the ink stays a constant on-screen width. Only hyperbolic {p,q} (k^2 > 0) are drawn.
  let audio = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.0));
  let cq = cos(PI / q);
  let sp = sin(PI / p);
  let k2 = cq * cq - sp * sp;
  let hyperbolic = step(0.02, k2);
  let kInv = inverseSqrt(max(k2, 0.02));
  let cD = cq * kInv;
  let cR = sp * kInv;
  var fz = w;
  var scl = 1.0;
  var folds = 0.0;
  for (var i = 0; i < 10; i = i + 1) {
    let a = atan2(fz.y, fz.x);
    let sa = floor(a / (TAU / p) + 0.5) * (TAU / p);
    let ca = cos(sa);
    let sb = sin(sa);
    fz = vec2<f32>(fz.x * ca + fz.y * sb, -fz.x * sb + fz.y * ca);
    let dc = fz - vec2<f32>(cD, 0.0);
    let d2 = dot(dc, dc);
    if (d2 >= cR * cR) { break; }
    fz = vec2<f32>(cD, 0.0) + dc * (cR * cR / d2);
    scl = scl * (cR * cR / d2);
    folds = folds + 1.0;
  }
  let edgeD = abs(length(fz - vec2<f32>(cD, 0.0)) - cR) / max(scl, 1e-4);
  let netW = 0.0035 * (1.0 + 0.8 * audio.x);
  let net = (1.0 - smoothstep(netW * 0.5, netW * 1.5, edgeD)) * hyperbolic * smoothstep(0.995, 0.9, r);
  finalColor = mix(finalColor, vec3<f32>(0.92, 0.86, 0.70) * (0.8 + 0.5 * audio.x), net * 0.75);

  // Idea 6 — reflection-count two-colouring. Every reflection-group tiling is two-coloured by the
  // parity of the reflections that reach a tile; promote the fold count to that colouring
  // (warm = even, cool = odd), faded toward the rim with the existing edge darkening.
  let foldOdd = fract(folds * 0.5) * 2.0;
  let tint = mix(vec3<f32>(1.12, 1.02, 0.86), vec3<f32>(0.80, 0.92, 1.16), foldOdd);
  let tintAmt = hyperbolic * edgeDarken * (0.7 + 0.3 * audio.y);
  finalColor = finalColor * mix(vec3<f32>(1.0), tint, tintAmt);

  // Idea 8 — tile-generation steps. Escher's Circle Limit figures shrink generation by generation;
  // here each inversion generation (the fold count of Idea 5) is one value step deeper and a touch
  // cooler, so the recursion toward the rim reads as discrete rings of tiles, not one smooth ramp.
  let gen = min(folds, 6.0) * hyperbolic * IDEA_8;
  finalColor = finalColor * vec3<f32>(pow(0.9, gen), pow(0.92, gen), pow(0.96, gen));

  // Idea 7 — isometry wake of the {p,q} net (THE READ). The tiling moves by a continuous isometry;
  // its polygon edges leave a short cooling afterimage along the isometry's own flow lines (which
  // crowd toward the rim, where hyperbolic motion slows on screen). Last frame's wake is read exactly
  // from C.a at this texel; only the net carries history, the tiled photo is never blended with C.
  let histA = textureLoad(dataTextureC, vec2<i32>(coord), 0).a;
  let prevWake = select(0.0, clamp(-histA, 0.0, 1.0), histA < 0.0);
  let wake = max(net, WAKE_DECAY * prevWake) * IDEA_7;
  let wakeTail = max(wake - net, 0.0) * hyperbolic;
  finalColor = mix(finalColor, vec3<f32>(0.55, 0.68, 0.95) * (0.75 + 0.4 * audio.x), clamp(wakeTail * 0.6, 0.0, 0.6));

  let alpha = clamp(sourceColor.a * boundary * 0.7 + ink * 0.35 + cusp * 0.45 + ring * 0.08 + net * 0.3 + 0.12, 0.0, 1.0);
  let display = aces(max(finalColor, vec3<f32>(0.0)));
  let outColor = vec4<f32>(display, alpha);
  textureStore(writeTexture, vec2<i32>(coord), outColor);
  textureStore(dataTextureA, vec2<i32>(coord), vec4<f32>(display, -wake - 1e-4));
  textureStore(writeDepthTexture, vec2<i32>(coord), vec4<f32>(depth * edgeDarken, 0.0, 0.0, 0.0));
}
