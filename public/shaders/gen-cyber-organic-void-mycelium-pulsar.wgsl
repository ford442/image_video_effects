// ═══════════════════════════════════════════════════════════════════
//  Cyber-Organic Void-Mycelium Pulsar
//  Category: generative
//  Features: raymarching, bioluminescent, mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-10, 2026-10-25, 2026-11-29, 2026-11-30, 2026-12-07
//  Ideas: rhizomorphic root-fan branches sprouting from each node; electroplaque ring discharges around pulsing spores;
//         Fresnel-Schlick obsidian sheen (§12.2F); Rayleigh-weighted subspace fog (§12.2F);
//         pulsar dipole beams sweeping from every junction node; action-potential wavefront firing the lattice cell by cell;
//         septal plates with an open pore; spore-fall columns under each node;
//         pulsar sweep phosphor (C held per-channel, §12.9I per-channel lag); Spitzenkörper tip glow on the root fans
//  HEAD fixes: y-down uv (upside-down camera), held-mouse rd rotation read updated components and
//         dropped the lookAt basis; obsidian ambient so the lattice is visible; camera was on a
//         domain-repetition seam (1px glitch line along the centre row)
//  HEAD fixes (2026-11-29): node bioluminescence and spore bloom never ran (the material test was
//         false on every pixel); rays that ran out of march steps were lit with full AO
//  A packing: ACES display RGBA (C = last frame's display colour, read by the sweep phosphor)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Density, y=Spore Glow, z=Twist, w=Fog

const MAX_STEPS: i32 = 100;
const SURF_DIST: f32 = 0.001;
const MAX_DIST: f32 = 100.0;

fn rot(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * (1.0 / 4.0);
}

fn hash3(p: vec3<f32>) -> vec3<f32> {
    var p2 = vec3<f32>(dot(p, vec3<f32>(127.1, 311.7, 74.7)),
                       dot(p, vec3<f32>(269.5, 183.3, 246.1)),
                       dot(p, vec3<f32>(113.5, 271.9, 124.6)));
    return -1.0 + 2.0 * fract(sin(p2) * 43758.5453123);
}

