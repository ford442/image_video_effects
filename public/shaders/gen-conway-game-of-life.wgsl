// ═══════════════════════════════════════════════════════════════════
//  Conway Game of Life
//  Category: generative
//  Features: cellular-automata, neon, audio-reactive, mouse-interactive,
//    depth-aware, temporal-feedback, aces-tone-map, chromatic-aberration, generation-counter, hue-preserve-clamp, ign-dither
//  Complexity: High
//  Upgraded: 2026-12-27
//  Ideas: neighbor-count heat; still-life amber on low-activity survivors; split deaths; glider lean; cell bezel; oscillator strobe; longevity rings; survival knife-edge; orthogonal bonds between live cells; longevity ash on old deaths; exhaust plume behind gliders; birth spark; graph paper in empty regions
//  A packing: raw alive, generation, activity, exhaust heat (never below 0.004: 0 means never written)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// ═══ CHUNK: hue-preserve-clamp (from AGENTS.md) ═══
fn huePreserveClamp(c: vec3<f32>, maxLum: f32) -> vec3<f32> {
  let l = dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
  return c * min(1.0, maxLum / max(l, 1e-4));
}

// ═══ CHUNK: ign-dither (from AGENTS.md) ═══
fn ign(p: vec2<f32>) -> f32 {
  return fract(52.9829189 * fract(dot(p, vec2<f32>(0.06711056, 0.00583715))));
}

fn hashf(n: f32) -> f32 {
  return fract(sin(n * 127.1) * 43758.5453);
}

// 2D cell hash. Hashing a linear sum like x*13 + y*29 repeats along the
// lattice vector (29, -13), so the "random" soup tiled the grid.
fn hashCell(c: vec2<i32>, salt: f32) -> f32 {
  return fract(sin(dot(vec2<f32>(c) + vec2<f32>(salt, salt * 1.7), vec2<f32>(127.1, 311.7))) * 43758.5453);
}

fn cellState(tex: texture_2d<f32>, cell: vec2<i32>, cellSize: i32) -> f32 {
  let samplePix = cell * cellSize + cellSize / 2;
  return textureLoad(tex, samplePix, 0).r;
}

fn neighborField(tex: texture_2d<f32>, cell: vec2<i32>, cellSize: i32) -> vec3<f32> {
  var count = 0.0;
  var centroid = vec2<f32>(0.0);
  for (var dy = -1; dy <= 1; dy++) {
    for (var dx = -1; dx <= 1; dx++) {
      if dx == 0 && dy == 0 { continue; }
      let s = cellState(tex, cell + vec2<i32>(dx, dy), cellSize);
      count += s;
      centroid += vec2<f32>(f32(dx), f32(dy)) * s;
    }
  }
  let lean = centroid / max(count, 0.001);
  return vec3<f32>(count, lean);
}

// Exhaust: is the cell that just died the tail of a glider? Reads only what the last
// generation left in C. A glider is 5 live cells with 2 births ahead of 2 deaths. A
// blinker's births and deaths share a centre, and a window that cuts it in half counts
// 2 against 1, so oscillators do not pass.
fn gliderTail(tex: texture_2d<f32>, cell: vec2<i32>, cellSize: i32) -> f32 {
  var alive = 0.0;
  var births = 0.0;
  var deaths = 0.0;
  var birthSum = vec2<f32>(0.0);
  var deathSum = vec2<f32>(0.0);
  for (var dy = -2; dy <= 2; dy++) {
    for (var dx = -2; dx <= 2; dx++) {
      let s = textureLoad(tex, (cell + vec2<i32>(dx, dy)) * cellSize + cellSize / 2, 0).rgb;
      let live = step(0.5, s.r);
      let changed = step(0.5, s.b);
      let at = vec2<f32>(f32(dx), f32(dy));
      alive += live;
      births += live * changed;
      deaths += (1.0 - live) * changed;
      birthSum += at * live * changed;
      deathSum += at * (1.0 - live) * changed;
    }
  }
  if (abs(alive - 5.0) > 0.5 || abs(births - 2.0) > 0.5 || abs(deaths - 2.0) > 0.5) { return 0.0; }
  let drift = (birthSum - deathSum) * 0.5;
  // This cell sits at the window centre, so "behind" is the birth centroid ahead of it.
  return smoothstep(0.35, 0.8, length(drift)) * step(0.0, dot(birthSum, drift));
}

