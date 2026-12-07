// ═══════════════════════════════════════════════════════════════════
//  Biomechanical Neural Mycelium
//  Category: generative
//  Features: mouse-driven, audio-reactive, depth-aware, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-10-10, 2026-11-19, 2026-11-28, 2026-11-30, 2026-12-06
//  Ideas: action-potential packets (hash-gated pulses run along each fiber into the glow); hyphal jitter (per-strand wandering offsets turn the grid into an organic web); cursor synapse firing (nodes near the pointer swell and fire); anastomosis bridges (hash-gated diagonal fusion hyphae join neighbouring nodes); septal cross-walls (chitin septa ring each strand, packets light them); apical tip growth (each bridge regrows tip-to-tip: glowing swollen Spitzenkorper apices leave both nodes, meet at the midpoint as a fusion bulb, then dissolve back); cytoplasmic streaming (organelles and vesicles flow inside the hyphal walls, direction hashed per strand, packets brighten them); calcium relay wave (a colony-wide Ca2+ front fires the lattice node by node, cyan-white cooling to violet); bio-metal ferrule collars (ridged steel couplings with copper seats where each hypha plugs into a node); refractory afterdischarge (bright pulses persist briefly from C while refractory, comet tails along the flight); spore drift (world-fixed parallax planes of glowing spores in the tunnel)
//  A packing: ACES display RGBA, a = coverage (fogged hit) + glow; C read in display space (Idea 10)
//  Rescue 2026-11-28: the pointer pull and synapse point were mirrored vertically in the app (generative present shows storage row 0 at the bottom)
// ═══════════════════════════════════════════════════════════════════
//  A flight down a twisting lattice of bio-metallic nodes and fibers.
//  Network Density packs the lattice tighter, Pulse Speed drives the
//  travelling packets and glow pulse, Glow Intensity scales the emission,
//  Mycelium Color shifts acid-green toward electric-blue.
#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const FAR: f32 = 20.0;
const MAX_STEPS: i32 = 110;
const IDEA_4: f32 = 1.0;
const IDEA_5: f32 = 1.0;
const IDEA_6: f32 = 1.0;
const IDEA_7: f32 = 1.0;
const IDEA_8: f32 = 1.0;
const IDEA_9: f32 = 1.0;

