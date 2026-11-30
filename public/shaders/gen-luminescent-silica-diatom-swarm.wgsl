// ═══════════════════════════════════════════════════════════════════
//  Luminescent Silica Diatom Swarm
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-18, 2026-11-30
//  Ideas: colony chain linkage (interlocking linking spines join frustules into Skeletonema-style chains); chloroplast plastid chlorophyll-a fluorescence (685 nm red) excited by the mouse light; epitheca-over-hypotheca girdle overlap (lidded pillbox step + hyaline copulae bands); MacDonald–Pfitzer size diminution (each division generation a smaller frustule); core light escaping through the pore walls; centric valve ornament (radial costae forking toward the margin, areolae rows, hyaline central area, marginal ring of strutted processes); binary fission (girdle elongation with new copulae, cleavage furrow, silica deposition at the new valves, core split into two daughters)
//  A packing: ACES display RGBA in A
//  Fixes (2026-11-30): pointer light/warp and click rings were vertically mirrored (generative present is y-up);
//         dark seam down screen centre (rays along the x=0 / y=0 lattice gap planes used up the march steps, or
//         reached the draw limit, and were painted as water): long marches now shade as the silica they skim and
//         fog into its scattered light (density >= 0.5; at <= 0.25 the channel is still open water);
//         guarded the held-pointer direction at zero length; the girdle band had the wrong sign and cut an
//         open equatorial slot instead of a solid hyaline band (the girdle and its copulae never rendered)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: .x = Swarm Density, .y = Bioluminescence, .z = Glass Refraction, .w = Audio Reactivity

// Rotates a 2D vector
fn rot(a: f32) -> mat2x2<f32> {
  let s = sin(a);
  let c = cos(a);
  return mat2x2<f32>(c, -s, s, c);
}

// 3D hash
fn hash33(p: vec3<f32>) -> vec3<f32> {
  let p2 = vec3<f32>(
    dot(p, vec3<f32>(127.1, 311.7, 74.7)),
    dot(p, vec3<f32>(269.5, 183.3, 246.1)),
    dot(p, vec3<f32>(113.5, 271.9, 124.6))
  );
  return fract(sin(p2) * 43758.5453123);
}

// 3D Voronoi-like noise for diatom structure
fn voronoi3D(x: vec3<f32>) -> f32 {
  let p = floor(x);
  let f = fract(x);
  var res = 100.0;
  for (var k = -1; k <= 1; k++) {
    for (var j = -1; j <= 1; j++) {
      for (var i = -1; i <= 1; i++) {
        let b = vec3<f32>(f32(i), f32(j), f32(k));
        let r = vec3<f32>(b) - f + hash33(p + b);
        let d = dot(r, r);
        if (d < res) {
          res = d;
        }
      }
    }
  }
  return sqrt(res);
}

// Side channels for shading, written by map() for the shell under the ray
var<private> g_holes: f32;   // >0 where the shell is silica, <0 inside a pore; ~0 on a pore wall
var<private> g_girdle: f32;  // 0..1 on the girdle band at the valve overlap
var<private> g_valve: vec3<f32>;  // frustule-local point with the dividing stretch removed (poles = valve centres)
var<private> g_radius: f32;       // this frustule's valve radius
var<private> g_copulae: f32;      // seams between the new bands laid into a dividing girdle
var<private> g_furrow: f32;       // pinched cleavage plane of a dividing cell
var<private> g_newValve: f32;     // silica being deposited on both sides of that plane

