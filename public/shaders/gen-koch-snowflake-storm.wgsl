// ═══════════════════════════════════════════════════════════════════
//  Koch Snowflake Storm
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-09-14, 2026-11-09, 2026-11-29, 2026-12-07, 2026-12-13
//  Ideas: Koch self-similar offspring, where each flake buds 1/3-scale copies of itself at its three primary lobes (the Koch generator applied at flake scale, gated by Recursion Depth, pushed out by bass); 22-degree ice halo, a hexagonal-prism refraction ring around every flake with a sharp red inner edge fading to a diffuse blue outer skirt (Chromatic Dispersion + treble); parallax snowfall (3 drifting depth layers sheared by turbulence); rime feathers (6 dendrite ribs with barbs inside each flake, treble-lit); thundersnow flash (bass backlights an fbm cloud deck); Koch generator frost etch (the true Koch snowflake curve engraved in each flake, Recursion Depth adds generations continuously); parhelia (two spectral sun dogs on each halo with parhelic tails, bobbing with the flake's flutter); spindrift plumes (wind strips ice off the flake edges and blows it downwind, C read); tumbling-plate glints (a flake flashes as its flutter swings through the mirror angle); thin-film sheen (Newton-ring interference colours slide across each plate as it flutters); lightning strike on click (a forked bolt from the cloud deck to the click that flashes the cloud and backlights nearby flakes); blizzard streaks (wind-blown streaks stretched along the westerly, sheared by turbulence)
//  Rescue (2026-11-29): restored the 2026-11-09 storm-sky version that commit 9b5cd56e reverted; continuous glow where offspring meet parents; pointer and click gusts un-mirrored in y; halo pow(negative) removed; thunder flicker slowed below 3 Hz; snowfall counted in alpha
//  Rescue (2026-12-13): the flakes' orbit rate was scaled by bass (time * audio), so every bass change moved every flake; now a fixed rate plus a bounded bass offset. A pointer outside the canvas (the app parks it at (-1, -1)) shoved every flake into the top-left corner; it now counts as no pointer (centred).
//  A packing: A.rgb = ACES display RGB (= writeTexture rgb); A.a = −(4 + spindrift density), read back from C
//             (only C.a in [−5, −4) is this shader's own); writeTexture alpha unchanged
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Turbulence, y=Recursion Depth, z=Snowflake Count, w=Chromatic Dispersion

fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453);
}

fn noise2(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u2 = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), u2.x),
    mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), u2.x),
    u2.y
  );
}

fn fbm(p: vec2<f32>) -> f32 {
  var v = 0.0;
  var a = 0.5;
  var q = p;
  for (var i = 0u; i < 4u; i = i + 1u) {
    v = v + a * noise2(q);
    q = q * 2.03 + vec2<f32>(1.7, 9.2);
    a = a * 0.5;
  }
  return v;
}

fn snowflake_sdf(p: vec2<f32>, size: f32, recurse: i32) -> f32 {
  let a = atan2(p.y, p.x);
  let r = length(p);
  var border = size;
  for (var i = 0; i < recurse; i = i + 1) {
    let fi = f32(i);
    let freq = pow(3.0, fi + 1.0);
    border = border + sin(a * freq + fi * 0.4) * size * 0.18 / pow(3.0, fi);
  }
  return r - border;
}

