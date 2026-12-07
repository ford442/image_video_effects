// ═══════════════════════════════════════════════════════════════════
//  Celestial Nanite-Swarm Nebula
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-10, 2026-11-19, 2026-11-29, 2026-11-30, 2026-12-07
//  Ideas: shepherd-ring traffic lanes around the cursor attractor; quorum-front ignition where synchronized nanite cohorts flip into amber pulse bands; Kuramoto nanite sync flashes; lattice self-assembly docking; Beer-Lambert face dust; Henyey-Greenstein backlit dust silver-lining from a hidden beacon star; flash relay across shared Voronoi faces; wind bow and lee around the cursor; nanite corona shell; docking weld; ion wake; sync-flash afterimage (C read, per-channel lag); beacon-star occultation
//  A packing: ACES display RGBA + semantic alpha; C read back as display colour (sync-flash afterimage)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Swarm Density, y=Constellation Link, z=Wind Speed, w=Geometric Order

// One density sample of the nebula: HEAD's scalar density plus what the ideas need.
struct NebulaSample {
    density: f32,   // HEAD density (cells + links + lattice)
    blink: f32,     // Idea 1: Kuramoto flash of the nearest nanite, 0..1
    core: f32,      // closeness to the nearest nanite's feature point
    dust: f32,      // Idea 3: Voronoi-face dust mask, 0..1
    corona: f32,    // thin shell at F1 = 0.12, the nanite's own halo
    wake: f32,      // short streak behind the nanite, opposite the drift
};

struct Voro {
    f: vec2<f32>,    // F1, F2 (HEAD)
    cell: vec3<f32>, // nearest (docked) feature point, voronoi space
    id: vec3<f32>,   // per-nanite hash of the nearest cell
};

fn hash3(p: vec3<f32>) -> vec3<f32> {
    var q = fract(p * vec3<f32>(0.1031, 0.1030, 0.0973));
    q += vec3<f32>(dot(q, q.yxz + vec3<f32>(33.33)));
    return fract((q.xxy + q.yxx) * q.zyx);
}

// Idea 2: nearest point on the 12 edges of the lattice box (half-size 0.5, period 4 — the HEAD lattice), world space.
fn latticeEdgePoint(w: vec3<f32>) -> vec3<f32> {
    let node = 4.0 * round(w / 4.0);
    let q = w - node;
    let h = 0.5;
    let s = select(vec3<f32>(-h), vec3<f32>(h), q >= vec3<f32>(0.0));
    let c = clamp(q, vec3<f32>(-h), vec3<f32>(h));
    let ea = vec3<f32>(c.x, s.y, s.z);
    let eb = vec3<f32>(s.x, c.y, s.z);
    let ec = vec3<f32>(s.x, s.y, c.z);
    let da = dot(q - ea, q - ea);
    let db = dot(q - eb, q - eb);
    let dc = dot(q - ec, q - ec);
    var best = ea;
    var bd = da;
    if (db < bd) { best = eb; bd = db; }
    if (dc < bd) { best = ec; }
    return node + best;
}