// Exhaust heat one cell holds, without the 0.004 "written" floor.
fn exhaustHeat(tex: texture_2d<f32>, cell: vec2<i32>, cellSize: i32) -> f32 {
  let s = textureLoad(tex, cell * cellSize + cellSize / 2, 0);
  return max(s.a - 0.004, 0.0) * (1.0 - step(0.5, s.r));
}

// Graph paper: 1 where the 5x5 neighbourhood has nothing alive and nothing that just died.
// Counting the just-died cells keeps the answer the same in both phases of a blinker.
fn emptyRegion(tex: texture_2d<f32>, cell: vec2<i32>, cellSize: i32) -> f32 {
  var busy = 0.0;
  for (var dy = -2; dy <= 2; dy++) {
    for (var dx = -2; dx <= 2; dx++) {
      let s = textureLoad(tex, (cell + vec2<i32>(dx, dy)) * cellSize + cellSize / 2, 0).rgb;
      let near = select(0.35, 1.0, max(abs(dx), abs(dy)) <= 1);
      busy += max(step(0.1, s.r), step(0.1, s.b)) * near;
    }
  }
  return 1.0 - smoothstep(0.0, 1.0, busy);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let pixel = vec2<i32>(global_id.xy);
  let resolution = vec2<f32>(u.config.zw);
  let uv = vec2<f32>(pixel) / resolution;
  // Generative rows are y-up; the pointer is y-down.
  let rawMouse = clamp(vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z), vec2<f32>(0.0), vec2<f32>(1.0));
  // extraBuffer is cleared every frame, so a pointer spring stored there never moves.
  let mouse = rawMouse;
  let mouseDown = u.zoom_config.w > 0.5;
  let held = select(1.0, 1.6, mouseDown);
  let p1 = u.zoom_params.x;
  let p2 = u.zoom_params.y;
  let p3 = u.zoom_params.z;
  let p4 = u.zoom_params.w;
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  let depth = textureLoad(readDepthTexture, pixel, 0).r;
  // dataTextureC.r = CA state from last frame; dataTextureC.g = generation counter
  let prev = textureLoad(dataTextureC, pixel, 0);

  let depthScale = mix(0.5, 1.5, depth);
  let cellSize = i32(max(4.0, mix(16.0, 4.0, p3 * depthScale)));
  let cell = pixel / cellSize;

  let prevState = cellState(dataTextureC, cell, cellSize);
  let field = neighborField(dataTextureC, cell, cellSize);
  let neighbors = field.x;
  let lean = field.yz;

  // Default rule-morph speed 0.2 keeps config.x * 2.2 * 0.2 * 0.12. The slider is a phase.
  let ruleMorph = fract(u.config.x * 2.2 * 0.2 * 0.12 + (p2 - 0.2) * 0.55);
  let golWeight = 1.0 - smoothstep(0.3, 0.7, ruleMorph);
  let dnWeight = smoothstep(0.3, 0.7, ruleMorph) * (1.0 - smoothstep(0.8, 1.0, ruleMorph));
  let hlWeight = smoothstep(0.8, 1.0, ruleMorph);

  let golBorn = step(2.99, neighbors) * step(neighbors, 3.01);
  let golSurvive = step(1.99, neighbors) * step(neighbors, 3.01) * prevState;
  let dnBorn = (step(2.99, neighbors) * step(neighbors, 3.01) + step(5.99, neighbors) * step(neighbors, 8.01)) * (1.0 - prevState);
  let dnSurvive = (step(2.99, neighbors) * step(neighbors, 3.01) + step(4.99, neighbors) * step(neighbors, 8.01)) * prevState;
  let hlBorn = (step(2.99, neighbors) * step(neighbors, 3.01) + step(5.99, neighbors) * step(neighbors, 6.01)) * (1.0 - prevState);
  let hlSurvive = (step(1.99, neighbors) * step(neighbors, 3.01) + step(5.99, neighbors) * step(neighbors, 6.01)) * prevState;

  let born = golBorn * golWeight + dnBorn * dnWeight + hlBorn * hlWeight;
  let survive = golSurvive * golWeight + dnSurvive * dnWeight + hlSurvive * hlWeight;
  let state = clamp(born + survive, 0.0, 1.0);

  let mDist = length(uv - mouse);
  let mouseSeed = step(mDist, 0.022 * depthScale * held) * f32(mouseDown);
  // Re-dealt 8 times a second, so each hit lights different cells.
  let audioSeed = step(hashCell(cell, floor(u.config.x * 8.0)), bass * 0.08 * p1 + treble * 0.04);
  let seedState = clamp(mouseSeed + audioSeed, 0.0, 1.0);
  // Seed Density opens the soup on a cell that has never been written. The
  // app clock is not reset when a shader is picked, so a time window
  // (config.x <= 0.2) only ever fired for the shader shown at load. Written
  // cells keep alpha >= 0.004 (see the A store), so 0 means empty history.
  let neverWritten = step(textureLoad(dataTextureC, cell * cellSize + cellSize / 2, 0).a, 0.002);
  let soup = step(hashCell(cell, 3.0), p1 * 0.9) * neverWritten;
  let newState = max(max(state, seedState), soup);

  let wasDead = 1.0 - prevState;
  let birthEvent = newState * wasDead;
  let deathEvent = (1.0 - newState) * prevState;
  let survival = newState * prevState;
  let activity = abs(newState - prevState);

  let caStr = 0.004 * (1.0 + bass) * depthScale;
  let birthR = birthEvent * (1.0 + caStr);
  let birthB = birthEvent * (1.0 - caStr * 0.5);

  var color = vec3<f32>(0.0);
  color += vec3<f32>(0.15, 0.95, 1.0) * birthR;
  color += vec3<f32>(1.0, 0.12, 0.82) * survival;
  // Idea 3 — isolation death (n<2) vs overcrowding death (n>3)
  let isoDeath = deathEvent * (1.0 - step(2.0, neighbors));
  let crowdDeath = deathEvent * step(4.0, neighbors);
  let otherDeath = max(deathEvent - isoDeath - crowdDeath, 0.0);
  color += vec3<f32>(0.35, 0.62, 1.0) * isoDeath * 0.55;
  color += vec3<f32>(1.0, 0.2, 0.06) * crowdDeath * 0.55;
  color += vec3<f32>(1.0, 0.85, 0.12) * otherDeath * 0.28;
  // Longevity ash: a long-lived cell that dies leaves a stable brown mottling.
  let ash = deathEvent * smoothstep(0.08, 0.4, prev.g);
  let mott = hashf(f32(cell.x * 17 + cell.y * 3));
  color += vec3<f32>(0.55, 0.32, 0.12) * ash * (0.45 + mott * 0.6);
  color += vec3<f32>(0.6, 0.2, 1.0) * mids * activity * 0.35;
  // Idea 1 — neighbor heat
  let crowd = clamp(neighbors / 8.0, 0.0, 1.0);
  color += vec3<f32>(0.15, 0.85, 0.35) * newState * crowd * 0.28;
  color += vec3<f32>(0.95, 0.45, 0.12) * newState * (1.0 - crowd) * 0.18;
  // Idea 2 — still-life amber (survivors with almost no Δ)
  let stillLife = survival * (1.0 - smoothstep(0.0, 0.15, activity));
  color += vec3<f32>(1.0, 0.72, 0.22) * stillLife * 0.22;
  // ── Idea: survival knife-edge ──
  // Conway stays alive on two neighbors and dies on one. That lonely edge is a cold rim.
  let knife = survival * (1.0 - smoothstep(0.0, 0.35, abs(neighbors - 2.0)));
  color += vec3<f32>(0.45, 0.78, 1.0) * knife * 0.28;
  // Idea 4 — glider lean toward the crowded neighbor side
  let leanTint = clamp(vec3<f32>(0.55 + lean.x * 0.4, 0.22, 0.55 - lean.y * 0.4), vec3<f32>(0.0), vec3<f32>(1.0));
  color += leanTint * newState * clamp(length(lean), 0.0, 1.0) * 0.24;

  // Default trail 0.5 stays 0.92 (the old 0.88 + 0.5 * 0.08). Ends sit further apart.
  let fadeDecay = clamp(0.92 + (p4 - 0.5) * 0.7, 0.45, 0.99);
  let fadeColor = prev.rgb * fadeDecay;
  color = max(color, fadeColor);

  // Idea: cell bezel — a dark inset so a live cell reads as a tile.
  let origin = cell * cellSize;
  let local = vec2<f32>(pixel - origin) / f32(max(cellSize, 1));
  let edgeDist = min(min(local.x, 1.0 - local.x), min(local.y, 1.0 - local.y));
  let bezel = smoothstep(0.0, 0.14, edgeDist);
  color = mix(color, color * bezel, newState);
  // Orthogonal bonds: a bar on each shared edge, so a block joins and a diagonal pair does not.
  let nN = cellState(dataTextureC, cell + vec2<i32>(0, -1), cellSize);
  let nS = cellState(dataTextureC, cell + vec2<i32>(0, 1), cellSize);
  let nW = cellState(dataTextureC, cell + vec2<i32>(-1, 0), cellSize);
  let nE = cellState(dataTextureC, cell + vec2<i32>(1, 0), cellSize);
  let spanX = smoothstep(0.2, 0.42, local.x) * smoothstep(0.8, 0.58, local.x);
  let spanY = smoothstep(0.2, 0.42, local.y) * smoothstep(0.8, 0.58, local.y);
  let bond = newState * (
    nN * smoothstep(0.18, 0.02, local.y) * spanX +
    nS * smoothstep(0.18, 0.02, 1.0 - local.y) * spanX +
    nW * smoothstep(0.18, 0.02, local.x) * spanY +
    nE * smoothstep(0.18, 0.02, 1.0 - local.x) * spanY
  );
  color += vec3<f32>(0.75, 1.0, 0.9) * bond * 0.7;

  let bloom = birthEvent * 0.25 * (1.0 + bass);
  color += vec3<f32>(0.6, 0.9, 1.0) * bloom;

  let caShift = activity * caStr * 2.0;
  color = vec3<f32>(color.r * (1.0 + caShift), color.g, color.b * (1.0 - caShift * 0.5));

  // ═══ CHUNK: generation-counter — track cell longevity for color aging ═══
  let prevGen = prev.g;
  // Increment generation when alive, reset to 0 when dead
  let generation = select(0.0, min(prevGen + 1.0 / 255.0, 1.0), newState > 0.5);
  // Idea: oscillator strobe — young survivors blink; still lifes stay amber.
  let young = survival * (1.0 - smoothstep(0.02, 0.14, generation));
  // Was sin(time * 16) on a clock already scaled by 2.2, about 5.6 Hz.
  let strobe = 0.55 + 0.45 * sin(u.config.x * 3.2 + hashf(f32(cell.x * 13 + cell.y)));
  color += vec3<f32>(0.4, 0.95, 0.72) * young * strobe * 0.4;
  // Age tint: older cells shift toward warm amber
  let ageTint = vec3<f32>(1.0 + generation * 0.4, 1.0 - generation * 0.15, 1.0 - generation * 0.35);
  color *= mix(vec3<f32>(1.0), ageTint, survival * 0.6);
  // ── Idea: longevity rings ──
  // The generation counter already packed in C.g draws growth rings on old survivors.
  let ring = exp(-abs(fract(generation * 7.0) - 0.5) * 16.0);
  color += vec3<f32>(1.0, 0.86, 0.55) * survival * ring * smoothstep(0.04, 0.22, generation) * 0.34;

  // ── Idea: birth spark ──
  // One frame is one generation: full at birth, a third in the next, then gone. A cell that
  // died one generation ago and is back is an oscillator arm, which already strobes.
  let justDied = step(0.5, prev.b) * (1.0 - step(0.5, prev.r));
  let fresh = max(birthEvent * (1.0 - justDied), survival * step(0.5, prev.b) * step(generation, 2.5 / 255.0) * 0.33);
  let arm = abs(local - vec2<f32>(0.5));
  let spark = exp(-arm.x * arm.y * 220.0 - (arm.x + arm.y) * mix(7.0, 4.5, clamp(treble, 0.0, 1.0)));
  color += vec3<f32>(1.0, 0.98, 0.86) * fresh * spark * 1.6;

  // ── Idea: exhaust behind a moving glider ──
  // Lit in a cell that died last generation and stayed dead, then cools in A.a.
  var tail = 0.0;
  if (justDied > 0.5 && newState < 0.5) { tail = gliderTail(dataTextureC, cell, cellSize); }
  let coolHeat = max(textureLoad(dataTextureC, cell * cellSize + cellSize / 2, 0).a - 0.004, 0.0) * (1.0 - step(0.5, prevState));
  let heat = clamp(max(tail, coolHeat * 0.93), 0.0, 1.0) * (1.0 - step(0.5, newState));
  // Blend the four nearest cell centres, so the plume is a soft streak and not a row of tiles.
  let gridPos = local - vec2<f32>(0.5);
  let side = vec2<i32>(select(-1, 1, gridPos.x >= 0.0), select(-1, 1, gridPos.y >= 0.0));
  let blend = abs(gridPos);
  let plume = mix(
    mix(heat, exhaustHeat(dataTextureC, cell + vec2<i32>(side.x, 0), cellSize), blend.x),
    mix(exhaustHeat(dataTextureC, cell + vec2<i32>(0, side.y), cellSize), exhaustHeat(dataTextureC, cell + side, cellSize), blend.x),
    blend.y
  ) * (1.0 - clamp(newState, 0.0, 1.0));
  let plumeCol = mix(vec3<f32>(0.34, 0.10, 0.62), vec3<f32>(1.0, 0.52, 0.16), smoothstep(0.25, 0.85, plume));
  color += plumeCol * plume * 0.5 * (1.0 + 0.6 * clamp(bass, 0.0, 1.0));

  // ── Idea: quiet graph paper, only where nothing lives ──
  var paper = 0.0;
  let toCell = pixel - origin;
  if (min(toCell.x, toCell.y) == 0 && newState < 0.1 && neighbors < 0.1) {
    paper = emptyRegion(dataTextureC, cell, cellSize) * select(1.0, 1.8, toCell.x == toCell.y);
    color += vec3<f32>(0.010, 0.017, 0.025) * paper * (1.0 + 0.6 * clamp(mids, 0.0, 1.0));
  }

  var outCol = acesToneMap(huePreserveClamp(color * 1.3, 2.0));
  outCol += (ign(vec2<f32>(pixel)) - 0.5) / 255.0;

  let alpha = clamp(
    newState * (0.18 + generation * 0.35 + activity * 0.65 + birthEvent * 0.45) * mix(0.55, 1.0, depth)
      + deathEvent * 0.12 + plume * 0.45 + paper * 0.05,
    0.0,
    1.0
  );

  textureStore(writeTexture, pixel, vec4<f32>(outCol, alpha));
  // Depth: use cell age as depth proxy — older cells appear deeper
  textureStore(writeDepthTexture, pixel, vec4<f32>(mix(0.3, 1.0, newState * (0.5 + generation * 0.5)), 0.0, 0.0, 0.0));
  // ═══ CA state for next-frame ping-pong: .r=alive, .g=generation, .b=activity, .a=exhaust heat ═══
  textureStore(dataTextureA, pixel, vec4<f32>(newState, generation, activity, max(heat + 0.004, 0.004)));
}