fn rot2(p: vec2<f32>, a: f32) -> vec2<f32> {
  let c = cos(a);
  let s = sin(a);
  return vec2<f32>(c * p.x - s * p.y, s * p.x + c * p.y);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// 22-degree halo: minimum deviation through 60-degree ice prism faces piles
// light into a ring. Red deviates least (sharp inner edge), blue most, and
// the ring skirts off diffusely outward.
fn iceHalo(r: f32, R: f32, width: f32) -> vec3<f32> {
  let x = (r - R) / width;
  let inner = smoothstep(-0.25, 0.0, x);
  let redBand = inner * exp(-max(x, 0.0) * 5.0);
  let gx = (x - 0.35) * 2.6; // squared by hand: pow() of a negative base is indeterminate
  let greenBand = inner * exp(-gx * gx);
  let blueBand = inner * exp(-max(x - 0.55, 0.0) * 1.6) * smoothstep(0.1, 0.7, x);
  return vec3<f32>(redBand * 1.0, greenBand * 0.75, blueBand * 0.85);
}

// Parallax snowfall: one hashed particle per cell, drifting down.
fn snowLayer(p: vec2<f32>, scale: f32, speed: f32, t: f32, radius: f32) -> f32 {
  let q = p * scale + vec2<f32>(sin(t * 0.3 + p.y) * 0.4, t * speed);
  let cell = floor(q);
  let h = hash21(cell);
  let jit = vec2<f32>(hash21(cell + 7.3), hash21(cell + 3.1)) * 0.7 + 0.15;
  let d = length(fract(q) - jit);
  return smoothstep(radius, radius * 0.3, d) * step(0.45, h);
}

// ── Idea 12: blizzard streaks ──
// Wind-blown ice, stretched along the wind: cells four times longer along it than across, one hashed streak per cell.
fn streakLayer(p: vec2<f32>, wd: vec2<f32>, scale: f32, speed: f32, t: f32) -> f32 {
  let w = vec2<f32>(dot(p, wd), dot(p, vec2<f32>(-wd.y, wd.x)));
  let q = vec2<f32>(w.x * scale * 0.25 - t * speed, w.y * scale);
  let cell = floor(q);
  let f = fract(q);
  let cx = 0.3 + 0.4 * hash21(cell + 5.3);
  let along = smoothstep(0.32, 0.0, abs(f.x - cx));
  let across = smoothstep(0.09, 0.0, abs(f.y - 0.5));
  return along * across * step(0.6, hash21(cell + 11.0));
}

// Rime feathers: 6 thin ribs with side barbs inside a flake body.
fn rimeFeathers(local: vec2<f32>, size: f32) -> f32 {
  let a = atan2(local.y, local.x);
  let r = length(local) / size;
  let sector = (fract(a / 1.0472 + 0.5) - 0.5) * 1.0472; // angle from nearest rib
  let ribD = abs(sin(sector)) * r;
  let rib = smoothstep(0.035, 0.0, ribD);
  let barb = smoothstep(0.05, 0.0, abs(fract(r * 6.0 - ribD * 5.0) - 0.5) * 0.25) * smoothstep(0.18, 0.0, ribD);
  return (rib + barb * 0.5) * smoothstep(1.0, 0.2, r);
}

// ── Idea 6: Koch generator frost etch ──
// Distance-field of the real Koch snowflake (circumradius R, vertices on the
// three offspring lobes at 30/150/270 deg). The point is moved into the frame
// of the nearest triangle edge, then each generation folds the four sub-segments
// of the Koch generator onto the last third and magnifies by 3. `gens` crossfades
// the newest generation. Returns (engraved groove, lit lip beside it).
fn kochEtch(p: vec2<f32>, R: f32, gens: f32, lineW: f32) -> vec2<f32> {
  let n1 = vec2<f32>(-0.8660254, -0.5);
  let n2 = vec2<f32>(0.8660254, -0.5);
  var n = vec2<f32>(0.0, 1.0);
  var h = p.y;
  let h1 = dot(p, n1);
  n = select(n, n1, h1 > h);
  h = max(h, h1);
  let h2 = dot(p, n2);
  n = select(n, n2, h2 > h);
  h = max(h, h2);
  let edgeLen = R * 1.7320508;
  var q = vec2<f32>(dot(p, vec2<f32>(n.y, -n.x)), h - R * 0.5) / edgeLen;
  let foldN = vec2<f32>(0.8660254, -0.5);
  var toWorld = edgeLen;
  var etch = vec2<f32>(0.0);
  for (var i = 0; i < 4; i = i + 1) {
    q.x = abs(q.x);
    q = q - foldN * (2.0 * min(dot(q - vec2<f32>(0.1666667, 0.0), foldN), 0.0));
    q = (q - vec2<f32>(0.3333333, 0.0)) * 3.0;
    toWorld = toWorld / 3.0;
    let w = gens - f32(i);
    if (w > 0.0 && w < 2.0) { // older generations are fully replaced, newer ones weigh 0
      let dk = length(vec2<f32>(q.x - clamp(q.x, -0.5, 0.5), q.y)) * toWorld;
      let groove = 1.0 - smoothstep(lineW * 0.35, lineW, dk);
      let lip = smoothstep(lineW * 0.7, lineW * 1.3, dk) * (1.0 - smoothstep(lineW * 1.6, lineW * 2.8, dk));
      etch = mix(etch, vec2<f32>(groove, lip), min(w, 1.0));
    }
  }
  return etch;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = vec2<u32>(u32(u.config.z), u32(u.config.w));
  if (gid.x >= dims.x || gid.y >= dims.y) { return; }

  let coord = vec2<i32>(gid.xy);
  let uv = (vec2<f32>(gid.xy) + 0.5) / vec2<f32>(dims);
  let time = u.config.x;
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  // Generative present puts storage row 0 at the screen bottom; pointer y is
  // top-down, so pointer and clicks act at row 1 - y.
  // Rescue (2026-12-13): the app parks the pointer at (-1, -1) when it leaves the canvas; that is no pointer, not a pull to the corner.
  let hasPointer = u.zoom_config.y >= 0.0 && u.zoom_config.z >= 0.0;
  let mouse = select(vec2<f32>(0.5), vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z), hasPointer);
  let mouseHeld = step(0.5, u.zoom_config.w);

  let turbStrength = mix(0.05, 0.45, clamp(u.zoom_params.x + bass * 0.35, 0.0, 1.0));
  let recursionF = mix(2.0, 5.0, u.zoom_params.y);
  let recursions = i32(recursionF);
  let snowCount = i32(mix(2.0, 5.0, u.zoom_params.z));
  let dispersion = u.zoom_params.w;

  let aspect = f32(dims.x) / max(f32(dims.y), 1.0);
  let pxUnitEarly = 3.0 / f32(dims.y);
  var p = (uv - 0.5) * vec2<f32>(aspect, 1.0) * 3.0;

  let mousePos = (mouse - 0.5) * vec2<f32>(aspect, 1.0) * 2.0;
  let warp = fbm(p * 2.5 + vec2<f32>(time * 0.18, time * 0.12)) * turbStrength;
  p = p + vec2<f32>(cos(warp * 6.283), sin(warp * 6.283)) * turbStrength * 0.25;

  // Click ripples: gust fronts that blow the storm outward and spin flakes.
  var gustSpin = 0.0;
  var gustLight = 0.0;
  var boltPos = vec2<f32>(0.0); // Idea 11: the newest click's strike column
  var boltAge = -1.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let rp = u.ripples[i];
    let age = time - rp.z;
    if (age >= 0.0 && age < 2.5) {
      let rpos = (vec2<f32>(rp.x, 1.0 - rp.y) - 0.5) * vec2<f32>(aspect, 1.0) * 3.0;
      let dv = p - rpos;
      let dl = max(length(dv), 1e-4);
      let front = dl - age * 1.6;
      let env = exp(-front * front * 6.0) * exp(-age * 1.4);
      p = p - (dv / dl) * env * 0.12;
      gustSpin += env * 1.5;
      gustLight += env;
      if (age < 0.9 && (boltAge < 0.0 || age < boltAge)) { boltPos = rpos; boltAge = age; }
    }
  }

  // ── Idea 11: lightning strike on click ──
  // A forked bolt from the cloud deck to the clicked point: a jagged path (two octaves of noise along y, fixed per click) with one
  // side branch. One smooth decay (about 0.9 s), no oscillation. `bolt` is the channel itself, `boltNear` the light it throws.
  var bolt = 0.0;
  var boltNear = 0.0;
  if (boltAge >= 0.0) {
    let env = smoothstep(0.0, 0.04, boltAge) * exp(-boltAge * 4.5) * (1.0 - smoothstep(0.7, 0.9, boltAge));
    let seed = hash21(boltPos * 7.13 + vec2<f32>(1.7, 4.3));
    let topY = 1.75;
    let span = max(topY - boltPos.y, 0.3);
    let ty = clamp((p.y - boltPos.y) / span, 0.0, 1.0);
    let topX = boltPos.x + (seed - 0.5) * 0.9;
    let jag = (noise2(vec2<f32>(p.y * 6.0, seed * 40.0)) - 0.5) * 0.34 * sin(3.14159265 * ty)
            + (noise2(vec2<f32>(p.y * 21.0, seed * 17.0 + 5.0)) - 0.5) * 0.07;
    let dx = abs(p.x - (mix(boltPos.x, topX, ty) + jag));
    // the side branch leaves the channel 55 % of the way up and heads down and out for ~0.9
    let by = boltPos.y + span * 0.55;
    let down = by - p.y;
    let slope = (hash21(vec2<f32>(seed, 9.1)) - 0.5) * 2.0;
    let dxB = abs(p.x - (mix(boltPos.x, topX, 0.55) + down * slope
            + (noise2(vec2<f32>(p.y * 15.0, seed * 31.0)) - 0.5) * 0.08 * smoothstep(0.0, 0.3, down)));
    let wB = smoothstep(0.0, 0.05, down) * smoothstep(0.9, 0.6, down);
    let w = max(0.011, 1.5 * pxUnitEarly);
    let above = smoothstep(boltPos.y - 0.02, boltPos.y + 0.02, p.y);
    let core = exp(-dx * dx / (w * w)) + 0.55 * wB * exp(-dxB * dxB / (w * w));
    let spill = 0.35 * exp(-dx * 7.0) + 0.15 * wB * exp(-dxB * 9.0);
    bolt = (core + spill) * above * env;
    boltNear = exp(-dx * 4.5) * smoothstep(boltPos.y - 0.5, boltPos.y, p.y) * env;
  }

  var minDist = 1e9;
  var normDist = 1e9; // distance in units of each shape's own size
  var rime = 0.0;
  var halo = vec3<f32>(0.0);
  var etch = vec2<f32>(0.0);
  let etchGens = 2.0 + u.zoom_params.y * 2.0;
  let pxUnit = pxUnitEarly;

  // Offspring fade in as Recursion Depth rises past its first step.
  let offspringAmt = smoothstep(2.6, 3.4, recursionF);
  let childRecurse = max(recursions - 1, 1);
  let mouseAttract = 0.4 + 0.35 * mouseHeld;
  var plateGlint = 0.0;
  var sheen = vec3<f32>(0.0); // Idea 10

  for (var si = 0; si < snowCount; si = si + 1) {
    let sf = f32(si);
    // Rescue (2026-12-13): HEAD scaled the orbit rate by bass (time * audio): every bass change moved every flake. Fixed rate, bounded offset.
    let angle = sf * 2.094 + time * 0.08 + bass * 0.18;
    let dist = 0.7 + sin(sf * 1.3 + time * 0.15) * 0.35;
    let offset = vec2<f32>(cos(angle), sin(angle)) * dist + mousePos * mouseAttract;
    let size = 0.25 + sin(sf * 2.7) * 0.12;
    // Flutter: flakes rock as they tumble through the storm (mids = gustier).
    let spin = sin(time * 0.6 + sf * 1.7) * 0.35 * (1.0 + mids * 0.6) + gustSpin;
    let local = rot2(p - offset, spin);
    let d = snowflake_sdf(local, size, recursions);
    minDist = min(minDist, d);
    normDist = min(normDist, d / size);
    rime = max(rime, rimeFeathers(local, size) * smoothstep(0.0, 0.03, -d));

    // ── Idea 10: thin-film sheen ──
    // A snow crystal is a thin plate, and a thin plate shows interference colour: Newton-ring bands (cosine phases a third
    // of a cycle apart) run across the body, set by distance from the centre and by the flutter angle, so the colours slide as
    // the plate rocks. Signed about 0.5 so it shifts hue without changing the plate's brightness; stronger toward the rim.
    let bodyW = smoothstep(0.0, 0.05, -d);
    if (bodyW > 0.0) {
      let rn = length(local) / size;
      let phase = rn * 2.6 + spin * 1.8 + sf * 1.3;
      let film = 0.5 + 0.5 * cos(6.2831853 * (phase + vec3<f32>(0.0, 0.3333, 0.6667)));
      sheen += (film - vec3<f32>(0.5)) * bodyW * (0.35 + 0.65 * smoothstep(0.2, 0.9, rn));
    }

    // ── Idea 9: tumbling-plate glints ──
    // A snow crystal is a thin hexagonal plate: as its flutter swings through the one angle that mirrors
    // the storm light to the eye, the whole plate flashes. Each flake has its own mirror angle, so they
    // flash one at a time; the flash is a smooth Gaussian in the spin angle (~0.5 s), never a hash.
    let mirrorA = (hash21(vec2<f32>(sf, 3.7)) - 0.5) * 0.6;
    let ga = (spin - mirrorA) / 0.06;
    plateGlint = max(plateGlint, exp(-ga * ga) * smoothstep(0.0, 0.03, -d));

    // ── Idea 6: Koch generator frost etch inside the parent body ──
    let etchR = size * 0.8;
    let lineW = max(1.5 * pxUnit, size * 0.016);
    // The curve lives between radius R/sqrt(3) and R: skip everything else.
    let rr = dot(local, local);
    let rIn = max(etchR * 0.577 - 3.0 * lineW, 0.0);
    let rOut = etchR + 3.0 * lineW;
    if (rr >= rIn * rIn && rr < rOut * rOut) {
      etch = max(etch, kochEtch(local, etchR, etchGens, lineW) * smoothstep(0.0, 0.015, -d));
    }

    // ── Idea 1: Koch self-similar offspring at the three primary lobes ──
    if (offspringAmt > 0.001) {
      let childSize = size / 3.0;
      let tipR = size * 1.18 + childSize * (0.9 + bass * 0.7);
      for (var k = 0; k < 3; k = k + 1) {
        let lobeA = 0.5236 + f32(k) * 2.0944; // sin(3a)=1 at pi/6 + k*2pi/3
        let cpos = vec2<f32>(cos(lobeA), sin(lobeA)) * tipR;
        let cl = rot2(local - cpos, -spin * 2.0 + time * 0.3);
        let cd = snowflake_sdf(cl, childSize * offspringAmt, childRecurse);
        minDist = min(minDist, cd);
        normDist = min(normDist, cd / (childSize * max(offspringAmt, 0.2)));
      }
    }

    // ── Idea 2: 22-degree ice halo around each flake ──
    let haloR = size * 2.4;
    let haloGain = (0.08 + dispersion * 0.35) * (1.0 + treble * 1.2);
    halo += iceHalo(length(p - offset), haloR, size * 0.55) * haloGain;

    // ── Idea 7: parhelia (sun dogs) on the same 22-degree halo ──
    // Flat-falling hex plates pile the halo light into two spots level with the
    // flake, red toward it, with a pale tail along the parhelic circle. The
    // level line tips with the flake's flutter (small angle: a shear, no trig).
    let dp = p - offset;
    let hp = vec2<f32>(dp.x, dp.y - dp.x * clamp(spin * 0.35, -0.3, 0.3));
    let dogW = size * 0.55;
    let ax = abs(hp.x);
    if (abs(hp.y) < dogW * 1.15 && ax > haloR - dogW * 0.5) { // outside this band the dog adds < 1e-4
      let sx = (ax - haloR) / dogW;
      let sy = hp.y / (dogW * 0.38);
      let ty = hp.y / (dogW * 0.11);
      let tail = smoothstep(0.35, 1.0, sx) * exp(-max(sx - 1.0, 0.0) - ty * ty);
      halo += (iceHalo(ax, haloR + dogW * 0.1, dogW) * (4.0 * exp(-sy * sy))
               + vec3<f32>(0.55, 0.7, 0.9) * (tail * 1.5)) * haloGain;
    }
  }

  let edge = abs(normDist);
  let inside = smoothstep(0.0, 0.08, -minDist);
  let glow = exp(-edge * 4.0);

  // Storm sky (rescue: HEAD painted pale ice everywhere → ACES white wash).
  let skyUV = (uv - 0.5) * vec2<f32>(aspect, 1.0);
  var sky = mix(vec3<f32>(0.035, 0.05, 0.09), vec3<f32>(0.01, 0.015, 0.035), uv.y);
  // Thundersnow flash: bass backlights an fbm cloud deck.
  let cloud = fbm(skyUV * 3.0 + vec2<f32>(time * 0.05, 0.0));
  let flash = smoothstep(0.55, 0.95, bass) * (0.8 + 0.2 * sin(time * 9.0)); // under 3 Hz
  sky += vec3<f32>(0.08, 0.1, 0.16) * cloud * (0.35 + flash * 3.5);
  sky += vec3<f32>(0.5, 0.6, 0.95) * (cloud * 1.6 + 0.06) * boltNear; // Idea 11: the strike lights the cloud deck beside it
  // Parallax snowfall: far → near, larger and softer, sheared by turbulence.
  let shear = vec2<f32>(warp * 0.6, 0.0);
  let snow = snowLayer(skyUV + shear * 0.3, 22.0, 0.9, time, 0.08) * 0.35
           + snowLayer(skyUV + shear * 0.6, 12.0, 0.6, time, 0.1) * 0.55
           + snowLayer(skyUV + shear, 6.0, 0.4, time, 0.14) * 0.8;
  sky += vec3<f32>(0.75, 0.85, 1.0) * snow * (1.0 + flash);
  // Idea 12: blizzard streaks, two depth layers along the storm's westerly (right and a little down, like the spindrift)
  let windA = -0.35 + 0.15 * sin(time * 0.23);
  let windDir = vec2<f32>(cos(windA), sin(windA));
  let streaks = streakLayer(skyUV + shear * 0.4, windDir, 30.0, 6.0, time) * 0.3
              + streakLayer(skyUV + shear * 0.8, windDir, 14.0, 4.9, time) * 0.5;
  sky += vec3<f32>(0.7, 0.82, 1.0) * streaks * u.zoom_params.x * (1.0 + bass * 0.6) * 1.6;

  var color = mix(
    sky,
    vec3<f32>(0.12, 0.35, 0.55),
    inside
  );
  color += vec3<f32>(0.7, 0.9, 1.0) * rime * (0.35 + treble * 0.8);
  color += vec3<f32>(0.85, 0.93, 1.0) * plateGlint * (0.55 + treble * 0.4);

  color = color + vec3<f32>(0.6, 0.75, 1.0) * glow * 1.5 * (1.0 + treble * 0.4 + boltNear * 0.8); // Idea 11: flake edges backlit near the strike

  let ca = smoothstep(0.1, 0.5, edge) * dispersion;
  color = vec3<f32>(
    color.r * (1.0 + ca * 0.15),
    color.g * (1.0 + ca * 0.05),
    color.b * (1.0 - ca * 0.08)
  );

  // Idea 6 composite: a cold groove cut into the frost, lit along its lip.
  color = mix(color, vec3<f32>(0.03, 0.13, 0.3), etch.x * 0.85);
  color += vec3<f32>(0.75, 0.9, 1.0) * etch.y * (0.3 + treble * 0.4);

  color = color + halo + vec3<f32>(0.5, 0.7, 1.0) * gustLight * 0.3;
  color += vec3<f32>(0.85, 0.9, 1.0) * bolt * 1.6; // Idea 11: the channel

  // ── Idea 8: spindrift plumes (THE C READ) ──
  // The storm wind strips ice crystals off the flake edges and blows them downwind as glittering
  // plumes, like spindrift off a ridge. The plume is a density scalar carried in A.a as −(4 + density):
  // it is read from C one wind step UPWIND (bilinear from four clamped textureLoads, so sub-texel steps
  // advect smoothly), decays ×0.93 per frame and is max'ed with this frame's source (the flakes' rim).
  // Wind: a steady westerly, dipping toward the ground (storage −y), its direction gusting with the
  // existing turbulence warp; Turbulence sets its speed. Only C.a in [−5, −4) is ours, so zero C, another
  // effect's picture and other shaders' state tags carry nothing. Gain < 1: bounded; frame-rate bound.
  let gustA = -0.35 + (warp / max(turbStrength, 1e-3) - 0.5) * 0.9;
  let windPx = vec2<f32>(cos(gustA), sin(gustA)) * (0.8 + 2.2 * turbStrength);
  let upw = vec2<f32>(coord) - windPx;
  let t0 = floor(upw);
  let tf = upw - t0;
  let cmax = vec2<i32>(dims) - vec2<i32>(1);
  let i0 = clamp(vec2<i32>(t0), vec2<i32>(0), cmax);
  let i1 = clamp(vec2<i32>(t0) + vec2<i32>(1), vec2<i32>(0), cmax);
  let a00 = textureLoad(dataTextureC, i0, 0).a;
  let a10 = textureLoad(dataTextureC, vec2<i32>(i1.x, i0.y), 0).a;
  let a01 = textureLoad(dataTextureC, vec2<i32>(i0.x, i1.y), 0).a;
  let a11 = textureLoad(dataTextureC, i1, 0).a;
  let d00 = select(0.0, -a00 - 4.0, a00 < -4.0 && a00 >= -5.0);
  let d10 = select(0.0, -a10 - 4.0, a10 < -4.0 && a10 >= -5.0);
  let d01 = select(0.0, -a01 - 4.0, a01 < -4.0 && a01 >= -5.0);
  let d11 = select(0.0, -a11 - 4.0, a11 < -4.0 && a11 >= -5.0);
  let prevDrift = mix(mix(d00, d10, tf.x), mix(d01, d11, tf.x), tf.y);
  let driftSrc = exp(-edge * 9.0) * 0.8;
  let drift = clamp(max(driftSrc, prevDrift * 0.93), 0.0, 1.0);
  color += vec3<f32>(0.72, 0.84, 1.0) * drift * (1.0 - inside) * (0.3 + treble * 0.2);

  // Single ACES pass on the display colour.
  // Idea 10 lands after the tone map: the plates are near white by then, and a signed tint shifts their hue without lifting them.
  let display = clamp(aces(color * 1.8) + sheen * 0.7 * dispersion * (1.0 + treble * 0.5), vec3<f32>(0.0), vec3<f32>(1.0));

  // Alpha: ice coverage (crystal body + edge glow + falling snow) plus halo light.
  let haloLuma = dot(halo, vec3<f32>(0.3, 0.5, 0.2));
  let alpha = clamp(inside * 0.85 + glow * 0.6 + haloLuma * 0.8 + gustLight * 0.2 + snow * 0.6 + streaks * u.zoom_params.x * 0.4 + bolt * 0.9, 0.02, 1.0);
  let depth = clamp(1.0 - edge * 0.8, 0.0, 1.0);

  let finalColor = vec4<f32>(display, alpha);
  textureStore(writeTexture, coord, finalColor);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, vec4<f32>(display, -4.0 - drift));
}