// HEAD F1/F2 Voronoi, now also returning the nearest nanite (id + position) and letting feature points dock.
// flow = the voronoi-space advection offset, so a feature point P lives at world (P - flow) * 0.5.
fn voronoi(x: vec3<f32>, flow: vec3<f32>, assemble: f32, time: f32) -> Voro {
    let n = floor(x);
    let f = fract(x);
    var res = vec2<f32>(8.0);
    var cell = vec3<f32>(0.0);
    var id = vec3<f32>(0.0);

    for (var k: i32 = -1; k <= 1; k = k + 1) {
        for (var j: i32 = -1; j <= 1; j = j + 1) {
            for (var i: i32 = -1; i <= 1; i = i + 1) {
                let g = vec3<f32>(f32(i), f32(j), f32(k));
                let o = hash3(n + g);
                let hh = hash3(n + g + vec3<f32>(17.13, 5.71, 9.37));
                var fp = n + g + o;

                // Idea 2: lattice self-assembly — as Geometric Order rises each nanite docks onto the nearest
                // lattice edge. Docking is staggered per nanite (hh.z) and breathes slowly, so the swarm is seen
                // assembling / shedding rather than cross-fading. Target is clamped inside the nanite's own cell
                // so the 3x3x3 search stays valid; far nanites feel a weaker pull.
                if (assemble > 0.001) {
                    let edgeV = latticeEdgePoint((fp - flow) * 0.5) * 2.0 + flow;
                    let tgt = clamp(edgeV, n + g + vec3<f32>(0.02), n + g + vec3<f32>(0.98));
                    let dock = smoothstep(0.0, 1.0,
                        assemble * 1.5 - hh.z * 0.6 + 0.2 * sin(time * 0.35 + hh.x * 6.2831));
                    let reach = exp(-length(edgeV - fp) * 0.45);
                    fp = mix(fp, tgt, dock * reach);
                }

                let r = fp - x;
                let d = dot(r, r);

                if (d < res.x) {
                    res.y = res.x;
                    res.x = d;
                    cell = fp;
                    id = hh;
                } else if (d < res.y) {
                    res.y = d;
                }
            }
        }
    }
    return Voro(vec2<f32>(sqrt(res.x), sqrt(res.y)), cell, id);
}

// Idea 1: Kuramoto nanite sync. Mean-field Kuramoto reduces, per oscillator, to the Adler equation
//   dθ/dt = Δω - K sin θ,  θ = φ_i - Ψ
// which has a closed form, so it is stateless: |Δω| <= K locks at θ* = asin(Δω/K); otherwise the
// phase slips with period 2π/√(Δω²-K²). Ψ is a travelling mean-field phase, so locked nanites flash
// in sweeping waves. K rises with Geometric Order (bass kicks it); at K = 0 every nanite free-runs.
fn kuramotoBlink(id: vec3<f32>, cellWorld: vec3<f32>, K: f32, time: f32) -> f32 {
    let psi = 2.2 * time - dot(cellWorld, vec3<f32>(0.9, 0.35, 0.6));
    var dw = (id.x - 0.5) * 2.4;
    dw = select(dw, 0.001, abs(dw) < 0.001);
    let tau = time + id.y * 40.0;
    var theta: f32;
    if (abs(dw) <= K) {
        theta = asin(clamp(dw / K, -1.0, 1.0));
    } else {
        let w = sqrt(max(dw * dw - K * K, 0.0));
        theta = 2.0 * atan((K + w * tan(0.5 * w * tau)) / dw);
    }
    return pow(max(0.5 + 0.5 * cos(psi + theta), 0.0), 8.0);
}

