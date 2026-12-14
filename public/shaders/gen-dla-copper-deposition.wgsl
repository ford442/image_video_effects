// ═══════════════════════════════════════════════════════════════════
//  Diffusion-Limited Aggregation Copper Deposition
//  Category: generative
//  Features: persistent-state, mouse-driven, click-seeded, audio-reactive,
//            upgraded-rgba, semantic-alpha, aces-tone-map
//  Complexity: High
//  Upgraded: 2026-10-10, 2026-10-25, 2026-12-14
//  Ideas: tip screening; growth-front sheen; dendrite twin; electrolyte meniscus; annealing grain; current crowding;
//         cupric-blue electrolyte (Cu2+ colours the bath, depleted halos around the deposit run clear, domain-native);
//         hydrogen bubbles (gas beads born on fresh copper rise and swell, more with bass current, domain-native)
//  A packing: raw deposit, depletion, oxidation, activity; corner texel A.r = DLA_SENTINEL
//             (C without it is another shader's data, so the cell starts empty)
//  Prior: 2026-08-23 persistent DLA, electrodes, oxidation age, tip activity
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash22(p: vec2<f32>) -> vec2<f32> {
  var pp = p;
  let k = vec3<f32>(0.3183099, 0.3678794, 0.4342945);
  pp = fract(pp * k.xy);
  pp += dot(pp, pp.yx + 19.19);
  return fract(vec2<f32>((pp.x + pp.y) * pp.x, (pp.x + pp.y) * pp.y));
}

fn noise2d(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  // Rescue: the corners hashed n+1 / n+127.1 / n+128.1, which are not the
  // lattice neighbours of n = i·(127.1, 311.7). The field jumped at every cell
  // edge, and the growth drew those edges as straight horizontal lines.
  let n = dot(i, vec2<f32>(127.1, 311.7));
  return mix(mix(fract(sin(n) * 43758.5453),
                 fract(sin(n + 127.1) * 43758.5453), u.x),
             mix(fract(sin(n + 311.7) * 43758.5453),
                 fract(sin(n + 438.8) * 43758.5453), u.x), u.y);
}