fn rot2D(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

fn hash22(p: vec2<f32>) -> vec2<f32> {
    var p3 = fract(vec3<f32>(p.xyx) * vec3<f32>(0.1031, 0.1030, 0.0973));
    p3 = p3 + dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

fn hash31(p: vec3<f32>) -> f32 {
    var p3 = fract(p * 0.1031);
    p3 = p3 + dot(p3, p3.zyx + 31.32);
    return fract((p3.x + p3.y) * p3.z);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Network Density: higher = denser. Default 0.5 keeps HEAD's cell size 2.0.
fn cellScale() -> f32 {
    return 3.0 - u.zoom_params.x * 2.0;
}

// Camera line: the centre of a lattice cell, so it flies between fibers.
fn cameraAxis() -> vec2<f32> {
    return vec2<f32>(0.5, 0.5) * cellScale();
}

// Geometry clock is independent of Pulse Speed (HEAD froze the lattice at 0).
fn geoTime() -> f32 {
    return u.config.x * 0.5;
}

// The twist rotates around the camera axis, so the camera never leaves its cell.
fn twist(p: vec3<f32>) -> vec3<f32> {
    let c = cameraAxis();
    let rot = rot2D(geoTime() * 0.1 + p.z * 0.1);
    let xy = (p.xy - c) * rot + c;
    return vec3<f32>(xy, p.z);
}

// Idea 2: hyphal jitter — a strand wanders around its lattice axis along its own
// length, with phase/frequency hashed from the column it lives in.
fn hyphaOffset(column: vec2<f32>, along: f32, scale: f32) -> vec2<f32> {
    let h = hash22(column + 17.0);
    let f = 1.1 + h.x * 0.9;
    let amp = 0.12 * scale;
    return amp * vec2<f32>(sin(along * f + h.y * TAU), cos(along * f * 0.73 + h.x * TAU));
}

// Idea 1: action-potential packet on a strand. Gated per strand by hash.
fn packet(column: vec2<f32>, along: f32, scale: f32, ptime: f32) -> f32 {
    let h = hash22(column + 3.7);
    let gate = step(0.4, h.x);
    let ph = fract(along / (scale * 2.0) - ptime * (0.6 + h.y * 0.8) + h.y);
    let head = 1.0 - smoothstep(0.0, 0.05, abs(ph - 0.5));
    let tail = (1.0 - smoothstep(0.0, 0.18, 0.5 - ph)) * step(ph, 0.5) * 0.35;
    return gate * max(head, tail);
}

// Held pointer pulls the lattice toward it (HEAD behaviour, re-centred). Shared by the march and
// the hit shading so both address the same cell.
fn pulled(p: vec3<f32>) -> vec3<f32> {
    if (u.zoom_config.w <= 0.5) { return p; }
    // Rescue: storage row 0 is the screen bottom, so top-down mouse y maps to +world y directly.
    let mouse_pos = vec2<f32>(u.zoom_config.y - 0.5, u.zoom_config.z - 0.5) * 5.0 + cameraAxis();
    let pull = exp(-length(p.xy - mouse_pos) * 3.0);
    return vec3<f32>(p.xy - (mouse_pos - cameraAxis()) * pull, p.z);
}

// ── Idea 8: calcium relay wave ──
// A colony-wide Ca2+ front: a soma ahead of the camera ignites, then every node fires its neighbours,
// one lattice hop at a time (arrival = Manhattan hop distance + a per-cell synaptic delay). Each cell
// flashes and decays; the signal creeps from the soma out along its own strand stubs.
// Returns (brightness, youth), both 0..1. Runs once per hit pixel. The wave clock follows Pulse Speed (0 freezes it).
fn calciumWave(cell: vec3<f32>, rNode: f32, scale: f32) -> vec2<f32> {
    let rate = max(u.zoom_params.y * 2.0, 0.05);
    let clock = u.config.x * rate + 1.3;
    let period = 4.0;
    var lit = 0.0;
    var youth = 0.0;
    // this wave and the tail of the one before it
    for (var k = 0; k < 2; k++) {
        let wave = floor(clock / period) - f32(k);
        let born = wave * period;
        let h = hash22(vec2<f32>(wave * 7.13, 2.9));
        // born where the camera will be looking: a few units ahead at the moment of birth
        let camZ = -3.0 + 0.5 * (born - 1.3) / rate; // fixed for the life of the wave
        let origin = vec3<f32>(floor(h.x * 4.0) - 1.0, floor(h.y * 4.0) - 1.0, floor((camZ + 5.0) / scale));
        let dc = abs(cell - origin);
        let hops = dc.x + dc.y + dc.z + hash31(cell + wave * 3.7) * 0.7 + rNode * 0.9;
        let age = clock - born - hops / 3.2;
        if (age > 0.0) {
            let v = smoothstep(0.0, 0.1, age) * exp(-age * 1.7) * exp(-hops * 0.07);
            if (v > lit) {
                lit = v;
                youth = exp(-age * 4.0);
            }
        }
    }
    return vec2<f32>(lit * (1.0 - smoothstep(0.22, 0.49, rNode)) * smoothstep(0.0, 0.15, u.zoom_params.y), youth);
}

struct Scene {
    d: f32,
    packetE: f32,
    fireE: f32,
    along: f32,    // Idea 5: coordinate along the nearest strand
    apexE: f32,    // Idea 6: Spitzenkorper weight (march glow + hit colour)
    column: vec2<f32>, // Idea 7: lattice column of the nearest strand
    axisId: f32,   // Idea 7: lattice axis of that strand (0 = z, 1 = y, 2 = x)
};

fn mapScene(p: vec3<f32>, mouseQ: vec3<f32>, synapseGain: f32) -> Scene {
    let pp = pulled(p);
    let gt = geoTime();
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    let scale = cellScale();

    let q = twist(pp);

    // Domain repetition
    let cell = floor(q / scale + 0.5);
    let qRep = q - cell * scale;

    // Idea 3: cursor synapse firing — proximity of this node to the pointer.
    let toMouse = length(cell * scale - mouseQ);
    let proxLin = clamp(1.0 - toMouse / (1.3 * scale), 0.0, 1.0);
    let prox = proxLin * proxLin * synapseGain;
    let nodeHash = hash31(cell + 11.0);
    let fire = prox * (0.55 + 0.45 * sin(u.config.x * (7.0 + nodeHash * 5.0) + nodeHash * TAU));

    let nodeR = 0.1 + bass * 0.05 + prox * 0.14;
    let qq = dot(qRep, qRep);
    let dNode = sqrt(qq) - nodeR; // Spheres at nodes

    // Fibers with hyphal jitter (Idea 2). Columns are keyed on the two
    // cross-axis cells so each strand stays continuous along its own axis.
    let offZ = hyphaOffset(cell.xy, q.z, scale);
    let offY = hyphaOffset(cell.xz + 41.0, q.y, scale);
    let offX = hyphaOffset(cell.yz + 83.0, q.x, scale);
    let fz = length(qRep.xy - offZ) - 0.02; // Z-axis fibers
    let fy = length(qRep.xz - offY) - 0.02; // Y-axis fibers
    let fx = length(qRep.yz - offX) - 0.02; // X-axis fibers
    var dFiber = min(fz, min(fy, fx));

    // ── Idea 4: anastomosis bridges (native) ──
    // Hyphae fuse: a hash-gated diagonal strand joins node c to node c+(1,-1,0)
    // (rotated per pair onto the xz / yz diagonals too). Half of each bridge
    // lives in either cell, gated by the same pair hash so it is continuous.
    // cheap pair hash (one dot + sin each) instead of two hash31 calls
    let hk = vec3<f32>(12.9898, 78.233, 37.719);
    let hp = fract(sin(dot(cell, hk)) * 43758.5453);
    let hm = fract(sin(dot(cell - vec3<f32>(1.0, -1.0, 0.0), hk)) * 43758.5453);
    let dg = normalize(vec3<f32>(1.0, -1.0, 0.0)); // anti-diagonal: the camera rides the (+,+) cell corner line, keep bridges off it
    let sAl = dot(qRep, dg);
    let spanD = scale * 1.41421356;
    // ── Idea 6: apical tip growth ──
    // Anastomosis happens tip-to-tip: each gated pair runs its own cycle (phase
    // from the pair hash, so both cells agree). A hypha leaves each node, the two
    // swollen apices meet at the midpoint near ph = 0.28, linger as a fusion bulb,
    // then the bridge holds and autolyses back. `.x` = the pair leaving this node,
    // `.y` = the pair arriving.
    // Straight-line windows only — this runs on every map() call.
    let ph = fract(vec2<f32>(u.config.x * 0.12) + vec2<f32>(hp, hm) * 113.17);
    let grown = min((vec2<f32>(0.5) - abs(ph - vec2<f32>(0.5))) * 3.6, vec2<f32>(1.0));
    let reach = max(grown, vec2<f32>(1.0 - IDEA_6)) * (spanD * 0.5); // apex distance from the node
    // apex window: alive while extending and just after fusion, gone by ph 0.36
    let apex = clamp((vec2<f32>(0.36) - ph) * 14.0, vec2<f32>(0.0), vec2<f32>(1.0));
    let sp = clamp(sAl, 0.0, reach.x);
    let sm = clamp(sAl, -reach.y, 0.0);
    // proximity to the apex along the bridge swells it (Spitzenkorper)
    let nearTip = max(vec2<f32>(1.0) - vec2<f32>(reach.x - sp, reach.y + sm) * 4.0, vec2<f32>(0.0));
    // apices that crowd the lens swell less, so a near tip stays a bead, not a blob
    let lensSize = clamp((p.z + 3.0 - u.config.x * 0.5) * 0.3, 0.3, 1.0);
    let swell = apex * nearTip * IDEA_6;
    let bp = length(qRep - dg * sp) - 0.03 - 0.05 * lensSize * swell.x + select(1e3, 0.0, hp > 0.7);
    let bm = length(qRep - dg * sm) - 0.03 - 0.05 * lensSize * swell.y + select(1e3, 0.0, hm > 0.7);
    let dBridge = min(bp, bm);
    dFiber = min(dFiber, mix(1e3, dBridge, IDEA_4));

    var d = smin(dNode, dFiber, 0.2);

    // Noise distortion
    d += sin(q.x * 5.0 + gt) * cos(q.y * 4.0 - gt) * 0.05;

    // Idea 1: packets on whichever strand is nearest, mids push them brighter.
    let ptime = u.config.x * u.zoom_params.y * 1.5;
    // Pick the nearest strand first, evaluate one packet (was up to three).
    var col2 = cell.xy;
    var fd = fz;
    var al = q.z;
    var axisId = 0.0;
    if (fy < fd) { col2 = cell.xz + 41.0; fd = fy; al = q.y; axisId = 1.0; }
    if (fx < fd) { col2 = cell.yz + 83.0; fd = fx; al = q.x; axisId = 2.0; }
    let pk = packet(col2, al, scale, ptime);
    let packetE = pk * exp(-max(fd, 0.0) * 10.0) * (1.0 + mids * 1.5);

    let nodeFall = exp(-max(dNode, 0.0) * 5.0);
    let fireE = fire * nodeFall;

    var s: Scene;
    s.d = d;
    s.packetE = packetE;
    s.fireE = fireE;
    s.along = al / scale;
    let onBridge = clamp(1.0 - dBridge * 5.0, 0.0, 1.0);
    s.apexE = max(swell.x, swell.y) * onBridge;
    s.column = col2;
    s.axisId = axisId;
    return s;
}

fn getNormal(p: vec3<f32>, mouseQ: vec3<f32>, g: f32) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    return normalize(vec3<f32>(
        mapScene(p + e.xyy, mouseQ, g).d - mapScene(p - e.xyy, mouseQ, g).d,
        mapScene(p + e.yxy, mouseQ, g).d - mapScene(p - e.yxy, mouseQ, g).d,
        mapScene(p + e.yyx, mouseQ, g).d - mapScene(p - e.yyx, mouseQ, g).d
    ) + vec3<f32>(1e-6));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let dims = vec2<f32>(u.config.zw);
    if (f32(id.x) >= dims.x || f32(id.y) >= dims.y) {
        return;
    }

    var uv = ((vec2<f32>(id.xy) + 0.5) * 2.0 - dims) / min(dims.x, dims.y);
    uv.y = -uv.y; // storage rows run top-down; keep the pointer upright
    let time = u.config.x;
    let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);

    let axis = cameraAxis();
    let ro = vec3<f32>(axis.x, axis.y, -3.0 + time * 0.5);
    let rd = normalize(vec3<f32>(uv, 1.0));

    // Idea 3: the pointer as a point in the lattice ~3 units ahead of the camera.
    let mUv = vec2<f32>(u.zoom_config.y, u.zoom_config.z) * 2.0 - 1.0;
    let mAsp = vec2<f32>(dims.x / min(dims.x, dims.y), dims.y / min(dims.x, dims.y));
    // Rescue: +mUv.y — the ray fan's -y is the screen top in the generative present.
    let mDir = normalize(vec3<f32>(mUv.x * mAsp.x, mUv.y * mAsp.y, 1.0));
    let mouseQ = twist(ro + mDir * 3.0);
    let synapseGain = select(0.35, 1.0, u.zoom_config.w > 0.5);

    var t: f32 = 0.0;
    var d: f32 = 0.0;
    var glow: f32 = 0.0;
    var packetGlow: f32 = 0.0;
    var fireGlow: f32 = 0.0;
    var steps: i32 = MAX_STEPS;
    var hit: bool = false;
    var apexGlow: f32 = 0.0; // Idea 6: growing tips and fusion flashes

    let glowIntens = u.zoom_params.z;
    let pulseSpeed = u.zoom_params.y;

    for (var i: i32 = 0; i < MAX_STEPS; i++) {
        let p = ro + rd * t;
        let s = mapScene(p, mouseQ, synapseGain);
        d = s.d;

        let localTime = time * pulseSpeed * 5.0;
        let glowPulse = sin(localTime + length(p) * 2.0) * 0.5 + 0.5;

        // Accumulate glow based on distance to nearest fiber
        let near = 0.01 / (d * d + 0.01);
        glow += near * glowPulse * glowIntens;
        packetGlow += s.packetE * near * 0.6;
        fireGlow += s.fireE * near * 0.5;
        apexGlow += s.apexE * near;

        if (d < 0.001) {
            steps = i;
            hit = true;
            break;
        }
        if (t > FAR) {
            steps = i;
            break;
        }
        t += d * 0.7; // Raymarching step (jittered strands need a little slack)
    }

    var col = vec3<f32>(0.0);
    let colorShift = u.zoom_params.w;

    // Base colors based on color shift (Acid-green to electric-blue)
    let c1 = vec3<f32>(0.2 + colorShift * 0.3, 1.0 - colorShift * 0.5, 0.2 + colorShift * 0.8);
    let c2 = vec3<f32>(0.1, 0.4 + colorShift * 0.4, 0.8 - colorShift * 0.2);

    if (hit) {
        let p = ro + rd * t;
        let n = getNormal(p, mouseQ, synapseGain);
        // surface attributes: one more map() at the hit instead of carrying them through the march
        let hs = mapScene(p, mouseQ, synapseGain);
        let l = normalize(vec3<f32>(1.0, 1.0, -1.0)); // Light dir
        let v = normalize(ro - p); // View dir
        let refl = reflect(-l, n);

        let diff = max(dot(n, l), 0.0);
        let spec = pow(max(dot(v, refl), 0.0), 32.0); // High specularity for bio-metallic look

        // Fake ambient occlusion based on step count
        let ao = 1.0 - f32(steps) / f32(MAX_STEPS);

        col = mix(c2, c1, diff) * ao + vec3<f32>(spec);

        // ── Idea 5: septal cross-walls (native) ──
        // Chitin septa partition each hypha every quarter cell: a dark wall
        // with a bright pore rim; a passing packet floods the septum white.
        let sw = abs(fract(hs.along * 4.0) - 0.5);
        let wall = 1.0 - smoothstep(0.03, 0.08, sw);
        let rim = smoothstep(0.03, 0.06, sw) * (1.0 - smoothstep(0.06, 0.12, sw));
        let septum = col * (1.0 - wall * 0.75) + c1 * rim * (0.6 + hs.packetE * 2.0) * ao;
        col = mix(col, septum, IDEA_5);

        // ── Idea 7: cytoplasmic streaming (native) ──
        // Vesicles (bright) and organelles (dark) drift inside the translucent
        // wall along the strand's own axis, each strand with its own direction
        // and speed; a passing packet lights them. Fades before going sub-pixel.
        let strandH = fract(sin(dot(hs.column, vec2<f32>(41.7, 289.3))) * 43758.5453);
        let flowDir = select(-1.0, 1.0, strandH > 0.5);
        let drift = flowDir * time * (0.25 + 0.4 * fract(strandH * 7.7));
        let hitAxis = vec3<f32>(step(1.5, hs.axisId), step(0.5, hs.axisId) * step(hs.axisId, 1.5), step(hs.axisId, 0.5));
        let gp = (twist(p) - hitAxis * drift) * 11.0;
        let gc = floor(gp);
        let gh = hash31(gc);
        let jitter = (fract(vec3<f32>(gh * 13.1, gh * 31.7, gh * 57.3)) - 0.5) * 0.35;
        // grains are stretched along the flow
        let gl = (gp - gc - 0.5 - jitter) * (vec3<f32>(1.0) - hitAxis * 0.45);
        let grain = 1.0 - smoothstep(0.22, 0.42, length(gl));
        let vesicle = grain * step(0.62, gh);
        let organelle = grain * step(gh, 0.3);
        let streamFade = exp(-t * 0.22) * IDEA_7;
        col = col * (1.0 - organelle * 0.65 * streamFade)
            + (c1 * 0.45 + vec3<f32>(0.3, 0.26, 0.06)) * vesicle * streamFade * (0.7 + hs.packetE * 1.5) * (0.35 + ao) * smoothstep(0.0, 2.5, t);

        // lattice address of the shaded point (Ideas 8 and 9)
        let scale = cellScale();
        let hq = twist(pulled(p));
        let hCell = floor(hq / scale + 0.5);
        let hRep = hq - hCell * scale;

        // ── Idea 9: bio-metal ferrule collars (native) ──
        // Where a hypha plugs into a node it passes through a machined coupling: two ridged steel
        // rings with copper seats and a dark gap, so the fibres read as wired hardware.
        var along = hRep.z;
        var cross2 = hRep.xy;
        if (hs.axisId > 1.5) { along = hRep.x; cross2 = hRep.yz; }
        else if (hs.axisId > 0.5) { along = hRep.y; cross2 = hRep.xz; }
        let offStrand = length(cross2 - hyphaOffset(hs.column, hs.along * scale, scale));
        let cu = (abs(along) - (0.1 + 0.105 * scale)) / (0.075 * scale); // -1..1 across the coupling
        let onCollar = (1.0 - smoothstep(0.85, 1.0, abs(cu))) * (1.0 - smoothstep(0.09, 0.15, offStrand))
            * (1.0 - clamp(hs.apexE * 2.0, 0.0, 1.0));
        let ringBody = smoothstep(0.12, 0.28, abs(cu));          // dark gap in the middle
        // three machined ridges per ring, flattened once they would go sub-pixel
        let ridge = mix(0.5, 0.5 + 0.38 * cos(cu * 15.708), clamp((6.0 - t) * 0.33, 0.0, 1.0));
        let seat = smoothstep(0.62, 0.78, abs(cu));               // copper seat at each outer edge
        let glint = pow(max(dot(v, refl), 0.0), 10.0);
        let steel = vec3<f32>(0.62, 0.70, 0.84) * (0.16 + 0.55 * diff + 0.45 * ridge * ridge)
            + vec3<f32>(0.9, 0.95, 1.0) * glint * (0.5 + ridge);
        let copper = vec3<f32>(1.05, 0.5, 0.22) * (0.3 + 0.7 * diff + 0.6 * glint);
        let metalCol = mix(steel, copper, seat) * mix(0.3, 1.0, ringBody) * (0.45 + 0.55 * ao);
        col = mix(col, metalCol, onCollar * IDEA_9);

        // ── Idea 8 (cont.): the flash fills soma and stubs; a saturating blend, never additive ──
        // White-cyan at the firing front, cooling to violet as the cell recovers.
        let ca = calciumWave(hCell, length(hRep) / scale, scale);
        let caCol = mix(vec3<f32>(0.5 + colorShift * 0.2, 0.1, 1.15), vec3<f32>(0.35, 1.35, 1.55), ca.y)
            * (0.25 + 0.75 * diff + 0.3 * ca.y) * (0.9 + bass * 0.5)
            + vec3<f32>(spec * 0.6);
        col = mix(col, caCol, clamp(ca.x * 1.5, 0.0, 0.86) * IDEA_8);

        // ── Idea 6: the Spitzenkorper itself is an amber vesicle cluster (shaded, so a
        // near apex keeps its form)
        let tipCore = clamp(hs.apexE, 0.0, 1.0);
        let amberBody = vec3<f32>(1.15, 0.58, 0.06) * (0.55 + 0.45 * diff) * (0.65 + 0.35 * ao);
        col = mix(col, amberBody, tipCore * 0.92 * mix(0.55, 1.0, smoothstep(0.5, 3.5, t)) * IDEA_6);
    }

    // Add emissive glow
    col += c1 * glow * 0.02;
    // Idea 1: packets burn hotter than the fiber glow (white-shifted c1), treble sparkles them
    let packetCol = mix(c1, vec3<f32>(1.0, 0.95, 0.85), 0.55);
    col += packetCol * packetGlow * 0.02 * (0.5 + glowIntens) * (1.0 + treble * 0.8);
    // Idea 3: synapse discharge — complementary magenta-white flare on fired nodes
    let fireCol = vec3<f32>(1.0, 0.45 + colorShift * 0.3, 0.9);
    col += fireCol * fireGlow * 0.03 * (0.5 + glowIntens) * (1.0 + bass);
    // Idea 6: growing apices and fresh fusion points glow amber. A saturating blend toward
    // amber (never additive), eased off near the lens, so it cannot clip to white.
    let apexHalo = (1.0 - exp(-apexGlow * 0.4 * (0.5 + glowIntens) * (1.0 + bass * 0.5)))
                 * mix(0.35, 0.9, smoothstep(0.8, 4.5, t));
    col = mix(col, vec3<f32>(1.25, 0.66, 0.08), apexHalo);

    // ── Idea 11: spore drift. The colony fruits: spores hang on three
    // world-fixed depth planes ahead of the camera (so they stream past with the
    // flight in parallax), each a soft dot in a hashed cell, hidden behind any
    // hit strand, fogged with depth; treble makes them twinkle.
    var spores = 0.0;
    let planeGap = 0.9;
    let plane0 = floor(ro.z / planeGap) + 1.0;
    for (var k = 0; k < 3; k++) {
        let zp = (plane0 + f32(k)) * planeGap;
        let tp = (zp - ro.z) / rd.z;
        let sp2 = (ro.xy + rd.xy * tp) * 2.2 + vec2<f32>(plane0 + f32(k)) * 7.31;
        let sc = floor(sp2);
        let sh = hash22(sc + 5.3);
        let sOff = fract(sp2) - 0.25 - sh * 0.5 - 0.05 * vec2<f32>(sin(time * 0.7 + sh.x * TAU), cos(time * 0.6 + sh.y * TAU));
        let dot0 = exp(-dot(sOff, sOff) * 260.0 / max(tp, 0.4));
        let visible = select(1.0, step(tp, t), hit) * step(0.6, sh.x) * smoothstep(0.25, 0.7, tp) * exp(-tp * 0.25);
        spores += dot0 * visible * (0.7 + 0.5 * sin(time * (3.0 + sh.y * 4.0) + sh.x * 40.0) * treble);
    }
    col += mix(c1, vec3<f32>(1.0, 0.95, 0.75), 0.6) * spores * (1.2 + 2.0 * glowIntens);

    // Fog for intense scale
    let fog = exp(-t * 0.1);
    col = mix(vec3<f32>(0.02, 0.02, 0.05), col, fog);

    var display = acesToneMap(max(col, vec3<f32>(0.0)));
    // ── Idea 10: refractory afterdischarge. A neuron that just fired stays
    // faintly lit while refractory: only last frame's BRIGHT emissive pixels
    // (packets, Ca2+ flash, synapse flare, amber apices) persist from C, read in
    // display space (no HDR feedback). With the forward flight that draws short
    // comet tails on pulses; the dim lattice never smears. Gain 0.8 < 1; zero C
    // is a no-op; a foreign picture in C fades in ~20 frames.
    let prevC = clamp(textureLoad(dataTextureC, vec2<i32>(id.xy), 0).rgb, vec3<f32>(0.0), vec3<f32>(1.0));
    let prevLum = dot(prevC, vec3<f32>(0.299, 0.587, 0.114));
    display = max(display, prevC * (0.8 * smoothstep(0.45, 0.75, prevLum)));
    let glowLum = dot(display, vec3<f32>(0.299, 0.587, 0.114));
    let alpha = clamp(select(0.0, fog, hit) + glowLum * 0.6, 0.0, 1.0);
    let depth = select(0.0, clamp(1.0 - t / FAR, 0.0, 1.0), hit);

    textureStore(writeTexture, id.xy, vec4<f32>(display, alpha));
    textureStore(writeDepthTexture, id.xy, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, id.xy, vec4<f32>(display, alpha));
}