fn map_density(p: vec3<f32>) -> NebulaSample {
    let density_param = u.zoom_params.x;
    let link_param = u.zoom_params.y;
    let wind_param = u.zoom_params.z;
    let order_param = u.zoom_params.w;
    let time = u.config.x;
    let aspect = u.config.z / max(u.config.w, 1.0);

    var pos = p;
    // NOTE: speed-scaled phase (HEAD) — moving Wind Speed re-phases the drift; unavoidable without persistent state.
    let t = u.config.x * (0.2 + wind_param * 0.5);

    // Mouse attractor (fixed): compared in undrifted camera space. The cursor ray crosses z = 0 at
    // xy = p_mouse * 5 (camera at z = -5, rd = (p, 1)), so the pull point now sits under the pointer, aspect-correct.
    let pm = (u.zoom_config.yz - vec2<f32>(0.5)) * 2.0 * vec2<f32>(aspect, 1.0);
    let mouse_pos = vec3<f32>(pm * 5.0, 0.0);
    let dist_to_mouse = length(pos - mouse_pos);
    let pull = exp(-dist_to_mouse * 0.5) * 2.0;

    if (dist_to_mouse > 0.01) {
        pos = mix(pos, mouse_pos, pull * 0.1);
    }
    // ── Idea: wind bow and lee. The cursor clump is an obstacle in the wind
    // that already advects the swarm. Density piles on the windward face and
    // the lee is a cleared corridor. Wind Speed scales both.
    let windDir = normalize(vec3<f32>(1.0, 0.25, 0.6));
    let relW = pos - mouse_pos;
    let alongW = dot(relW, windDir);
    let periW = relW - windDir * alongW;
    let windAmt = 0.35 + wind_param;
    let bow = exp(-dot(periW, periW) * 2.2) * exp(-abs(alongW) * 0.85) * (1.0 - smoothstep(-0.15, 0.2, alongW));
    let lee = exp(-dot(periW, periW) * 0.5) * smoothstep(0.0, 0.7, alongW) * exp(-max(alongW, 0.0) * 0.45);
    // Idea 4: shepherd lanes — narrow orbital traffic corridors around the cursor attractor.
    let laneAng = atan2(pos.y - mouse_pos.y, pos.x - mouse_pos.x);
    let lane = pow(max(cos(laneAng * 6.0 - t * 1.3), 0.0), 6.0) * exp(-dist_to_mouse * 0.35);

    pos.x += sin(t * 0.5) * 2.0;
    pos.z += cos(t * 0.3) * 2.0;

    let flow = vec3<f32>(t, t * 0.5, -t);
    let v = voronoi(pos * 2.0 + flow, flow, order_param, time);
    let cell_density = 1.0 - v.f.x;
    let link_density = v.f.y - v.f.x;

    var density = cell_density * (0.5 + density_param * 0.5);
    density += link_density * link_param * 0.5;

    var q = pos;
    q.x = q.x - round(q.x / 4.0) * 4.0;
    q.y = q.y - round(q.y / 4.0) * 4.0;
    q.z = q.z - round(q.z / 4.0) * 4.0;

    let box_d = length(max(abs(q) - vec3<f32>(0.5), vec3<f32>(0.0))) - 0.1;
    // Fixed: HEAD smoothstep(0.5, 0.0, x) had reversed edges; same curve, spec-safe form.
    let shape_density = 1.0 - smoothstep(0.0, 0.5, box_d);

    // Bass swells the constellation links (correct audio source)
    let bass = plasmaBuffer[0].x;
    let audio_react = bass * 0.5;

    density = mix(density, density * shape_density * 2.0, order_param);
    density += audio_react * link_density;
    density += lane * order_param * 0.18;
    density = max(density * (1.0 - lee * 0.5 * windAmt) + bow * 0.42 * windAmt, 0.0);

    // Idea 1: coupling K from Geometric Order; bass kicks it (audio rides along, not the idea).
    let K = order_param * 1.6 * (1.0 + bass * 0.6);
    let blink = kuramotoBlink(v.id, (v.cell - flow) * 0.5, K, time);

    // Idea 3: face dust — thin sheets where F2 ≈ F1 (the Voronoi faces between nanites), thinned inside
    // bright cell cores so the dark lanes sit *between* the glowing nanites.
    let face = 1.0 - smoothstep(0.0, 0.1, link_density);
    let dust = face * (1.0 - smoothstep(0.35, 0.7, cell_density));
    // ── Idea: nanite corona. A shell outside the core, wide enough that a
    // march step cannot skip it. F1 is in voronoi space (world × 2).
    let corona = exp(-abs(v.f.x - 0.12) * 8.0);

    // ── Idea (2026-11-30): ion wake. A short streak behind the nanite, opposite
    // the advection the Voronoi already uses. Wind Speed lengthens the gain.
    let relN = pos * 2.0 + flow - v.cell;
    let fd = vec3<f32>(0.6666667, 0.3333333, -0.6666667);
    let back = -dot(relN, fd);
    let periN = relN + fd * back;
    let wake = exp(-dot(periN, periN) * 18.0) * smoothstep(0.02, 0.09, back) * exp(-back * 2.6) * (0.35 + wind_param);

    return NebulaSample(max(0.0, density - 0.3), blink, 1.0 - smoothstep(0.0, 0.3, v.f.x), dust, corona, wake);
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
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let res = vec2<f32>(u.config.z, u.config.w);
    if (f32(global_id.x) >= res.x || f32(global_id.y) >= res.y) {
        return;
    }
    let uv = vec2<f32>(f32(global_id.x) / res.x, f32(global_id.y) / res.y);
    let p = (uv - 0.5) * 2.0 * vec2<f32>(res.x / res.y, 1.0);

    // Audio reactivity: treble sparkles the nanite glow
    let treble = plasmaBuffer[0].z;
    let bass = plasmaBuffer[0].x;

    let ro = vec3<f32>(0.0, 0.0, -5.0);
    let rd = normalize(vec3<f32>(p, 1.0));

    let IDEA_7 = 1.0;
    var col = vec3<f32>(0.0);
    var t = 0.0;
    var density_sum = 0.0;
    var firstHitT = -1.0;
    var trans = 1.0; // Idea 3: Beer-Lambert transmittance through the face dust

    // ── Idea 6: Henyey-Greenstein backlit dust (§12.2 HG phase) ──
    // A beacon star hides behind the swarm, up-right of centre; the face dust forward-scatters it,
    // so dust sheets near its line of sight get a warm silver lining. Phase depends only on the ray.
    let IDEA_6 = 1.0;
    let beaconDir = normalize(vec3<f32>(0.45, -0.3, 1.0));
    let hgG = 0.85;
    let hgDen = max(1.0 + hgG * hgG - 2.0 * hgG * dot(rd, beaconDir), 1e-4);
    let hgPhase = (1.0 - hgG * hgG) / (12.566 * hgDen * sqrt(hgDen));
    let beaconCol = vec3<f32>(1.0, 0.86, 0.62) * hgPhase * (1.0 + bass * 0.5) * IDEA_6;

    for (var i = 0; i < 60; i = i + 1) {
        let pos = ro + rd * t;
        let s = map_density(pos);
        let d = s.density;
        let dt = max(0.05, 0.1 - d*0.05);

        if (d > 0.01) {
            // Idea 1: the cyan nanite glow carries the Kuramoto flash (mean gain ≈ 1 so the average look holds),
            // plus a white-cyan hot core on the flashing nanite itself.
            let biolum = vec3<f32>(0.0, 0.8, 1.0) * d * (0.75 + 1.3 * s.blink)
                       + vec3<f32>(0.75, 1.0, 1.0) * d * s.blink * s.core * 0.8;
            let plasma = vec3<f32>(1.0, 0.0, 0.8) * d * u.zoom_params.y;
            let gold = vec3<f32>(1.0, 0.8, 0.0) * d * u.zoom_params.w;

            // Idea 5: quorum-front ignition — synchronized cohorts flare amber as they pass lock threshold.
            let quorum = smoothstep(0.58, 0.82, s.blink) * (1.0 - smoothstep(0.0, 0.65, s.core));
            let quorum_col = vec3<f32>(1.0, 0.45, 0.16) * quorum * d * (0.8 + bass * 0.4);
            let local_col = (biolum + plasma + gold + quorum_col) * (1.0 + treble * 0.8);

            let atten = exp(-t * 0.2);
            col += local_col * atten * 0.1 * trans;
            density_sum += d * 0.1;
            firstHitT = select(firstHitT, t, firstHitT < 0.0);
        }

        // Idea 6: in-scatter of the beacon by the dust, itself attenuated by the dust in front.
        col += beaconCol * s.dust * trans * dt * 0.3 * exp(-t * 0.2);
        // ── Idea 7: flash relay — a flashing nanite hands its pulse to the face sheets it shares with its
        // neighbours (the dust lies where nothing else emits), so the faces light magenta in the Kuramoto wave. ──
        col += vec3<f32>(1.0, 0.15, 0.85) * s.blink * s.dust * trans * dt * (0.6 + u.zoom_params.y) * exp(-t * 0.2) * IDEA_7;
        // Corona sits outside the dense core, so it is added whether or not the cell fill fired.
        col += vec3<f32>(0.55, 0.88, 1.0) * s.corona * (0.4 + 0.6 * s.blink) * trans * (0.45 + u.zoom_params.x) * 0.22 * exp(-t * 0.2);
        // ── Idea (2026-11-30): docking weld. Where a face sheet meets a nanite core.
        // Geometric Order is the docking amount; at 0 there is no weld.
        let weld = s.dust * s.core * u.zoom_params.w;
        col += vec3<f32>(1.0, 0.88, 0.55) * weld * trans * 0.2 * exp(-t * 0.2);
        col += vec3<f32>(0.4, 0.72, 1.0) * s.wake * trans * 0.2 * exp(-t * 0.2);
        density_sum += s.corona * 0.012;
        // Idea 3: dust absorbs light from everything behind it (emission-only HEAD had no extinction).
        trans *= exp(-0.7 * s.dust * dt);

        if (density_sum > 0.95 || trans < 0.02) {
            break;
        }

        t += dt;
    }
    // ── Idea 13 (2026-12-07): beacon-star occultation ──
    // The HG silver lining has a source: the beacon star itself, seen along beaconDir as a small hot disc + halo.
    // The march's own transmittance extinguishes it, so the drifting face-dust sheets occult and uncover it.
    let beaconCos = dot(rd, beaconDir);
    let beaconDisc = smoothstep(0.99955, 0.99985, beaconCos);
    let beaconHalo = exp((beaconCos - 1.0) * 900.0) * 0.6;
    col += vec3<f32>(1.0, 0.86, 0.62) * (beaconDisc * 2.5 + beaconHalo) * trans * (1.0 + bass * 0.5);

    // (Ray length stays HEAD's: 60 steps x <= 0.1, so t <= 6 — the march ends just past the z = 0 lattice plane.)

    let coverage = min(density_sum + (1.0 - trans) * 0.35, 1.0);
    // Fixed: HEAD's (1 - |p|*0.5) went negative in 16:9 corners and pow() below turned them NaN.
    let bg = vec3<f32>(0.01, 0.02, 0.05) * max(1.0 - length(p)*0.5, 0.0);
    col = col + bg * (1.0 - coverage);

    col = pow(max(col, vec3<f32>(0.0)), vec3<f32>(0.8));

    // Bass-warmed tint (HEAD called this "chromatic aberration"; it is a flat per-channel tint, not an offset)
    let hitDepth = select(0.0, clamp(1.0 - firstHitT / 10.0, 0.0, 1.0), firstHitT >= 0.0);
    let caStr = 0.003 * (1.0 + bass) + hitDepth * 0.001;
    col = max(vec3<f32>(col.r + caStr, col.g, col.b - caStr * 0.5), vec3<f32>(0.0));

    // Alpha: accumulated nebula opacity (emission + dust) over the cosmic void, never flat 1.0
    let alpha = clamp(coverage + length(bg), 0.0, 1.0);
    var disp = acesToneMap(col * 1.1);
    let coord = vec2<i32>(global_id.xy);

    // ── Idea 12 (2026-12-07): sync-flash afterimage (THE READ, §12.9 I per-channel lag) ──
    // A Kuramoto cohort flashes in a sweeping wave; each flash is a hot white-cyan core that dies in a beat. Where last
    // frame's display colour (A = ACES display, so C is the same space) was a cyan/white flash that is now FADING
    // (prev brighter than now), the fall is slowed per channel — red lets go first (0.60), blue last (0.92) — so the
    // wave leaves a short blue-shifted afterimage. Output stays between now and max(prev, now): never darkens, gain < 1,
    // and a steady or static frame (prev == now) is untouched, so nothing smears. A lead gate drops history far
    // brighter than this frame (a foreign picture left in C after a slot switch); zero C adds nothing. Static camera,
    // slow drift: same-pixel read. Lag is per frame (frame-rate bound).
    let prevC = textureLoad(dataTextureC, clamp(coord, vec2<i32>(0), vec2<i32>(res) - vec2<i32>(1)), 0);
    let prevL = dot(prevC.rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
    let nowL = dot(disp, vec3<f32>(0.2126, 0.7152, 0.0722));
    let fading = smoothstep(0.004, 0.03, prevL - nowL) * (1.0 - smoothstep(0.03, 0.06, prevL - nowL));
    let flashy = fading * smoothstep(-0.02, 0.06, prevC.b - prevC.r);
    disp = mix(disp, max(prevC.rgb, disp), vec3<f32>(0.60, 0.82, 0.92) * flashy);
    let out = vec4<f32>(disp, alpha);

    textureStore(writeTexture, coord, out);
    textureStore(writeDepthTexture, coord, vec4<f32>(hitDepth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coord, out);
}