// SDF for a microscopic silica shell
fn map(p: vec3<f32>, audioReact: f32) -> vec2<f32> { // returns (distance, material_id)
  let time = u.config.x;

  // Domain folding for the swarm
  // Scale space based on Swarm Density slider
  let scale = 2.0 / max(0.1, u.zoom_params.x);

  var q = p;

  // Audio reactivity affecting the domain warp
  q.x += sin(q.y * 1.5 + time) * 0.2 * audioReact;
  q.z += cos(q.y * 1.2 - time * 0.8) * 0.2 * audioReact;

  let cellIndex = floor(q / scale);
  q = (fract(q / scale) - 0.5) * scale;

  // Native idea 1: colony chain linkage. Whole columns of cells (world-y) form
  // Skeletonema-style chains: each frustule sends linking spines up and down that
  // interlock with its neighbour's at the cell boundary (built in unrotated cell space
  // so the spines meet seamlessly across cells).
  let chainH = hash33(vec3<f32>(cellIndex.x, 0.0, cellIndex.z));
  var link = 1e5;
  if (chainH.z > 0.45) {
    let boundary = abs(abs(q.y) - 0.5 * scale);
    let collar = exp(-boundary * boundary / (0.004 * scale * scale));
    let spineR = (0.022 + 0.03 * collar + 0.01 * audioReact) * scale;
    let spineLen = abs(q.y) - 0.5 * scale;
    link = max(length(q.xz) - spineR, spineLen);
  }

  // Add some rotation variation per cell
  let h = hash33(cellIndex);
  let rM1 = rot(time * 0.5 + h.x * 6.28);
  let rM2 = rot(time * 0.3 + h.y * 6.28);

  let t_q = vec3<f32>(q.x, q.y, q.z);
  var t2_q = t_q;

  let xz = rM1 * vec2<f32>(t2_q.x, t2_q.z);
  t2_q.x = xz.x;
  t2_q.z = xz.y;

  let xy = rM2 * vec2<f32>(t2_q.x, t2_q.y);
  t2_q.x = xy.x;
  t2_q.y = xy.y;

  q = t2_q;

  // ── Idea 4: MacDonald–Pfitzer size diminution. Each daughter cell is built inside the
  // smaller (hypotheca) half of its parent, so every division generation is a little smaller;
  // a per-cell generation 0..4 sets this frustule's radius (0.4 -> ~0.31 of the cell).
  let gen = floor(h.z * 5.0);

  // ── Idea 7: binary fission. A hashed 45% of frustules is dividing on a slow cycle: the
  // girdle stretches along the pervalvar (local y) axis, daughters thin a little, a cleavage
  // furrow pinches the middle and the core pulls apart into two daughter cores.
  let dividing = step(0.55, fract(h.x * 13.17 + h.y * 7.31));
  let fission = dividing * smoothstep(0.1, 0.9, 0.5 - 0.5 * cos(time * 0.45 + h.y * 18.85));
  let gap = fission * 0.1 * scale;
  let R0 = 0.4 * scale * (1.0 - 0.055 * gen) * (1.0 - 0.16 * fission);
  let qe = vec3<f32>(q.x, q.y - clamp(q.y, -gap, gap), q.z); // SDF elongation operator

  // ── Idea 3: epitheca over hypotheca. The frustule is a lidded box: the upper valve (epitheca,
  // q.y>0) is slightly wider and its lip reaches past the equator over the lower hypotheca,
  // leaving a visible step ring; the overlap zone is the solid girdle band.
  let lipY = -0.1 * R0;
  let epi = smoothstep(lipY - 0.012 * scale, lipY + 0.012 * scale, q.y);
  let Rv = R0 * mix(0.93, 1.0, epi);
  let girdle = (1.0 - smoothstep(0.0, 0.16 * R0, abs(qe.y - lipY * 0.5)));

  // Diatom shell shape: porous sphere/capsule mix
  let pinchY = q.y / (0.2 * R0);
  let baseSphere = length(qe) - Rv + fission * 0.14 * R0 * exp(-pinchY * pinchY);

  // subtract Voronoi noise for porous silica look
  let noiseFreq = 8.0 / scale;
  let vNoise = voronoi3D(q * noiseFreq);

  // the thickness of the shell
  let shell = abs(baseSphere) - 0.02 * scale;

  // punch holes using the voronoi noise (the girdle band is hyaline: no pores). Silica exists
  // where this is positive, so the band ADDS to it (subtracting cut an open slot instead).
  let holes = 0.25 * scale - vNoise * 0.4 * scale + girdle * 0.3 * scale;
  g_holes = holes;
  g_girdle = girdle;
  g_valve = qe;
  g_radius = R0;
  let inGap = 1.0 - smoothstep(gap, gap + 0.02 * scale, abs(q.y));
  let bandWave = 0.5 + 0.5 * cos(q.y / scale * 230.0);
  g_copulae = fission * inGap * bandWave * bandWave * bandWave;
  let septum = q.y / (0.024 * scale);
  g_furrow = fission * exp(-septum * septum);
  let lip = (abs(q.y) - 0.045 * scale) / (0.016 * scale);
  g_newValve = fission * exp(-lip * lip);

  let d = max(shell, -holes);

  // inner glowing core (two daughters while dividing; identical to one core when gap = 0)
  let core = length(vec3<f32>(q.x, abs(q.y) - gap * 2.2, q.z)) - 0.15 * scale * (1.0 - 0.22 * fission);

  // material: 1.0 = silica shell, 2.0 = glowing core, 3.0 = chain linking spine
  if (core < d && core < link) {
    return vec2<f32>(core, 2.0);
  }
  if (link < d) {
    return vec2<f32>(link, 3.0);
  }
  return vec2<f32>(d, 1.0);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Normal calculation
fn calcNormal(p: vec3<f32>, audioReact: f32) -> vec3<f32> {
  let e = vec2<f32>(0.001, 0.0);
  let nx = map(p + vec3<f32>(e.x, e.y, e.y), audioReact).x - map(p - vec3<f32>(e.x, e.y, e.y), audioReact).x;
  let ny = map(p + vec3<f32>(e.y, e.x, e.y), audioReact).x - map(p - vec3<f32>(e.y, e.x, e.y), audioReact).x;
  let nz = map(p + vec3<f32>(e.y, e.y, e.x), audioReact).x - map(p - vec3<f32>(e.y, e.y, e.x), audioReact).x;
  return normalize(vec3<f32>(nx, ny, nz));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let texSize = textureDimensions(writeTexture);
  if (global_id.x >= texSize.x || global_id.y >= texSize.y) { return; }

  let coord = vec2<i32>(global_id.xy);
  let fragCoord = vec2<f32>(global_id.xy);
  let res = vec2<f32>(texSize);

  var uv = (fragCoord - 0.5 * res) / min(res.x, res.y);

  let time = u.config.x;

  // Audio reactivity (plasmaBuffer)
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  let audioIntensity = (bass * 0.35 + mids * 0.15) * u.zoom_params.w;

  // Camera setup
  var ro = vec3<f32>(0.0, 0.0, time * 2.0); // Moving forward
  var ta = ro + vec3<f32>(0.0, 0.0, 1.0);

  // Mouse Interaction (localized thermal/gravity well warping)
  // map mouse to -1..1
  // Same space as uv. Generative mode presents storage row 0 at the screen BOTTOM while the
  // pointer's y is top-down, so the pointer acts at storage row 1 - y.
  let pointer = vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z);
  let mouseUV = (pointer * res - 0.5 * res) / min(res.x, res.y);

  // Distort rays based on mouse proximity
  let mouseDist = length(uv - mouseUV);
  let mouseWarp = exp(-mouseDist * 4.0) * u.zoom_config.w; // only warp if mouse down? or just always based on proximity.

  // apply some warp to the view ray
  var uv_warped = uv;
  if(u.zoom_config.w > 0.5) {
     let dirToMouse = (uv - mouseUV) / max(length(uv - mouseUV), 1e-5);
     uv_warped -= dirToMouse * mouseWarp * 0.2;
  }

  // Camera basis vectors
  let cw = normalize(ta - ro);
  let cu = normalize(cross(cw, vec3<f32>(0.0, 1.0, 0.0)));
  let cv = normalize(cross(cu, cw));

  // Ray direction
  var rd = normalize(uv_warped.x * cu + uv_warped.y * cv + 1.2 * cw);

  // Raymarching
  var t = 0.0;
  var mat = 0.0;
  let maxD = 30.0;

  var hit = false;
  var alpha = 0.0;
  var minDistanceToCore = 100.0;
  var steps = 0;
  var lastMat = 1.0;

  for (var i = 0; i < 100; i++) {
    steps = i + 1;
    let p = ro + rd * t;
    let resMap = map(p, audioIntensity);
    lastMat = resMap.y;

    // Accumulate subsurface scatter/glow effect based on distance to core
    if (resMap.y == 2.0) {
       minDistanceToCore = min(minDistanceToCore, resMap.x);
    }

    if (resMap.x < 0.001) {
      hit = true;
      mat = resMap.y;
      break;
    }
    if (t > maxD) {
      break;
    }
    t += resMap.x * 0.7; // step slightly slower for fine details
  }

  // Rays that crawl along the lattice's gap planes spend the whole step budget skimming silica
  // and end with no hit; painted as open water they drew a dark seam from top to bottom of the
  // screen. Shade them as the silica they were grazing.
  // Sparse lattices cross the same channel in fewer, longer steps, so the threshold scales with
  // density down to 0.5. Below that the view is open water and the fill fades out (no halos).
  let crawlScale = mix(1.6, clamp(u.zoom_params.x, 0.5, 1.0), smoothstep(0.25, 0.5, u.zoom_params.x));
  let crawl = !hit && f32(steps) > 60.0 * crawlScale;
  if (crawl) {
    hit = true;
    mat = lastMat;
  }

  // Background color - deep oceanic gradient
  var col = mix(vec3<f32>(0.01, 0.03, 0.08), vec3<f32>(0.0, 0.01, 0.02), clamp(uv.y + 0.5, 0.0, 1.0));

  if (hit) {
    let p = ro + rd * t;
    let n = calcNormal(p, audioIntensity);
    _ = map(p, audioIntensity); // refresh side channels at the hit point

    // Mouse proximity color shift
    // approximate 3D pos of mouse on a plane
    let mouseWorldPos = ro + normalize(mouseUV.x * cu + mouseUV.y * cv + 1.2 * cw) * t;
    let distToMouseWorld = length(p - mouseWorldPos);
    let mouseColorInfluence = exp(-distToMouseWorld * 0.5) * u.zoom_config.w;
    let mouseProx = exp(-distToMouseWorld * 0.35) * 0.35; // hover light also excites plastids

    var alphaHit = 0.0;
    if (mat == 1.0) {
      // Silica Shell (Glassy Refraction/Reflection)
      let lightDir = normalize(vec3<f32>(1.0, 1.0, -1.0));
      let diff = max(dot(n, lightDir), 0.0);
      let viewDir = -rd;
      let refl = reflect(-lightDir, n);
      let spec = pow(max(dot(viewDir, refl), 0.0), 32.0) * (1.0 + treble * 0.4);

      // Fresnel effect
      let f0 = 0.04;
      let fresnel = f0 + (1.0 - f0) * pow(1.0 - max(dot(n, viewDir), 0.0), 5.0);

      // Glass refraction parameter
      let refrFactor = u.zoom_params.z - 1.0;

      let shellColor = vec3<f32>(0.2, 0.5, 0.6) * diff + vec3<f32>(1.0) * spec * fresnel;
      // Glass refraction of the input through the frustule
      let refrUV = clamp(fragCoord / res + n.xy * 0.05 * refrFactor, vec2<f32>(0.0), vec2<f32>(1.0));
      let refrCol = textureSampleLevel(readTexture, u_sampler, refrUV, 0.0).rgb;
      col = shellColor + fresnel * 0.5 * refrFactor + refrCol * 0.08 * refrFactor;
      // ── Idea 6: centric valve ornament, on the two faces around the local pervalvar poles.
      // Radial costae fork toward the margin, areolae pits run in rows between them, the centre
      // stays hyaline, and a ring of strutted processes beads the margin. Faded once the rib
      // spacing nears the pixel footprint so distant cells do not moire.
      let vdir = g_valve / max(length(g_valve), 1e-5);
      let face = smoothstep(0.45, 0.68, abs(vdir.y)) * (1.0 - g_girdle);
      let rho = length(vdir.xz);
      let phi = atan2(vdir.z, vdir.x + 1e-6);
      let fork = smoothstep(0.46, 0.6, rho);
      let costa = smoothstep(0.1, 0.85, mix(cos(20.0 * phi), cos(40.0 * phi), fork));
      let hyaline = 1.0 - smoothstep(0.13, 0.2, rho);
      let footprint = t / (1.2 * min(res.x, res.y));
      let ribPeriod = 6.2832 * rho * g_radius / mix(20.0, 40.0, fork);
      let lod = smoothstep(1.6, 3.6, ribPeriod / footprint);
      let ornament = face * lod * (1.0 - hyaline);
      let areola = smoothstep(0.2, 0.8, cos(rho * 62.0)) * (1.0 - costa);
      col *= 1.0 - ornament * (0.42 * (1.0 - costa) + 0.3 * areola);
      col += vec3<f32>(0.16, 0.38, 0.42) * ornament * costa * (0.35 + diff);
      col = mix(col, col + vec3<f32>(0.1, 0.22, 0.26), face * hyaline * 0.7);
      let ringBand = (rho - 0.8) / 0.035;
      let knob = pow(max(cos(20.0 * phi), 0.0), 6.0) * exp(-ringBand * ringBand);
      col += vec3<f32>(0.35, 0.75, 0.8) * knob * face * lod * 0.6;
      // ── Idea 3 shading: the girdle band is smooth hyaline silica — a brighter, glassier
      // equatorial ring, with two thin copulae seams across it
      let seams = 0.5 + 0.5 * cos(g_girdle * 18.85);
      col += vec3<f32>(0.12, 0.3, 0.34) * g_girdle * (0.6 + 0.4 * seams) * (0.4 + diff);
      // ── Idea 7 shading: seams between freshly added copulae in the stretched girdle, the
      // dark cleavage furrow, and the two new valves being silicified back to back beside it
      col *= 1.0 - 0.55 * g_copulae - 0.7 * g_furrow * (1.0 - g_newValve);
      col = mix(col, vec3<f32>(1.05, 0.68, 0.24) * (0.35 + 0.2 * u.zoom_params.y), g_newValve * 0.75);
      // ── Idea 5: energy accounting. The core is the only emitter inside the box; its light
      // leaves through the pores, so pore walls glow with the core colour (warm near the cursor),
      // scaled by Bioluminescence (the core's own gain).
      let cellScale = 2.0 / max(0.1, u.zoom_params.x);
      let wall = exp(-abs(g_holes) / (0.03 * cellScale));
      let coreCol = mix(vec3<f32>(0.1, 0.8, 0.9), vec3<f32>(1.0, 0.7, 0.2), mouseColorInfluence);
      let leak = wall * (1.0 - g_girdle) * u.zoom_params.y * 0.35;
      col += coreCol * leak * (1.0 + audioIntensity);
      alphaHit = clamp(0.45 + fresnel * 0.4 + diff * 0.15, 0.0, 1.0);

    } else if (mat == 2.0) {
      // Glowing Core
      var baseGlow = vec3<f32>(0.1, 0.8, 0.9); // Cyan
      let warmGlow = vec3<f32>(1.0, 0.7, 0.2); // Warm Gold

      // Shift hue near mouse
      baseGlow = mix(baseGlow, warmGlow, mouseColorInfluence);

      // Audio reactive intensity and hue
      baseGlow += vec3<f32>(audioIntensity * 0.5, audioIntensity * 0.2, 0.0);

      // Native idea 2: chloroplast plastids with chlorophyll-a fluorescence.
      // Two parietal plastid plates lie against the valves; blue-ish excitation
      // (the mouse light, plus bass pulses) makes them re-emit deep red ~685 nm.
      let plastid = smoothstep(0.35, 0.75, abs(n.y)) * (0.75 + 0.25 * sin(dot(p, vec3<f32>(9.0, 3.0, 5.0)) + time));
      let excitation = clamp(0.15 + mouseColorInfluence * 1.2 + bass * 0.5 + mouseProx * 0.6, 0.0, 2.0);
      let chlorophyllRed = vec3<f32>(0.95, 0.06, 0.1);
      let plastidGold = vec3<f32>(0.55, 0.45, 0.08); // fucoxanthin-brown plastid body
      let fluor = chlorophyllRed * excitation * plastid;
      baseGlow = mix(baseGlow, plastidGold * 1.6, plastid * 0.45) + fluor;

      col = baseGlow * u.zoom_params.y * 2.0;
      alphaHit = clamp(0.7 + plastid * 0.3, 0.0, 1.0);
    } else {
      // Linking spines: silica rods sheathed in faintly glowing mucilage
      let viewDir = -rd;
      let rim = pow(1.0 - max(dot(n, viewDir), 0.0), 2.0);
      col = vec3<f32>(0.15, 0.35, 0.4) * (0.3 + 0.7 * max(dot(n, normalize(vec3<f32>(1.0, 1.0, -1.0))), 0.0))
          + vec3<f32>(0.1, 0.7, 0.8) * rim * u.zoom_params.y * 0.4 * (1.0 + mids * 0.5);
      alphaHit = clamp(0.35 + rim * 0.5, 0.0, 1.0);
    }
    alpha = alphaHit;
  }

  // Subsurface Bioluminescent Glow (volumetric integration approx)
  if (minDistanceToCore < 1.0 && !hit) {
      var glowCol = vec3<f32>(0.0, 0.6, 0.8);
      let warmGlow = vec3<f32>(1.0, 0.6, 0.1);

      // Approximate mouse influence on the ray path
      let rayMouseDist = length(cross(rd, mouseUV.x * cu + mouseUV.y * cv + 1.2 * cw));
      let rayMouseInf = exp(-rayMouseDist * 2.0) * u.zoom_config.w;
      glowCol = mix(glowCol, warmGlow, rayMouseInf);

      let glowStr = exp(-minDistanceToCore * 4.0) * u.zoom_params.y;
      col += glowCol * glowStr * (1.0 + audioIntensity);
      alpha = clamp(glowStr, 0.0, 0.8);
  }

  // Click ripples: phototactic flash wave — cells light up as the pulse passes
  let rippleCount = min(u32(u.config.y), 50u);
  for (var r = 0u; r < rippleCount; r++) {
    let rp = u.ripples[r];
    let age = time - rp.z;
    if (age < 0.0 || age > 2.5) { continue; }
    let rc = (vec2<f32>(rp.x, 1.0 - rp.y) * res - 0.5 * res) / min(res.x, res.y);
    let ring = exp(-pow((length(uv - rc) - age * 0.7) * 12.0, 2.0)) * (1.0 - age / 2.5);
    col += vec3<f32>(0.1, 0.8, 0.9) * ring * 0.4 * u.zoom_params.y * (1.0 + bass * 0.5);
    alpha = max(alpha, ring * 0.6);
  }

  // Fog / Depth of field approximation (fade to background)
  let fogFactor = 1.0 - exp(-t * 0.05);
  // Distance fog. A ray that grazed many frustules (high step count) fades into their
  // scattered light instead of into dark water; open water keeps the deep blue.
  let scatter = smoothstep(40.0, 90.0, f32(steps) / crawlScale);
  let bgColor = mix(vec3<f32>(0.01, 0.02, 0.05), vec3<f32>(0.05, 0.14, 0.18), scatter);
  col = mix(col, bgColor, clamp(fogFactor, 0.0, 1.0));

  // Exact temporal feedback from C (faint mucilage glide trails)
  let dims = vec2<i32>(textureDimensions(dataTextureC));
  let prevCoord = clamp(coord, vec2<i32>(0), dims - vec2<i32>(1));
  let previous = textureLoad(dataTextureC, prevCoord, 0);
  col = mix(col, previous.rgb * 0.9, 0.06 + mids * 0.03);

  col = acesToneMap(col * (1.1 + bass * 0.2));
  let finalAlpha = clamp(alpha * (1.0 - fogFactor * 0.5) + previous.a * 0.05, 0.0, 1.0);
  let finalColor = vec4<f32>(col, finalAlpha);

  var depth = 0.0;
  if (hit) {
    depth = clamp(1.0 - t / maxD, 0.0, 1.0);
  }

  textureStore(writeTexture, coord, finalColor);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, finalColor);
}