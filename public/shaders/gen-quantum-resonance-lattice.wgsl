// ═══════════════════════════════════════════════════════════════════
//  Quantum Resonance Lattice
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-10, 2026-11-08, 2026-11-29, 2026-12-07
//  Ideas: resonant band-splitting halos around octahedral nodes; nodal-plane standing-wave sheets; probability wave interference; Planck-scale lattice dislocation; node probability cloud (step-weighted distance-field glow, closest-approach tint); lattice phonon (simple-cubic dispersion ω²=4ω₀²Σsin²(κ/2) breathing the node radii); face eigenstates (Lamé equilateral-triangle modes, two-level quantum beats); persistent edge currents circulating the three square loops of each node; spontaneous-emission flashes (nodes now and then decay radiatively); radiative-decay afterglow (C read, looming-reprojected, per-channel lag)
//  A packing: ACES display RGBA in A; C read back as display colour (radiative-decay afterglow)
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

// Helper for 3D rotation
fn rot3D(axis: vec3<f32>, angle: f32) -> mat3x3<f32> {
    let s = sin(angle);
    let c = cos(angle);
    let oc = 1.0 - c;

    return mat3x3<f32>(
        oc * axis.x * axis.x + c,           oc * axis.x * axis.y - axis.z * s,  oc * axis.z * axis.x + axis.y * s,
        oc * axis.x * axis.y + axis.z * s,  oc * axis.y * axis.y + c,           oc * axis.y * axis.z - axis.x * s,
        oc * axis.z * axis.x - axis.y * s,  oc * axis.y * axis.z + axis.x * s,  oc * axis.z * axis.z + c
    );
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// SDF for Octahedron
fn sdOctahedron(p: vec3<f32>, s: f32) -> f32 {
    let p_abs = abs(p);
    return (p_abs.x + p_abs.y + p_abs.z - s) * 0.57735027;
}

// Idea 6: a phonon travelling through the lattice. The nodes are coupled
// resonators, and a plane lattice wave of phase advance κ (rad per cell) in a
// simple-cubic lattice obeys  ω² = 4ω₀² Σᵢ sin²(κᵢ/2)  — so the crest speed is
// set by that dispersion relation, not by an arbitrary constant. ω₀ = 2.4.
// κ = (1.15, 0.8, 1.6): Σ sin²(κᵢ/2) = 0.9621  →  ω = 2·2.4·√0.9621 = 4.708.
const PHONON_K: vec3<f32> = vec3<f32>(1.15, 0.8, 1.6);
const PHONON_OMEGA: f32 = 4.708;
fn phononAt(cell: vec3<f32>, T: f32) -> f32 {
    return cos(dot(PHONON_K, cell) - PHONON_OMEGA * T);
}

// Camera sits off the node column: flying exactly down the x=y=0 axis put it inside a node
// whenever z crossed a node centre (flat slab at ~1 in 18 times, e.g. t = 2.1 s and 6.3 s at defaults).
const CAM_XY: vec2<f32> = vec2<f32>(0.37, 0.29);
const PI: f32 = 3.14159265;

// Lattice index of the node that owns p. The wave slides whole (x,z) columns, so the y
// index is picked AFTER the shift — otherwise any shift past half a cell sliced the node away.
// Returns (cell, wave).
fn cellAt(p: vec3<f32>) -> vec4<f32> {
    let spacing = u.zoom_params.x * 2.5 + 0.5; // Node Spacing (0.5 to 3.0)
    let t = u.config.x * (u.zoom_params.z * 5.0); // Travel Speed
    let amp = u.zoom_params.y * 3.0; // Wave Amplitude
    let cx = floor(p.x / spacing + 0.5);
    let cz = floor(p.z / spacing + 0.5);
    let wave = sin(cx * 0.5 + t) * cos(cz * 0.5 + t) * amp;
    let cy = floor((p.y + wave) / spacing + 0.5);
    return vec4<f32>(cx, cy, cz, wave);
}

// Per-node tumble driven by Chaos Factor (applied as q * rot).
fn chaosRot(cell: vec3<f32>) -> mat3x3<f32> {
    let chaos = u.zoom_params.w;
    let t = u.config.x * (u.zoom_params.z * 5.0);
    let axis = normalize(vec3<f32>(sin(cell.x*1.2), cos(cell.y*0.8), sin(cell.z*1.5)));
    return rot3D(axis, t * chaos + cell.x * chaos * 5.0);
}

// The node that owns point p: its local (displaced, rotated) coordinate, lattice index and size.
struct NodeFrame { q: vec3<f32>, cell: vec3<f32>, size: f32 }

fn nodeFrame(p: vec3<f32>, audioReactive: f32) -> NodeFrame {
    // Domain repetition
    let spacing = u.zoom_params.x * 2.5 + 0.5; // Node Spacing (0.5 to 3.0)
    let t = u.config.x * (u.zoom_params.z * 5.0); // Travel Speed

    // Mouse distortion (Gravity well): space is drawn toward a point under the
    // cursor, 15 units ahead. Applied before the cell is chosen so no node is cut.
    var w = p;
    if (u.zoom_config.w > 0.0) {
        let res = u.config.zw;
        // Generative present shows storage row 0 at the screen bottom: screen-up is +y.
        let well = vec3<f32>(CAM_XY.x + (u.zoom_config.y - 0.5) * (res.x / res.y) * 15.0,
                             CAM_XY.y + (0.5 - u.zoom_config.z) * 15.0,
                             u.config.x * u.zoom_params.z * 5.0 + 15.0);
        let toWell = well - p;
        let dist = length(toWell);
        // Eases to zero at the well itself so the warp never folds space over.
        let pull = exp(-dist * 0.35) * 9.0 * smoothstep(0.0, 4.5, dist);
        w -= toWell / max(dist, 1e-4) * pull;
    }

    // Wave disruption
    let owner = cellAt(w);
    let cell = owner.xyz;
    var q = vec3<f32>(w.x, w.y + owner.w, w.z) - cell * spacing;

    // Idea 6: the phonon breathes each node's radius (compression crest = larger node)
    let size = 0.5 + audioReactive * 0.5 + 0.12 * phononAt(cell, u.config.x);

    // Audio disruption, limited to the free room left inside the node's cell
    let room = max(spacing * 0.5 - size, 0.0);
    q.y += clamp(audioReactive * 2.0 * sin(cell.y * 1.5 - t), -room, room);

    // Idea 2: Planck-scale lattice dislocation
    let dislocation = step(0.9, fract(cell.y * 0.3 + t * 0.2)) * 0.15;
    q += vec3<f32>(dislocation, 0.0, -dislocation);

    // Chaos rotation
    if (u.zoom_params.w > 0.0) {
       q = q * chaosRot(cell);
    }

    return NodeFrame(q, cell, size);
}

// Map function returning distance and material id
fn map(p: vec3<f32>, audioReactive: f32) -> vec2<f32> {
    let node = nodeFrame(p, audioReactive);
    return vec2<f32>(sdOctahedron(node.q, node.size), 1.0);
}

// Lamé eigenfunction n of the equilateral triangle in barycentric coordinates
// (b.x + b.y + b.z = 1): it vanishes on all three edges, E ∝ n².
fn lameMode(b: vec3<f32>, n: f32) -> f32 {
    let s = sin(b * (2.0 * PI * n));
    return s.x + s.y + s.z;
}

// Idea 1: local mode splitting around each octahedral node adds halo bands that
// breathe at slightly different rates (like coupled resonators splitting lines).
// q and cell come from the node's own frame, so the bands stay wrapped round it.
fn resonanceHalo(q: vec3<f32>, cell: vec3<f32>, t: f32, bass: f32, mids: f32) -> f32 {
    let r = length(q);
    // x*x, not pow(x, 2.0): the base is negative for every r < 0.58 / 0.74 (undefined → NaN on strict GPUs)
    let xa = (r - 0.58) * 8.5;
    let xb = (r - 0.74) * 8.0;
    let bandA = exp(-xa * xa);
    let bandB = exp(-xb * xb);
    // audio pushes the phase by a bounded amount (a time×audio rate jumped about late on)
    let beat = 0.5 + 0.5 * sin(t * 3.0 + bass * 4.0 + dot(cell, vec3<f32>(1.1, 0.9, 1.3)));
    let split = 0.5 + 0.5 * sin(t * 3.35 + mids * 3.4 + dot(cell, vec3<f32>(1.7, 0.7, 1.5)));
    return (bandA * beat + bandB * split) * (0.25 + bass * 0.45);
}

// Idea 2: standing nodal sheets crossing the lattice volume.
fn nodalSheets(p: vec3<f32>, t: f32, amp: f32, treble: f32) -> f32 {
    let s = abs(sin(p.x * 1.3 + t * (0.8 + amp * 0.3)))
          * abs(sin(p.y * 1.1 - t * (0.7 + amp * 0.25)))
          * abs(sin(p.z * 1.25 + t * (0.9 + amp * 0.35)));
    let plane = smoothstep(0.97 - treble * 0.12, 1.0, s);
    return plane * (0.18 + treble * 0.3);
}

// Normal calculation
fn calcNormal(p: vec3<f32>, audioReactive: f32) -> vec3<f32> {
    let e = vec2<f32>(1.0, -1.0) * 0.5773 * 0.0005;
    return normalize( e.xyy*map( p + e.xyy, audioReactive ).x +
					  e.yyx*map( p + e.yyx, audioReactive ).x +
					  e.yxy*map( p + e.yxy, audioReactive ).x +
					  e.xxx*map( p + e.xxx, audioReactive ).x );
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res = u.config.zw;
    let coord = vec2<i32>(gid.xy);
    if (coord.x >= i32(res.x) || coord.y >= i32(res.y)) { return; }

    let uv = (vec2<f32>(coord) - 0.5 * res) / res.y;

    // Audio reactivity
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mid = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
    let spacing = u.zoom_params.x * 2.5 + 0.5;
    let amp = u.zoom_params.y * 3.0;

    // Ray setup
    // Moving camera
    let camSpeed = u.zoom_params.z * 5.0;
    let ro = vec3<f32>(CAM_XY, u.config.x * camSpeed);

    // Camera shake from bass
    let shake = vec3<f32>(sin(u.config.x*10.0), cos(u.config.x*12.0), 0.0) * bass * 0.1;

    let rd = normalize(vec3<f32>(uv, 1.0)); // simple forward looking

    // Chromatic dispersion parameters
    let dispersion = 0.02 * (u.zoom_params.w + bass); // chaos increases dispersion
    var col = vec3<f32>(0.0);
    var sheetGlow = 0.0;
    var depth = 100.0; // taken from the undispersed centre channel
    // Travel Speed 0 parks the camera inside a node, and flight passes through some.
    let camInside = map(ro + shake, bass).x < 0.01;

    // Render 3 channels slightly offset
    for(var c = 0; c < 3; c++) {
        var t = 0.0;
        var d = 0.0;
        var steps = 0;
        var hit = false;
        var p = vec3<f32>(0.0);
        var cloud = 0.0;
        var minD = 1e9;
        var pNear = vec3<f32>(0.0);

        let rd_off = normalize(rd + vec3<f32>(f32(c)*dispersion - dispersion, 0.0, 0.0));

        // If so, walk the ray out of that node instead of painting the screen flat.
        if (camInside) {
            for (var k = 0; k < 24; k++) {
                let dIn = map(ro + shake + rd_off * t, bass).x;
                if (dIn > 0.01) { break; }
                t += max(-dIn, 0.05);
            }
        }

        for (var i = 0; i < 100; i++) {
            p = ro + shake + rd_off * t;
            let res2 = map(p, bass);
            d = res2.x;
            sheetGlow += nodalSheets(p, u.config.x, amp, treble) * exp(-t * 0.03);
            // ── Idea 5: node probability cloud. `d` is thrown away by the hit test, so the
            // voids were black. Integrating exp(−k·d)·Δt (Δt = the step actually taken)
            // gives each node an uncertainty halo; pNear remembers the closest-approach point.
            let dPos = max(d, 0.0);
            let stepLen = dPos * 0.8;
            cloud += exp(-dPos * 5.0) * stepLen * exp(-t * 0.04);
            pNear = select(pNear, p, dPos < minD);
            minD = min(minD, dPos);
            if (d < 0.001) {
                hit = true;
                break;
            }
            if (t > 60.0) { break; }
            t += d * 0.8; // understep to avoid artifacts from space folding
            steps++;
        }

        var channelCol = 0.0;
        if (hit) {
            let node = nodeFrame(p, bass);
            let cell = node.cell;
            // Flat faces: the normal is the face's sign vector turned back out of the node
            // frame. Only the held well bends space enough to need finite differences.
            var n = sign(node.q) * 0.57735027;
            if (u.zoom_params.w > 0.0) { n = chaosRot(cell) * n; }
            if (u.zoom_config.w > 0.0) { n = calcNormal(p, bass); }
            let lightDir = normalize(vec3<f32>(1.0, 1.0, -0.5));
            let diff = max(dot(n, lightDir), 0.0);

            // Ambient based on position to give colorful lattice
            let ambientCol = vec3<f32>(
                sin(cell.x)*0.5+0.5,
                cos(cell.y)*0.5+0.5,
                sin(cell.z+u.config.x)*0.5+0.5
            );

            let ao = 1.0 - f32(steps) / 100.0;

            let finalL = diff * 0.8 + 0.2;

            // Subsurface scattering fake
            let sss = exp(-d * 5.0) * 0.5 * mid;
            let halo = resonanceHalo(node.q, cell, u.config.x, bass, mid);

            // Idea 1: Probability wave interference
            let probInterference = 0.5 + 0.5 * sin(dot(p, vec3<f32>(1.0, 2.0, 3.0)) * 5.0 - u.config.x * 10.0);

            // Idea 6: compression crests of the phonon wave shade brighter
            let crest = 0.5 + 0.5 * phononAt(cell, u.config.x);
            channelCol = (finalL * ambientCol[c] + sss + halo) * ao * (0.8 + 0.4 * probInterference) * (0.8 + 0.4 * crest);

            // Face and edge detail: |q|/|q|₁ are the barycentrics of the octahedron face.
            let aq = abs(node.q);
            let bary = aq / max(aq.x + aq.y + aq.z, 1e-4);
            let parity = abs(cell.x + cell.y + cell.z) % 2.0;
            let near = 1.0 - smoothstep(9.0, 24.0, t); // sub-pixel on far nodes

            // ── Idea 7: face eigenstates — a two-level superposition of the first two
            // triangle modes; |Ψ|² sloshes between lobes at the level spacing
            // ΔE ∝ 2² − 1², neighbouring nodes in opposite phase.
            let psiA = lameMode(bary, 1.0);
            let psiB = lameMode(bary, 2.0);
            let beatPhase = u.config.x * 2.1 + parity * PI + dot(cell, PHONON_K) * 0.35;
            let prob = (psiA * psiA + psiB * psiB + 2.0 * psiA * psiB * cos(beatPhase)) / 9.0;
            let faceNear = 1.0 - smoothstep(8.0, 19.0, t);
            channelCol *= mix(1.0, 0.45 + 1.25 * min(prob, 1.3), faceNear * 0.9);

            // ── Idea 8: persistent edge currents — the 12 edges are three square
            // loops (one coordinate zero); a charge packet runs round each, sense set
            // by node parity, phase locked to the node's phonon.
            let edgeD = min(bary.x, min(bary.y, bary.z));
            let isX = bary.x <= bary.y && bary.x <= bary.z;
            let isY = !isX && bary.y <= bary.z;
            let loopA = select(select(node.q.yx, node.q.xz, isY), node.q.zy, isX);
            let loopAng = atan2(loopA.x, loopA.y);
            let phononPhase = dot(PHONON_K, cell) - 0.5 * PHONON_OMEGA * u.config.x;
            let packet = pow(0.5 + 0.5 * cos(loopAng * (2.0 * parity - 1.0) * 2.0 + phononPhase * 2.0), 6.0);
            let wire = 1.0 - smoothstep(0.012, 0.045 + t * 0.002, edgeD);
            channelCol += wire * (0.06 + 0.95 * packet) * mix(ambientCol[c], 1.0, 0.45) * near;

            // ── Idea 9: spontaneous-emission flashes — an excited node now and then decays
            // radiatively: once per 5–9 s (hashed per node) its faces flare toward white-hot in
            // its own hue — fast rise (0.06 s), exponential decay (~0.45 s). One node at a time
            // (local), stateless; bass brightens the photon burst.
            let hN = fract(sin(dot(cell, vec3<f32>(12.9898, 78.233, 37.719))) * 43758.5453);
            let period = 5.0 + 4.0 * hN;
            let since = fract(u.config.x / period + hN * 7.31) * period;
            let flash = smoothstep(0.0, 0.06, since) * exp(-max(since - 0.06, 0.0) * 2.2);
            channelCol += flash * mix(ambientCol[c], 1.0, 0.6) * (0.9 + 0.8 * bass) * (1.0 - smoothstep(14.0, 30.0, t));

            // Distance fog
            channelCol = mix(channelCol, 0.0, smoothstep(20.0, 60.0, t));
        }
        if (c == 1 && hit) { depth = t; }

        // Idea 5: tint the cloud with the closest-approach node's own ambient colour
        let cellN = cellAt(pNear).xyz;
        let ambN = vec3<f32>(sin(cellN.x) * 0.5 + 0.5, cos(cellN.y) * 0.5 + 0.5, sin(cellN.z + u.config.x) * 0.5 + 0.5);
        // (gain trimmed with the unclipped nodes, which feed the cloud, so the voids stay dark)
        channelCol += cloud * ambN[c] * (0.19 + 0.24 * bass);

        if (c == 0) { col.x = channelCol; }
        if (c == 1) { col.y = channelCol; }
        if (c == 2) { col.z = channelCol; }
    }

    col += vec3<f32>(0.35, 0.75, 1.0) * sheetGlow * 0.015;

    col = acesToneMap(col * (1.05 + bass * 0.15));

    // ── Idea 10: radiative-decay afterglow (THE READ, §12.9 I per-channel lag) ──
    // Light a node emits does not stop at once. Last frame's picture (A = ACES display, so C is
    // display colour) is read where this hit point sat in last frame's camera: the camera only moved
    // +z by Travel Speed·5/60 (60 fps assumed), so uvPrev = rel.xy / (rel.z + dz) — clamped in-bounds.
    // It is held ×(0.86, 0.80, 0.70) per frame with max(): red (the lower-energy, longer-lived line)
    // lingers, blue decays first, so flashes and edge-current packets leave cooling tails as they loom
    // past. Only on hits, only bright history, and a lead gate drops history far brighter than this
    // frame (another effect left in C after a slot switch). Zero C adds nothing; gain < 1 → bounded.
    if (depth < 60.0) {
        let rel = rd * depth;
        let dz = camSpeed / 60.0;
        let uvPrev = rel.xy / max(rel.z + dz, 1e-3);
        let pc = clamp(vec2<i32>(floor(uvPrev * res.y + 0.5 * res)), vec2<i32>(0), vec2<i32>(res) - vec2<i32>(1));
        let prevC = textureLoad(dataTextureC, pc, 0).rgb;
        let lw = vec3<f32>(0.2126, 0.7152, 0.0722);
        let held = prevC * vec3<f32>(0.86, 0.80, 0.70);
        let bright = smoothstep(0.25, 0.5, dot(prevC, lw));
        let lead = dot(held - col, lw);
        col = max(col, mix(col, held, bright * (1.0 - smoothstep(0.25, 0.45, lead))));
    }
    let alpha = clamp(0.15 + dot(col, vec3<f32>(0.2126, 0.7152, 0.0722)) * 0.8 + sheetGlow * 0.01, 0.0, 0.98);

    // Output
    textureStore(writeTexture, coord, vec4<f32>(col, alpha));

    // Depth output (centre channel's hit)
    let depth01 = clamp(1.0 - depth / 60.0, 0.0, 1.0);
    textureStore(writeDepthTexture, coord, vec4<f32>(depth01, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coord, vec4<f32>(col, alpha));
}