fn sdCapsule(p: vec3<f32>, a: vec3<f32>, b: vec3<f32>, r: f32) -> f32 {
    let pa = p - a;
    let ba = b - a;
    let h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Idea 2 — a bead running out from the node along each axis tube.
fn sporePulse(q: vec3<f32>, time: f32, mids: f32) -> f32 {
    let reach = fract(time * (0.35 + mids * 1.35)) * 1.7;
    // (one exp per bead: exp(a)·exp(b) = exp(a+b), same value, pays for the beam loop)
    let beadX = exp(-abs(abs(q.x) - reach) * 16.0 - length(q.yz) * 12.0);
    let beadY = exp(-abs(abs(q.y) - reach) * 16.0 - length(q.xz) * 12.0);
    let beadZ = exp(-abs(abs(q.z) - reach) * 16.0 - length(q.xy) * 12.0);
    return beadX + beadY + beadZ;
}

// Idea 10 — the three root-fan apices (Idea 3's capsule ends), in the same twisted cell frame.
const TIP_A: vec3<f32> = vec3<f32>(0.95, -1.05, 0.55);
const TIP_B: vec3<f32> = vec3<f32>(-0.95, -1.05, -0.55);
const TIP_C: vec3<f32> = vec3<f32>(0.6, -1.0, -0.95);

fn map(p: vec3<f32>, time: f32, bass: f32, mids: f32, density: f32, twist_str: f32) -> vec4<f32> {
    var q = p;

    // Domain repetition / Grid
    let cell_size = 4.0 / max(density, 0.1);
    q = (fract(q / cell_size) - 0.5) * cell_size;

    // Twist — a real 2D rotation (the old second row read the updated q.x).
    let angle = length(p.xy) * twist_str * 0.1 + time * 0.2;
    let cs = cos(angle);
    let sn = sin(angle);
    let qx = q.x * cs - q.y * sn;
    let qy = q.x * sn + q.y * cs;
    q = vec3<f32>(qx, qy, q.z);

    // Mycelium branches (cylinders)
    let r1 = length(q.xy) - 0.1 - bass * 0.05;
    let r2 = length(q.yz) - 0.1 - bass * 0.05;
    let r3 = length(q.xz) - 0.1 - bass * 0.05;
    var d = smin(r1, r2, 0.5);
    d = smin(d, r3, 0.5);

    // Idea 1 — anastomosis: short bridges tying the three axis tubes into one junction.
    let anastomosis = min(
        sdCapsule(q, vec3<f32>(0.55, 0.0, 0.0), vec3<f32>(0.0, 0.55, 0.0), 0.04),
        min(
            sdCapsule(q, vec3<f32>(0.55, 0.0, 0.0), vec3<f32>(0.0, 0.0, 0.55), 0.04),
            sdCapsule(q, vec3<f32>(0.0, 0.55, 0.0), vec3<f32>(0.0, 0.0, 0.55), 0.04)
        )
    );
    d = smin(d, anastomosis, 0.18);

    // Idea 3 — rhizomorphic root-fan side branches.
    let rootA = sdCapsule(q, vec3<f32>(0.0, -0.2, 0.0), vec3<f32>(0.95, -1.05, 0.55), 0.035);
    let rootB = sdCapsule(q, vec3<f32>(0.0, -0.2, 0.0), vec3<f32>(-0.95, -1.05, -0.55), 0.035);
    let rootC = sdCapsule(q, vec3<f32>(0.0, -0.2, 0.0), vec3<f32>(0.6, -1.0, -0.95), 0.03);
    d = smin(d, min(rootA, min(rootB, rootC)), 0.14);

    // Nodes (spheres)
    let node_dist = length(q) - (0.3 + bass * 0.2);
    d = smin(d, node_dist, 0.8);

    // Add some noise displacement
    let disp = sin(10.0*p.x)*sin(10.0*p.y)*sin(10.0*p.z) * 0.05;
    d += disp;

    // y = distance to the node sphere (drives node bioluminescence and its halo)
    let pulse = sporePulse(q, time, mids);

    // w = distance to the nearest root-fan apex (Idea 10's Spitzenkörper)
    let tipD = min(length(q - TIP_A), min(length(q - TIP_B), length(q - TIP_C)));

    return vec4<f32>(d, node_dist, pulse, tipD);
}

// ── Idea 6: action potential. A plane wave of electrical spikes crosses the lattice one cell at
// a time: each junction snaps on as the front reaches it, then repolarises exponentially.
// `delay` is the cell's lag along the wave, dot(cell, WAVE).
const WAVE: vec3<f32> = vec3<f32>(0.19, 0.11, 0.23);

fn actionPotential(delay: f32, time: f32) -> f32 {
    let ph = fract(time * 0.45 - delay);
    return smoothstep(0.0, 0.05, ph) * exp(-ph * 5.0);
}

// ── Idea 5: pulsar dipole. Each junction spins a tilted magnetic axis; the parity of the cell
// mirrors it, so neighbours sweep against one another.
fn dipoleAxis(cell: vec3<f32>, spin: vec3<f32>) -> vec3<f32> {
    return spin * (1.0 - 4.0 * fract(cell.yzx * 0.5));
}

fn getNormal(p: vec3<f32>, time: f32, bass: f32, mids: f32, density: f32, twist_str: f32) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    let n = vec3<f32>(
        map(p + e.xyy, time, bass, mids, density, twist_str).x - map(p - e.xyy, time, bass, mids, density, twist_str).x,
        map(p + e.yxy, time, bass, mids, density, twist_str).x - map(p - e.yxy, time, bass, mids, density, twist_str).x,
        map(p + e.yyx, time, bass, mids, density, twist_str).x - map(p - e.yyx, time, bass, mids, density, twist_str).x
    );
    return normalize(n);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let res = vec2<f32>(u.config.z, u.config.w);
    let coords = vec2<i32>(global_id.xy);
    if (f32(coords.x) >= res.x || f32(coords.y) >= res.y) {
        return;
    }
    let uv = (vec2<f32>(coords) - 0.5 * res) / res.y;
    let time = u.config.x;

    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;

    let density = u.zoom_params.x;
    let spore_glow = u.zoom_params.y;
    let twist_str = u.zoom_params.z;
    let fog_dens = u.zoom_params.w;

    // Camera setup
    // HEAD fix: y=0 is exactly a domain-repetition cell boundary, so the centre-row rays (rd.y=0)
    // skated the seam and drew a 1px glitch line; ride half a unit off the seam.
    var ro = vec3<f32>(time, 0.5, -time * 2.0); // Moving through the void
    let lookAtTarget = ro + vec3<f32>(-1.0, 0.0, 2.0);

    // HEAD fix: uv is y-down, so the default camera was upside-down; the held-mouse branch
    // rotated rd with already-updated components and dropped the lookAt basis. Build the
    // basis once (y-up), then yaw/pitch the forward vector when the pointer is held.
    var f = normalize(lookAtTarget - ro);
    if (u.zoom_config.w > 0.0) {
        let mouse_uv = (u.zoom_config.yz - 0.5) * vec2<f32>(res.x / res.y, 1.0);
        let yaw = rot(mouse_uv.x * 3.14);
        let fxz = yaw * vec2<f32>(f.x, f.z);
        let pitch = -mouse_uv.y * 1.4;
        f = normalize(vec3<f32>(fxz.x, f.y + pitch, fxz.y));
    }
    let r = normalize(cross(vec3<f32>(0.0, 1.0, 0.0), f));
    let u_vec = cross(f, r);
    let rd = normalize(r * uv.x - u_vec * uv.y + f * 1.0);

    // Raymarching
    var dO: f32 = 0.0;
    var dS: f32 = 0.0;
    var p: vec3<f32>;
    var nodeDist: f32 = 1000.0;
    // Rescue: HEAD left this at 0 when the march ran out of steps, so unconverged rays got AO = 1.
    var steps: i32 = MAX_STEPS;
    var min_dist_to_spore: f32 = 1000.0;
    var minDelay = 0.0;
    var pulseAccum = 0.0;
    var fallAccum = 0.0;
    var minTip = 1000.0;
    var tipCell = vec3<f32>(0.0);

    // ── Idea 5: one spinning, tilted dipole per node; the beams live inside their own cell
    let cellSize = 4.0 / max(density, 0.1);
    let spinA = time * 1.3;
    let spinAxis = normalize(vec3<f32>(cos(spinA), 0.55, sin(spinA)));
    let beamLen = 0.47 * cellSize;
    let invCell = 1.0 / cellSize;
    let invLen = 1.0 / beamLen;
    var beamBest = 0.0;
    var beamT = 0.0;
    var beamDelay = 0.0;

    for (var i = 0; i < MAX_STEPS; i++) {
        p = ro + rd * dO;
        let map_res = map(p, time, bass, mids, density, twist_str);
        dS = map_res.x;
        nodeDist = map_res.y;
        pulseAccum = max(pulseAccum, map_res.z * exp(-dS * 6.0));

        // Track closest distance to nodes (spores) for glow
        let cell = floor(p * invCell);
        let delay = dot(cell, WAVE);
        let tipCloser = map_res.w < minTip;
        minTip = select(minTip, map_res.w, tipCloser);
        tipCell = select(tipCell, cell, tipCloser);
        let closer = nodeDist < min_dist_to_spore;
        min_dist_to_spore = select(min_dist_to_spore, nodeDist, closer);
        minDelay = select(minDelay, delay, closer);

        // Spore-fall column: dust leaves the node downward (shaded after the march).
        let cellMid = (cell + 0.5) * cellSize;
        let drop = p - cellMid;
        let fall = exp(-dot(drop.xz, drop.xz) * (2.4 / cellSize))
                 * smoothstep(0.02, -0.25, drop.y)
                 * exp(clamp(drop.y, -8.0, 0.0) * 0.5);
        fallAccum = max(fallAccum, fall);

        // Idea 5: analytic closest approach between the view ray and this cell's beam segment
        let ax = dipoleAxis(cell, spinAxis);
        let w0 = ro - (cell + 0.5) * cellSize;
        let b = dot(rd, ax);
        let dRay = dot(rd, w0);
        let along = clamp((dot(ax, w0) - b * dRay) / max(1.0 - b * b, 0.001), -beamLen, beamLen);
        let tRay = along * b - dRay;
        let off = w0 + rd * tRay - ax * along;
        let reach = abs(along) * invLen;
        let width = 0.025 + 0.11 * reach;                       // the cone opens outward
        let x2 = dot(off, off) / (width * width);
        // only count light the march has already reached, so a beam behind a hypha cannot
        // out-compete (and punch a hole in) one in front of it; faded at both ends and near the eye
        let gate = saturate((dO + max(dS, 0.0) - tRay) * 2.86 + 0.71)
                 * saturate(reach * 4.5 - 0.36) * saturate(tRay * 0.9 - 0.09);
        let shaft = (1.0 - reach) * gate / (1.0 + x2 * x2);
        let stronger = shaft > beamBest;
        beamBest = select(beamBest, shaft, stronger);
        beamT = select(beamT, tRay, stronger);
        beamDelay = select(beamDelay, delay, stronger);

        if (abs(dS) < SURF_DIST || dO > MAX_DIST) {
            steps = i;
            break;
        }
        dO += dS;
    }

    var col = vec3<f32>(0.0);
    let depth = dO;
    // eases node light off when the camera is skimming a junction, so it cannot wash the frame
    let nearFade = smoothstep(0.1, 2.0, dO);

    if (dO < MAX_DIST) {
        let n = getNormal(p, time, bass, mids, density, twist_str);

        // Lighting
        let lightDir = normalize(vec3<f32>(1.0, 2.0, -1.0));
        let diff = max(dot(n, lightDir), 0.0);
        let ao = 1.0 - f32(steps) / f32(MAX_STEPS);

        // Obsidian material (HEAD fix: a faint violet ambient so the lattice reads; it was
        // 0.05*diff only and the tubes vanished into the void)
        col = vec3<f32>(0.05, 0.05, 0.06) * (diff + 0.35) * ao;

        // Specular
        let refl = reflect(-lightDir, n);
        let spec = pow(max(dot(refl, -rd), 0.0), 32.0);
        col += vec3<f32>(0.2) * spec;

        // ── Idea 1 (§12.2F Fresnel–Schlick): obsidian is a glassy dielectric (F0≈0.04), so
        // grazing edges of every tube glint with the abyssal violet and the lattice shows up.
        let cosV = clamp(dot(n, -rd), 0.0, 1.0);
        let omc = 1.0 - cosV;
        let schlick = 0.04 + 0.96 * omc * omc * omc * omc * omc;
        col += vec3<f32>(0.34, 0.20, 0.62) * schlick * (0.6 + 0.4 * diff) * ao;

        let hitCell = floor(p / cellSize);
        let spike = actionPotential(dot(hitCell, WAVE), time);

        // Node Bioluminescence (Cyan, Magenta, Green)
        // Rescue: HEAD's material test was never true, so this never showed. Weighted by closeness
        // to the node sphere, at a gain that keeps the obsidian dark between spikes.
        let nodeW = 1.0 - smoothstep(0.12, 0.27, nodeDist);
        let emit_color = vec3<f32>(
            0.5 + 0.5 * sin(p.x * 2.0 + time),
            0.5 + 0.5 * sin(p.y * 2.0 + time + 2.0),
            0.5 + 0.5 * sin(p.z * 2.0 + time + 4.0)
        );
        // mycelial veining so the glow has structure instead of a flat disc
        let vein = 0.5 + 0.5 * sin(p.x * 17.0 + sin(p.y * 13.0)) * sin(p.z * 15.0 - time * 1.5);
        // Boost emission on bass; Idea 6 fires the node as the wavefront arrives
        // (Spore Glow is compressed here, and very close hits are eased off, so nodes never flat-clip)
        let nodeGain = spore_glow / (1.0 + 0.3 * spore_glow) * nearFade;
        col += emit_color * (1.0 + bass * 2.0) * nodeGain * nodeW * (0.036 + 0.43 * spike) * (0.25 + vein * vein * 1.5);

        // Idea 4 — electroplaque discharge rings around pulsing nodes.
        var qn = (fract(p / cellSize) - 0.5) * cellSize;
        let ring = exp(-abs(length(qn) - 0.45) * 22.0) * pow(max(sin(time * 6.0 + qn.y * 9.0), 0.0), 7.0);
        col += vec3<f32>(0.16, 0.85, 1.0) * ring * (0.22 + bass * 0.25) * (0.7 + 2.5 * spike);

        // Idea 6: the front also travels over the hyphae of the firing cell as an electric sheen
        col += vec3<f32>(0.22, 0.5, 1.0) * spike * (0.03 + 0.22 * schlick) * ao * (0.5 + bass) * nearFade;

        // Idea 5: where a beam sweeps across a hypha it leaves a bright band
        let ax = dipoleAxis(hitCell, spinAxis);
        let along = clamp(dot(qn, ax), -beamLen, beamLen);
        let off = qn - ax * along;
        let reach = abs(along) / beamLen;
        let band = (1.0 - reach) * smoothstep(0.08, 0.3, reach) * exp(-dot(off, off) * 18.0);
        col += vec3<f32>(0.4, 0.85, 1.0) * band * spore_glow * (0.35 + 0.5 * spike + bass * 0.3) * (0.35 + diff);

        // ── Idea (2026-11-30): septal plates. A hypha is divided by cross-walls
        // with an open pore. Same twist map() uses, so the plates sit on the tubes.
        let sepAngle = length(p.xy) * twist_str * 0.1 + time * 0.2;
        let sepCs = cos(sepAngle);
        let sepSn = sin(sepAngle);
        let qt = vec3<f32>(qn.x * sepCs - qn.y * sepSn, qn.x * sepSn + qn.y * sepCs, qn.z);
        let wallX = exp(-abs(fract(abs(qt.x) * 2.15) - 0.5) * 24.0);
        let wallY = exp(-abs(fract(abs(qt.y) * 2.15) - 0.5) * 24.0);
        let wallZ = exp(-abs(fract(abs(qt.z) * 2.15) - 0.5) * 24.0);
        let radX = length(qt.yz);
        let radY = length(qt.xz);
        let radZ = length(qt.xy);
        let plate = max(
            wallX * exp(-radX * 7.5) * (1.0 - exp(-radX * radX * 420.0)),
            max(wallY * exp(-radY * 7.5) * (1.0 - exp(-radY * radY * 420.0)),
                wallZ * exp(-radZ * 7.5) * (1.0 - exp(-radZ * radZ * 420.0))));
        let pore = max(wallX * exp(-radX * radX * 420.0),
                       max(wallY * exp(-radY * radY * 420.0), wallZ * exp(-radZ * radZ * 420.0)));
        col = col * (1.0 - plate * 0.62);
        col = col + vec3<f32>(0.35, 0.85, 0.55) * pore * (0.12 + 0.45 * spike) * nearFade;
    }

    // Subspace fog (dark abyssal purple/blue)
    // ── Idea 2 (§12.2F Rayleigh): extinction ∝ λ⁻⁴ per channel (R:G:B ≈ 0.46:0.8:1.35 relative
    // to green at 650/550/450 nm). Blue scatters out of the view ray first, so far tubes and
    // spores redden and the scattered blue becomes the haze. Fog slider keeps its role.
    let fogColor = vec3<f32>(0.02, 0.0, 0.05);
    let tau = dO * 0.05 * fog_dens * vec3<f32>(0.62, 1.0, 1.55);
    let trans = exp(-tau);
    col = col * trans + fogColor * (1.0 - trans) + vec3<f32>(0.05, 0.09, 0.30) * (1.0 - trans.b) * 0.35;

    // Volumetric Spore Bloom
    let minSpike = actionPotential(minDelay, time);
    let bloomCol = vec3<f32>(0.0, 1.0, 0.5); // Toxic green
    let bloom = exp(-max(min_dist_to_spore, 0.0) * 9.0) * spore_glow * (0.1 + bass * 0.35)
              * (0.15 + 1.2 * minSpike) * nearFade;
    col += bloomCol * bloom * 0.35;
    col += vec3<f32>(0.45, 1.0, 0.72) * pulseAccum * spore_glow * (0.8 + 1.2 * minSpike);
    // ── Idea (2026-11-30): spore-fall columns under each node. Spore Glow scales them.
    col += vec3<f32>(0.42, 0.62, 0.32) * fallAccum * spore_glow * 0.28 * (0.45 + bass * 0.35);

    // ── Idea 5: beam shafts in the void, hidden behind whatever the ray hit, dimmed by the fog
    let beamFog = exp(-beamT * 0.05 * fog_dens);
    let beam = beamBest * beamFog * spore_glow
             * (0.22 + bass * 0.3 + 0.55 * actionPotential(beamDelay, time));
    col += vec3<f32>(0.34, 0.74, 1.0) * beam;

    // ── Idea 10: Spitzenkörper. The growing apex of a hypha is packed with vesicles and lights the
    // tip; each root-fan apex glows pale gold and swells as its tip "extends" (own phase per cell).
    let tipPhase = fract(sin(dot(tipCell, vec3<f32>(12.9898, 78.233, 37.719))) * 43758.5453);
    let extend = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(time * 1.4 + tipPhase * 6.2831853), 3.0);
    let tipGlow = exp(-max(minTip, 0.0) * 11.0) * spore_glow * extend * nearFade * (0.8 + bass * 0.4);
    col += vec3<f32>(1.0, 0.78, 0.42) * tipGlow * 0.32;

    let hit = dO < MAX_DIST;
    col = acesToneMap(col * 1.15);

    // ── Idea 9: pulsar sweep phosphor (THE READ). A pulsar is a lighthouse: the swept beam is seen as a
    // pulse, and like a radar sweep on a long-persistence phosphor the swept cyan/green light lingers
    // after the beam has moved on. C = last frame's display picture (exact load, display space). Only
    // bright, cyan/green-dominant light is held (the violet obsidian never qualifies), with a per-channel
    // lag (§12.9 I): red fades first, so the trail cools toward blue. max() never darkens this frame;
    // gain < 1 so it cannot run away; zero C = no-op; a still pixel holds nothing new (prev ≈ col).
    let prev = textureLoad(dataTextureC, coords, 0);
    let prevL = dot(prev.rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
    let hot = smoothstep(0.22, 0.5, prevL);
    let cyan = smoothstep(0.08, 0.25, max(prev.g, prev.b) - prev.r);
    let held = clamp(prev.rgb, vec3<f32>(0.0), vec3<f32>(1.0)) * vec3<f32>(0.72, 0.9, 0.93) * (hot * cyan);
    col = max(col, held);
    let heldL = dot(held, vec3<f32>(0.2126, 0.7152, 0.0722));

    let alpha = clamp(max(select(0.04, 0.7, hit) + bloom * 0.2 + pulseAccum * spore_glow * 0.15 + beam * 0.5 + fallAccum * spore_glow * 0.08 + tipGlow * 0.1, heldL), 0.0, 1.0);
    let depthOut = select(0.0, clamp(1.0 - depth / MAX_DIST, 0.0, 1.0), hit);
    let outColor = vec4<f32>(col, alpha);
    textureStore(writeTexture, coords, outColor);
    textureStore(writeDepthTexture, coords, vec4<f32>(depthOut, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coords, outColor);
}