fn fbm(p: vec2<f32>, octaves: i32) -> f32 {
  var val = 0.0;
  var amp = 0.5;
  var freq = 1.0;
  for (var i: i32 = 0; i < octaves; i = i + 1) {
    val += amp * noise2d(p * freq);
    freq *= 2.0;
    amp *= 0.5;
  }
  return val;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn clampCoord(p: vec2<i32>, size: vec2<i32>) -> vec2<i32> {
  return clamp(p, vec2<i32>(0), size - vec2<i32>(1));
}

// Rescue: C holds the previous shader's data texture on the first frame after a
// switch; read as deposit it turned the whole frame into copper that never
// decays. The corner texel of A carries this sentinel; without it, start empty.
const DLA_SENTINEL: f32 = -0.6875;
var<private> dlaOwned: f32 = 0.0;

// dataTextureC/A packing: deposit, electrolyte depletion, oxidation age,
// freshly-grown tip activity. Every history read is an exact texel load.
fn loadDla(p: vec2<i32>, size: vec2<i32>) -> vec4<f32> {
  let c = clampCoord(p, size);
  var v = textureLoad(dataTextureC, c, 0);
  if (all(c == size - vec2<i32>(1))) { v.r = 0.0; }
  return v * dlaOwned;
}

// Rescue: the old hash22 drove attachment and sparks with visible diagonal
// lattice structure in the metal. Integer PCG hash instead.
fn pcg(v: u32) -> u32 {
  let state = v * 747796405u + 2891336453u;
  let word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
  return (word >> 22u) ^ word;
}
fn hashCell(c: vec2<i32>, salt: u32) -> f32 {
  return f32(pcg(bitcast<u32>(c.x) + pcg(bitcast<u32>(c.y) + pcg(salt)))) * (1.0 / 4294967296.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let res = vec2<f32>(u.config.zw);
  let coord = vec2<i32>(global_id.xy);
  if (coord.x >= i32(res.x) || coord.y >= i32(res.y)) { return; }
  let size = vec2<i32>(i32(res.x), i32(res.y));
  let uv = (vec2<f32>(global_id.xy) + 0.5) / res;
  let time = u.config.x;
  // Generative input shows storage row 0 at the bottom: the pointer acts at 1 - mouse.y.
  let mouse = clamp(vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z), vec2<f32>(0.0), vec2<f32>(1.0));
  dlaOwned = select(0.0, 1.0, abs(textureLoad(dataTextureC, size - vec2<i32>(1), 0).r - DLA_SENTINEL) < 1e-3);
  let held = select(0.0, 1.0, u.zoom_config.w > 0.5);
  let bands = plasmaBuffer[0].xyz;
  let bass = bands.x;
  let mids = bands.y;
  let treble = bands.z;

  let growthScale = mix(0.35, 1.8, u.zoom_params.x);
  let armCount = mix(3.0, 13.0, u.zoom_params.y);
  let oxidationAmount = mix(0.05, 1.0, u.zoom_params.z);
  let sparkIntensity = mix(0.1, 2.2, u.zoom_params.w);

  let previous = loadDla(coord, size);
  let n = loadDla(coord + vec2<i32>(0, -1), size).r;
  let s = loadDla(coord + vec2<i32>(0, 1), size).r;
  let e = loadDla(coord + vec2<i32>(1, 0), size).r;
  let w = loadDla(coord + vec2<i32>(-1, 0), size).r;
  let ne = loadDla(coord + vec2<i32>(1, -1), size).r;
  let nw = loadDla(coord + vec2<i32>(-1, -1), size).r;
  let se = loadDla(coord + vec2<i32>(1, 1), size).r;
  let sw = loadDla(coord + vec2<i32>(-1, 1), size).r;
  let neighborMax = max(max(max(n, s), max(e, w)), max(max(ne, nw), max(se, sw)));
  let neighborMean = (n + s + e + w + ne + nw + se + sw) * 0.125;

  // Domain-warped electrolyte probability field.
  var p = uv * (4.0 + growthScale * 3.0);
  let warp = vec2<f32>(fbm(p + vec2<f32>(0.0, 1.7), 4),
                       fbm(p + vec2<f32>(5.2, 1.3), 4));
  p += warp * (0.6 + mids * 0.5);
  let centered = uv - vec2<f32>(0.5);
  let radius = length(centered);
  let angle = atan2(centered.y, centered.x);
  // Rescue: a non-integer arm count put a hard seam on the atan2 branch cut
  // (the straight line left of the cathode). Evaluate the arms with the cut on
  // the left and with it on the right, and use each away from its own cut; the
  // count's fractional arm now merges softly in a narrow sector above and below.
  let armPhase = fbm(p, 3) * 5.0 - radius * 34.0;
  let angleR = select(angle, angle + 6.2831853, angle < 0.0);
  let armsCutLeft = sin(angle * armCount + armPhase);
  let armsCutRight = sin(angleR * armCount + armPhase);
  let arms = 0.5 + 0.5 * mix(armsCutLeft, armsCutRight, smoothstep(0.4, 0.6, abs(angle) / 3.14159265));
  let walkers = fbm(p * (1.35 + bass * 1.5) + vec2<f32>(time * 0.06, -time * 0.04), 4);
  let candidate = smoothstep(0.46 - bass * 0.08, 0.78, walkers * (0.72 + arms * 0.55));

  // The central cathode, held cursor, and finite click fronts are true growth
  // seeds. Click age is bounded so old entries cannot inject energy forever.
  var seed = 1.0 - smoothstep(0.006, 0.024, radius);
  let aspect = res.x / max(res.y, 1.0);
  let mouseDist = length((uv - mouse) * vec2<f32>(aspect, 1.0));
  seed = max(seed, held * (1.0 - smoothstep(0.0, 0.055, mouseDist)));
  var clickEnergy = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var ri = 0u; ri < rippleCount; ri = ri + 1u) {
    let ripple = u.ripples[ri];
    let age = time - ripple.z;
    if (age < 0.0 || age > 2.4) { continue; }
    let distanceToClick = length((uv - vec2<f32>(ripple.x, 1.0 - ripple.y)) * vec2<f32>(aspect, 1.0));
    let front = exp(-abs(distanceToClick - age * 0.19) * 95.0) * exp(-age * 1.25);
    let nucleus = (1.0 - smoothstep(0.0, 0.025, distanceToClick)) * exp(-age * 2.0);
    clickEnergy += front + nucleus;
  }
  seed = max(seed, clamp(clickEnergy, 0.0, 1.0));

  let contact = smoothstep(0.03, 0.42, neighborMax + neighborMean * 0.8);
  let electrolyte = 1.0 - clamp(previous.g, 0.0, 1.0);
  let stochastic = hashCell(coord, u32(floor(time * 24.0)));
  // Tip screening: fjords slow as the neighborhood fills. Seeds still force growth.
  let exposed = 1.0 - smoothstep(0.12, 0.78, neighborMean);
  let attach = candidate * contact * electrolyte * exposed
    * smoothstep(0.82 - growthScale * 0.18 - bass * 0.12, 1.0, stochastic);
  let growth = max(seed, attach * (0.25 + mids * 0.35));
  let deposit = clamp(previous.r + (1.0 - previous.r) * growth * (0.12 + growthScale * 0.2), 0.0, 1.0);
  let freshTip = clamp((deposit - previous.r) * 7.0 + clickEnergy * 0.35, 0.0, 1.0);
  let depletion = clamp(mix(previous.g, max(previous.g, deposit * 0.78), 0.035 + growthScale * 0.02), 0.0, 1.0);
  let oxidation = clamp(previous.b + deposit * oxidationAmount * 0.0018, 0.0, 1.0);
  let activity = max(freshTip, previous.a * 0.91);

  // Metallic copper develops patina from stored oxidation, while the activity
  // channel identifies conductive tips for treble-driven discharge.
  let freshCopper = vec3<f32>(0.72, 0.45, 0.2);
  let oxidized = vec3<f32>(0.07, 0.38, 0.33);
  let bronze = vec3<f32>(0.55, 0.35, 0.15);
  let sparkHash = hashCell(coord, u32(floor(time * 55.0)) + 0x9e3779b9u);
  let spark = activity * smoothstep(0.82 - treble * 0.18, 1.0, sparkHash) * sparkIntensity;
  var metal = mix(freshCopper, bronze, oxidation * 0.55);
  metal = mix(metal, oxidized, oxidation * oxidationAmount);
  metal *= deposit * (0.65 + neighborMean * 0.7);
  // Growth-front sheen: deposit against empty electrolyte. Not the activity spark.
  let front = smoothstep(0.18, 0.5, deposit) * (1.0 - smoothstep(0.08, 0.48, neighborMean));
  metal += vec3<f32>(1.05, 0.62, 0.28) * front * 0.7;
  // Idea: dendrite twin — a pale ridge on the arm crest this growth already draws.
  let twin = smoothstep(0.72, 0.96, arms) * deposit * (1.0 - oxidation);
  metal += vec3<f32>(0.98, 0.8, 0.48) * twin * 0.4;
  metal += vec3<f32>(1.2, 0.72, 0.28) * activity * (0.3 + bass * 0.5);
  metal += vec3<f32>(1.0, 0.9, 0.62) * spark * (0.6 + treble * 2.0);
  // ── Idea: annealing grain ──
  // Old copper breaks into facets. The cell hash is stable; oxidation owns the strength.
  let grainCell = floor(uv * (16.0 + oxidation * 36.0));
  let facet = smoothstep(0.32, 0.82, hash22(grainCell).x) * oxidation * deposit;
  metal = mix(metal, metal * vec3<f32>(0.62, 0.88, 0.78), clamp(facet * 0.7, 0.0, 0.7));
  // ── Idea: current crowding ──
  // Fresh tips that are still exposed (the screening term) run hotter than buried metal.
  metal += vec3<f32>(1.2, 0.78, 0.36) * activity * exposed * (0.35 + bass * 0.25);
  var electrolyteColor = vec3<f32>(0.008, 0.018, 0.025) + vec3<f32>(0.02, 0.08, 0.09) * depletion;
  // Idea: electrolyte meniscus — wet line where depletion is half full, off the metal.
  let meniscus = exp(-abs(depletion - 0.42) * 14.0) * (1.0 - smoothstep(0.15, 0.65, deposit));
  electrolyteColor += vec3<f32>(0.28, 0.55, 0.62) * meniscus * 0.55;
  // ── Idea: cupric-blue electrolyte ──
  // The bath is copper sulphate: Cu2+ makes it blue, richer toward the anode at
  // the rim. The deposit strips ions from the liquid around it, so the stored
  // depletion field reads as clear halos hugging every dendrite.
  let cupric = (1.0 - depletion * 0.9) * (0.55 + 0.45 * smoothstep(0.04, 0.6, radius));
  electrolyteColor += vec3<f32>(0.012, 0.075, 0.2) * cupric * (1.0 - smoothstep(0.2, 0.7, deposit));

  // ── Idea: hydrogen bubbles ──
  // At high current a cathode also evolves hydrogen. Gas beads ride a lattice
  // that scrolls up the screen (storage +y). Each bead's birth point is its
  // position minus its rise, and it exists only if fresh (unoxidised) copper
  // sits there in C, so beads stream off the growing metal. Bass (current)
  // makes more of them; they swell as they rise and fade out.
  let cellPx = max(res.y / 30.0, 6.0);
  let riseV = cellPx * 1.1;
  let pxPos = vec2<f32>(coord) + 0.5;
  let bCol = floor(pxPos.x / cellPx);
  let colOff = hashCell(vec2<i32>(i32(bCol), 7), 11u) * cellPx;
  let bRow = floor((pxPos.y - riseV * time - colOff) / cellPx);
  let bId = vec2<i32>(i32(bCol), i32(bRow));
  let bAge = fract(time * 0.7 + hashCell(bId, 23u)) / 0.7;
  let bJit = vec2<f32>(hashCell(bId, 31u), hashCell(bId, 37u)) - 0.5;
  let bCenter = vec2<f32>((bCol + 0.5 + bJit.x * 0.4) * cellPx, (bRow + 0.5 + bJit.y * 0.3) * cellPx + colOff + riseV * time);
  let bBirth = vec2<i32>(bCenter - vec2<f32>(0.0, riseV * bAge));
  let birthCu = loadDla(bBirth, size);
  let bLive = step(hashCell(bId, 41u), 0.35 + bass * 0.45)
    * smoothstep(0.35, 0.7, birthCu.r) * (1.0 - birthCu.b) * (1.0 - smoothstep(1.0, 1.43, bAge));
  let bR = cellPx * (0.1 + 0.08 * hashCell(bId, 43u)) * (0.7 + bAge * 0.35);
  let bWobble = sin(bAge * 7.0 + bJit.x * 20.0) * cellPx * 0.06;
  let bD = length(pxPos - bCenter - vec2<f32>(bWobble, 0.0)) / max(bR, 0.5);
  let bubbleRim = smoothstep(0.7, 0.95, bD) * (1.0 - smoothstep(0.95, 1.15, bD)) * bLive;
  let bubbleGlint = exp(-dot(pxPos - bCenter - vec2<f32>(bWobble - bR * 0.35, bR * 0.4), pxPos - bCenter - vec2<f32>(bWobble - bR * 0.35, bR * 0.4)) / max(bR * bR * 0.04, 0.2)) * bLive;
  let bubble = clamp(bubbleRim + bubbleGlint, 0.0, 1.0);
  let input = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let effectAlpha = clamp(deposit * 0.9 + activity * 0.25 + spark * 0.2 + bubble * 0.4, 0.0, 1.0);
  var hdr = mix(input.rgb, electrolyteColor + metal, clamp(0.35 + effectAlpha * 0.65, 0.0, 1.0));
  hdr += vec3<f32>(0.7, 0.85, 0.95) * bubbleRim * 0.55 + vec3<f32>(1.0) * bubbleGlint * 0.8;
  let alpha = max(input.a, effectAlpha);
  // The depth texture is canvas-sized; sample it at uv, not at working-size texel coords.
  let depthIn = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  let depth = mix(depthIn, clamp(deposit * 0.82 + activity * 0.18, 0.0, 1.0), effectAlpha);
  let display = vec4<f32>(acesToneMap(hdr * 1.15), alpha);

  textureStore(writeTexture, coord, display);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  var state = vec4<f32>(deposit, depletion, oxidation, activity);
  if (all(coord == size - vec2<i32>(1))) { state.r = DLA_SENTINEL; }
  textureStore(dataTextureA, coord, state);
}
