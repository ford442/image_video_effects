// ═══════════════════════════════════════════════════════════════════
//  Photonic Crystal-Brain
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-11-08, 2026-11-28, 2026-12-07
//  Ideas: Bragg-reflection structural color (lambda = 2 n d cos theta from lattice spacing); line-defect waveguide spikes (photon packets travelling along sparse firing rods); defect-cavity resonator blooms; synaptic junction avalanche flashes; myelin sheath + nodes of Ranvier (rods banded into sheathed internodes, packets jump saltatorily gap to gap); opal grain domains (polycrystalline Bragg mosaic: each grain's lattice constant jittered so play-of-colour changes across grain boundaries); refractory wake behind each packet; slow light piled at the stop-band edge; persistent-phosphor afterglow streaks (C read: light that leaves a spot re-emits in the phosphor's green-cyan line, reprojected along the flight); nodal regeneration flash (the node gap a saltatory packet lands on flashes during the leap)
//  A packing: ACES display RGBA in A; C read back as display colour (Idea 9 afterglow, display space)
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
// zoom_params: .x = Intensity, .y = Speed, .z = Scale, .w = Mouse Influence

fn applyGenerativePrimaryControls(color: vec4<f32>) -> vec4<f32> {
  let primaryIntensity = mix(0.55, 1.45, clamp(u.zoom_params.x, 0.0, 1.0));
  let speedPulse = 0.92 + 0.16 * (0.5 + 0.5 * sin(u.config.x * mix(0.25, 5.0, clamp(u.zoom_params.y, 0.0, 1.0))));
  let detailContrast = mix(0.75, 1.6, clamp(u.zoom_params.z, 0.0, 1.0));
  let mouseDistance = length(u.zoom_config.yz - vec2<f32>(0.5));
  let mouseInfluence = mix(0.95, 1.15, clamp(u.zoom_params.w * mouseDistance * 2.0, 0.0, 1.0));
  let controlled = pow(max(color.rgb * primaryIntensity * speedPulse * mouseInfluence, vec3<f32>(0.0)), vec3<f32>(1.0 / detailContrast));
  return vec4<f32>(controlled, color.a);
}

// --- Color Science: OkLab ---
fn srgb_to_linear(c: vec3<f32>) -> vec3<f32> {
    return pow(c, vec3<f32>(2.2));
}
fn linear_to_srgb(c: vec3<f32>) -> vec3<f32> {
    return pow(c, vec3<f32>(1.0 / 2.2));
}
fn linear_to_oklab(c: vec3<f32>) -> vec3<f32> {
    let lms = mat3x3<f32>(
        vec3<f32>(0.8189330101, 0.3618667424, -0.1288597137),
        vec3<f32>(0.0329845436, 0.9293118715, 0.0361456387),
        vec3<f32>(0.0482003018, 0.2643662691, 0.6338517070)
    ) * c;
    let lms_ = sign(lms) * pow(abs(lms), vec3<f32>(1.0/3.0));
    return mat3x3<f32>(
        vec3<f32>(0.2104542553, 1.9779984951, 0.0259040371),
        vec3<f32>(0.7936177850, -2.4285922050, 0.7827717662),
        vec3<f32>(-0.0040720468, 0.4505937099, -0.8086757660)
    ) * lms_;
}
fn oklab_to_linear(c: vec3<f32>) -> vec3<f32> {
    let lms_ = mat3x3<f32>(
        vec3<f32>(1.0, 1.0, 1.0),
        vec3<f32>(0.3963377774, -0.1055613458, -0.0894841775),
        vec3<f32>(0.2158037573, -0.0638541728, -1.2914855480)
    ) * c;
    let lms = lms_ * lms_ * lms_;
    return mat3x3<f32>(
        vec3<f32>(1.2270138510, -0.5577992887, 0.2812561490),
        vec3<f32>(-0.0405801784, 1.1122568696, -0.0716766787),
        vec3<f32>(-0.0763812845, -0.4214819784, 1.5861632204)
    ) * lms;
}
fn oklab_mix(a: vec3<f32>, b: vec3<f32>, t: f32) -> vec3<f32> {
    return oklab_to_linear(mix(linear_to_oklab(a), linear_to_oklab(b), t));
}

// --- Blackbody Color Temperature ---
fn blackbody(t: f32) -> vec3<f32> {
    var col = vec3<f32>(1.0);
    col.y = 0.3900815787690196 * log(t) - 0.6318414437886275;
    col.z = 0.5432067891101961 * log(t) - 1.1964741063266880;
    col = clamp(col, vec3<f32>(0.0), vec3<f32>(1.0));
    return col;
}

// --- Cosine Palette (Inigo Quilez) ---
fn cosinePalette(t: f32, a: vec3<f32>, b: vec3<f32>, c: vec3<f32>, d: vec3<f32>) -> vec3<f32> {
    return a + b * cos(6.28318 * (c * t + d));
}

// --- HDR Tone Mapping (ACES-inspired) ---
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = vec3<f32>(2.51);
    let b = vec3<f32>(0.03);
    let c = vec3<f32>(2.43);
    let d = vec3<f32>(0.59);
    let e = vec3<f32>(0.14);
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn rotate2D(angle: f32) -> mat2x2<f32> {
    let c = cos(angle); let s = sin(angle);
    return mat2x2<f32>(c, -s, s, c);
}
fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * (1.0 / 4.0);
}
fn hash3(p: vec3<f32>) -> vec3<f32> {
    var q = fract(p * vec3<f32>(0.1031, 0.1030, 0.0973));
    q += vec3<f32>(dot(q, q.yxz + vec3<f32>(33.33)));
    return fract((q.xxy + q.yxx) * q.zyx);
}
fn crystalSpacing() -> f32 {
    return 4.0 / max(u.zoom_params.x, 0.05);
}
// Lattice-space warp shared by the SDF and the waveguide spikes.
fn crystalWarp(p_in: vec3<f32>) -> vec3<f32> {
    var p = p_in;
    // Mouse Y-flip: screen-top (zoom_config.z=0) = +Y/up
    let mx = (u.zoom_config.y * 2.0 - 1.0) * 5.0;
    let my = (u.zoom_config.z * 2.0 - 1.0) * 5.0;
    let mousePos = vec3<f32>(mx, my, p.z);
    let distToMouse = length(p - mousePos);
    let pull = exp(-distToMouse * 0.5) * 2.0;
    // Mouse Influence (w): default 0.5 == old 0.2 pull; holding the mouse draws the lattice in harder
    let held = step(0.5, u.zoom_config.w);
    let pullGain = 0.4 * u.zoom_params.w * (1.0 + held * 1.2);
    p = mix(p, mousePos, clamp(pull * pullGain, 0.0, 0.9));
    let distortion = u.zoom_params.z;
    p.x += sin(p.y * 2.0 + u.config.x) * 0.1 * distortion;
    p.y += cos(p.x * 2.0 + u.config.x) * 0.1 * distortion;
    return p;
}
fn map(p_in: vec3<f32>) -> vec2<f32> {
    var p = crystalWarp(p_in);
    let distortion = u.zoom_params.z;
    let spacing = crystalSpacing();
    let id = floor(p / spacing);
    p = fract(p / spacing) * spacing - spacing * 0.5;
    let cylX = length(p.yz) - 0.1;
    let cylY = length(p.xz) - 0.1;
    let cylZ = length(p.xy) - 0.1;
    var d = smin(cylX, cylY, 0.3);
    d = smin(d, cylZ, 0.3);
    let sphere = length(p) - 0.3;
    d = smin(d, sphere, 0.4);
    let h = hash3(id);
    let disp = sin(p.x * 10.0) * cos(p.y * 10.0) * sin(p.z * 10.0) * 0.05 * distortion;
    d += disp;
    return vec2<f32>(d, h.x);
}
fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    return normalize(vec3<f32>(
        map(p + e.xyy).x - map(p - e.xyy).x,
        map(p + e.yxy).x - map(p - e.yxy).x,
        map(p + e.yyx).x - map(p - e.yyx).x
    ));
}
// Idea 1: Bragg reflection in a photonic crystal. Reflected peak wavelength
// lambda = 2 * n_eff * d * cos(theta); d follows the lattice spacing slider.
// Outside the visible band the stop-band leaves the eye -> no structural color.
fn spectralRGB(lambdaNm: f32) -> vec3<f32> {
    let x = (lambdaNm - 380.0) / 400.0;
    let r = exp(-pow((x - 0.78) / 0.16, 2.0)) + 0.35 * exp(-pow((x - 0.08) / 0.08, 2.0));
    let g = exp(-pow((x - 0.47) / 0.15, 2.0));
    let b = exp(-pow((x - 0.18) / 0.13, 2.0));
    let vis = smoothstep(0.0, 0.05, x) * (1.0 - smoothstep(0.95, 1.0, x));
    return vec3<f32>(r, g, b) * vis;
}
fn braggStructuralColor(cosTheta: f32, spacing: f32, bass: f32, grain: f32) -> vec3<f32> {
    let nEff = 1.45;
    let dNm = 260.0 * clamp(spacing / 8.0, 0.35, 2.5) * (1.0 + bass * 0.04) * grain;
    let lam1 = 2.0 * nEff * dNm * cosTheta;       // first order
    let lam2 = lam1 * 0.5;                        // second order
    return spectralRGB(lam1) + spectralRGB(lam2) * 0.5;
}

// Refractory fraction of the rod the packet just left. Written by waveguideSpike
// at the sample the march is on; the surface shade reads the hit sample.
var<private> g_refr: f32 = 0.0;

// Idea 2: line-defect waveguides. Sparse hashed cells carry a photon packet
// travelling along one of their three rods (a firing axon). Returns glow.
fn waveguideSpike(p: vec3<f32>, t: f32, mids: f32) -> f32 {
    let wp = crystalWarp(p);
    let spacing = crystalSpacing();
    let cid = floor(wp / spacing);
    let q = fract(wp / spacing) * spacing - spacing * 0.5;
    let h = hash3(cid + vec3<f32>(7.13, 1.71, 3.37));
    if (h.y < 0.55) { g_refr = 0.0; return 0.0; }
    let axis = i32(floor(h.x * 2.999));
    var along = q.x;
    var radial = length(q.yz);
    if (axis == 1) { along = q.y; radial = length(q.xz); }
    if (axis == 2) { along = q.z; radial = length(q.xy); }
    let a01 = along / spacing + 0.5;
    let phase = fract(t * (0.25 + mids * 0.5) * (0.6 + h.z) + h.x * 5.0);
    // Idea 5: saltatory conduction - the packet dwells in a sheathed internode
    // and leaps to the next node of Ranvier (5 internodes per rod).
    let seg = phase * 5.0;
    let saltPhase = (floor(seg) + smoothstep(0.65, 1.0, fract(seg))) / 5.0;
    let dir = select(a01, 1.0 - a01, h.z > 0.5);
    let phase2 = saltPhase;
    let packD = (dir - phase2) * 10.0;
    let packet = exp(-packD * packD);
    // ── Idea: refractory wake. The stretch of rod behind the packet stays dark.
    let trail = fract(phase2 - dir);
    g_refr = smoothstep(0.02, 0.08, trail) * exp(-trail * 2.8) * exp(-radial * radial * 40.0);
    return packet * 0.004 / (radial * radial + 0.004);
}

// Idea 5: myelin sheath. Along whichever rod the point sits on, the rod is
// divided into 5 internodes; returns x = node-of-Ranvier gap (1 at gap),
// y = sheath shading factor.
fn myelinBands(p: vec3<f32>) -> vec2<f32> {
    let wp = crystalWarp(p);
    let spacing = crystalSpacing();
    let q = fract(wp / spacing) * spacing - spacing * 0.5;
    let rx = length(q.yz); let ry = length(q.xz); let rz = length(q.xy);
    var along = q.x;
    if (ry < rx && ry < rz) { along = q.y; }
    if (rz < rx && rz < ry) { along = q.z; }
    let a = fract((along / spacing + 0.5) * 5.0);
    let gap = exp(-pow((a - 0.5) * 9.0, 2.0)) * smoothstep(0.35, 0.6, length(q));
    return vec2<f32>(gap, 0.85 + 0.15 * sin(a * 6.28318 * 3.0));
}

// Idea 6: opal grain domains. Grains are node-centred cells; each grain's
// effective lattice constant is jittered by +-22% so the Bragg peak (and thus
// the play-of-colour hue) jumps at grain boundaries.
fn opalGrain(p: vec3<f32>) -> f32 {
    let wp = crystalWarp(p);
    let g = hash3(floor(wp / crystalSpacing() + 0.5) + vec3<f32>(3.1, 8.7, 2.9));
    return 0.78 + 0.44 * g.y;
}

// ── Idea 10: nodal regeneration flash. Saltatory conduction regenerates the spike
// at each node of Ranvier: when a packet leaps (the smoothstep part of its
// saltatory phase), the node gap it crosses flashes and fades over the next
// dwell. Same per-rod hash, axis and phase as waveguideSpike; the gap band is
// myelinBands' (k + 0.5) / 5.
fn nodalFlash(p: vec3<f32>, t: f32, mids: f32) -> f32 {
    let wp = crystalWarp(p);
    let spacing = crystalSpacing();
    let cid = floor(wp / spacing);
    let q = fract(wp / spacing) * spacing - spacing * 0.5;
    let h = hash3(cid + vec3<f32>(7.13, 1.71, 3.37));
    if (h.y < 0.55) { return 0.0; }
    let axis = i32(floor(h.x * 2.999));
    var along = q.x;
    var radial = length(q.yz);
    if (axis == 1) { along = q.y; radial = length(q.xz); }
    if (axis == 2) { along = q.z; radial = length(q.xy); }
    let phase = fract(t * (0.25 + mids * 0.5) * (0.6 + h.z) + h.x * 5.0);
    let seg = phase * 5.0;
    // The packet crosses the gap mid-leap (smoothstep(0.65, 1.0) reaches 0.5 at 0.825);
    // the gap it crossed last flashes then and fades over the following dwell.
    let age = fract(seg - 0.825);
    let gapPos = (floor(seg - 0.825) + 0.5) / 5.0;
    let a01 = along / spacing + 0.5;
    let dir = select(a01, 1.0 - a01, h.z > 0.5);
    let g = (dir - gapPos) * 5.0;
    let flash = exp(-age * 2.5) * smoothstep(0.0, 0.04, age);
    return flash * exp(-g * g * 14.0) * 0.006 / (radial * radial + 0.006);
}

// Idea 3: sparse defect cavities trap standing modes; bass/mids lift the Q and
// brighten localized resonators in selected lattice cells.
fn cavityResonance(p: vec3<f32>, t: f32, bass: f32, mids: f32) -> f32 {
    let wp = crystalWarp(p);
    let spacing = crystalSpacing();
    let cid = floor(wp / spacing);
    let q = fract(wp / spacing) * spacing - spacing * 0.5;
    let h = hash3(cid + vec3<f32>(19.7, 5.3, 11.1));
    if (h.x < 0.72) { return 0.0; }
    let r = length(q);
    let r0 = 0.11 + 0.05 * h.y;
    let shell = exp(-pow((r - r0) * 24.0, 2.0));
    let mode = 0.5 + 0.5 * sin(t * (2.0 + mids * 1.7) + dot(cid, vec3<f32>(0.7, 1.1, 1.3)));
    return shell * pow(mode, 2.2) * (0.45 + bass * 0.75);
}

// Idea 4: when multiple rod packets coincide at a node, the junction avalanches
// with a brief excitatory flash concentrated near the 3-axis crossing.
fn junctionAvalanche(p: vec3<f32>, t: f32, mids: f32, treble: f32) -> f32 {
    let wp = crystalWarp(p);
    let spacing = crystalSpacing();
    let cid = floor(wp / spacing);
    let q = fract(wp / spacing) * spacing - spacing * 0.5;
    let node = exp(-dot(q, q) * 120.0);
    let axisTube = min(min(length(q.yz), length(q.xz)), length(q.xy));
    let conduit = exp(-axisTube * axisTube * 140.0);
    let coincidence = pow(0.5 + 0.5 * sin(t * (5.0 + treble * 4.0) + dot(cid, vec3<f32>(1.9, 1.3, 0.8))), 6.0);
    let recruit = 0.5 + 0.5 * sin(t * (1.7 + mids * 1.6) + cid.z * 0.9);
    return node * conduit * coincidence * recruit;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let res = vec2<f32>(u.config.z, u.config.w);
    let coords = vec2<i32>(id.xy);
    if (coords.x >= i32(res.x) || coords.y >= i32(res.y)) { return; }
    let uv = (vec2<f32>(id.xy) - res * 0.5) / res.y;
    var ro = vec3<f32>(0.0, 0.0, -3.0 + u.config.x * 0.5);
    var rd = normalize(vec3<f32>(uv, 1.0));
    let rotX = rotate2D(sin(u.config.x * 0.2) * 0.1);
    let rotY = rotate2D(cos(u.config.x * 0.3) * 0.1);
    let rdYZ = rotX * vec2<f32>(rd.y, rd.z); rd.y = rdYZ.x; rd.z = rdYZ.y;
    let rdXZ = rotY * vec2<f32>(rd.x, rd.z); rd.x = rdXZ.x; rd.z = rdXZ.y;
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
    let screenUV = vec2<f32>(id.xy) / res;
    let spikeCol = vec3<f32>(0.55, 0.85, 1.0);
    // Click ripples: action-potential shells expanding through the lattice (world XY, same map as mouse)
    let nRip = min(u32(u.config.y), 50u);
    var t = 0.0; var d = 0.0; var m = 0.0; var glow = vec3<f32>(0.0);
    for (var i = 0; i < 80; i++) {
        let p = ro + rd * t;
        let res_map = map(p);
        d = res_map.x; m = res_map.y;
        // Glow was plasma-bass-only (black at silence); now a floor + bass gain keeps sliders live
        let audioPulse = 0.25 + bass * 0.35;
        let pulseSpeed = u.zoom_params.y;
        let glowIntens = u.zoom_params.w;
        let pulse = sin(p.z * 2.0 - u.config.x * 5.0 * pulseSpeed) * 0.5 + 0.5;
        // Cosine palette + OkLab mixing for glow colors
        let cp1 = cosinePalette(m + sin(u.config.x), vec3<f32>(0.5,0.5,0.5), vec3<f32>(0.5,0.5,0.5), vec3<f32>(1.0,1.0,0.8), vec3<f32>(0.0,0.33,0.67));
        let cp2 = cosinePalette(m + sin(u.config.x) + 0.3, vec3<f32>(0.5,0.5,0.5), vec3<f32>(0.5,0.5,0.5), vec3<f32>(0.8,1.0,1.0), vec3<f32>(0.2,0.5,0.8));
        let glowColor = oklab_mix(cp1, cp2, 0.5 + 0.5 * sin(u.config.x * 0.5));
        glow += glowColor * (0.01 / (d * d + 0.01)) * pulse * audioPulse * glowIntens;
        if (d < 0.3) {
            glow += spikeCol * waveguideSpike(p, u.config.x, mids) * 0.35 * (0.5 + glowIntens) * (1.0 + treble * 0.3);
            // ── Idea 10: the node gap a packet just crossed flashes white-cyan (volumetric halo).
            glow += vec3<f32>(0.8, 1.0, 1.0) * nodalFlash(p, u.config.x, mids) * 0.6 * (0.5 + glowIntens) * (1.0 + mids * 0.5);
            let cavity = cavityResonance(p, u.config.x, bass, mids);
            let avalanche = junctionAvalanche(p, u.config.x, mids, treble);
            glow += vec3<f32>(0.55, 0.95, 1.0) * cavity * 0.18;
            glow += vec3<f32>(1.0, 0.78, 0.46) * avalanche * (0.08 + glowIntens * 0.12);
            var fire = 0.0;
            for (var r = 0u; r < nRip; r++) {
                let rip = u.ripples[r];
                let age = u.config.x - rip.z;
                if (age <= 0.0 || age > 3.0) { continue; }
                let rc = vec2<f32>((rip.x * 2.0 - 1.0) * 5.0, (rip.y * 2.0 - 1.0) * 5.0);
                let shell = length(p.xy - rc) - age * 4.0;
                fire += exp(-shell * shell * 3.0) * (1.0 - age / 3.0);
            }
            glow += vec3<f32>(1.0, 0.75, 0.45) * min(fire, 2.0) * (0.01 / (d * d + 0.01)) * 0.15;
        }
        if (d < 0.001 || t > 20.0) { break; }
        t += d * 0.5;
    }
    var col = vec3<f32>(0.0);
    var coverage = 0.0;
    if (t < 20.0) {
        let p = ro + rd * t;
        let n = calcNormal(p);
        let l = normalize(vec3<f32>(1.0, 2.0, -1.0));
        let diff = max(dot(n, l), 0.0);
        let spec = pow(max(dot(reflect(rd, n), l), 0.0), 32.0);
        // Fresnel rim lighting with OkLab mixing
        let fresnel = pow(1.0 + dot(rd, n), 4.0);
        let bbTemp = mix(3000.0, 9000.0, m);
        let bbCol = blackbody(bbTemp) * 0.8;
        col = vec3<f32>(0.05) + bbCol * diff;
        col += spec * vec3<f32>(1.0);
        // Multi-layer Fresnel rim with cosine palette
        let rimPalette = cosinePalette(m + u.config.x * 0.1, vec3<f32>(0.5), vec3<f32>(0.5), vec3<f32>(1.0,0.8,0.6), vec3<f32>(0.0,0.33,0.67));
        col += fresnel * oklab_mix(rimPalette, vec3<f32>(0.5,0.8,1.0), 0.5) * 0.5;
        // Bragg stop-band structural color (idea 1)
        let cosTheta = clamp(abs(dot(rd, n)), 0.0, 1.0);
        let myelin = myelinBands(p);
        col *= myelin.y;
        let grain = opalGrain(p);
        let bragg = braggStructuralColor(cosTheta, crystalSpacing(), bass, grain);
        col += bragg * (0.34 + treble * 0.18) * (0.4 + 0.6 * diff);
        // ── Idea: slow light. Where the Bragg peak sits on the red or violet
        // edge of the stop-band, the same structural colour piles up.
        let dNm = 260.0 * clamp(crystalSpacing() / 8.0, 0.35, 2.5) * (1.0 + bass * 0.04) * grain;
        let lamEdge = 2.0 * 1.45 * dNm * cosTheta;
        let redEdge = (lamEdge - 650.0) / 35.0;
        let vioEdge = (lamEdge - 430.0) / 28.0;
        let bandEdge = exp(-redEdge * redEdge) + exp(-vioEdge * vioEdge);
        col += bragg * bandEdge * 0.55;
        // ── Idea: refractory shadow. The rod the packet just left stays dark.
        // waveguideSpike wrote g_refr for this hit sample during the march;
        // call once more so the value is the surface point, not the last step.
        // packetAt is the surface sample; g_refr is written by that call.
        let packetAt = waveguideSpike(p, u.config.x, mids);
        col *= 1.0 - 0.6 * g_refr * step(packetAt, 1.0);
        // Ambient occlusion approximation
        let ao = exp(-t * 0.08); // was 0.15: lattice at default spacing (8) sat at t~8-15 and AO+fog crushed it to black
        col *= ao;
        // Node-of-Ranvier gaps are emissive: added after AO so they read at depth.
        col += vec3<f32>(0.5, 0.95, 1.0) * myelin.x * (1.2 + mids * 0.8) * exp(-t * 0.05);
        // Secondary bounce light from glow
        col += glow * 0.3 * (1.0 - ao);
        coverage = ao;
    }
    col += glow;
    // HDR fog with tone mapping
    col = mix(col, vec3<f32>(0.0, 0.0, 0.05), 1.0 - exp(-t * 0.06));
    // Mouse held: stimulated region brightens (synaptic excitation)
    let held = step(0.5, u.zoom_config.w);
    let mDist = length(screenUV - u.zoom_config.yz);
    col += vec3<f32>(0.35, 0.6, 1.0) * held * exp(-mDist * mDist * 40.0) * 0.25 * (1.0 + bass * 0.4);
    col = acesToneMap(col);
    // Semantic alpha: crystal coverage (fogged by distance) + synaptic glow density
    let glowDensity = clamp(dot(glow, vec3<f32>(0.299, 0.587, 0.114)), 0.0, 1.0);
    let _alpha = clamp(0.1 + coverage * 0.6 + glowDensity * 0.5, 0.0, 1.0);
    let controlled = applyGenerativePrimaryControls(vec4<f32>(col, _alpha));
    var finalColor = vec4<f32>(clamp(controlled.rgb, vec3<f32>(0.0), vec3<f32>(1.0)), controlled.a);
    // ── Idea 9: persistent-phosphor afterglow streaks (THE READ). The crystal glass
    // is doped with a long-persistence phosphor: light that LEFT a spot since last
    // frame keeps it glowing in the phosphor's own green-cyan line. History is read
    // where this pixel's content was a frame ago (the camera flies in, so the
    // picture expands from the centre). Steady light (prev ~ now) charges nothing,
    // so a still lattice keeps its colours; loop gain ~0.55 < 1 (bounded); zero C
    // gives no excitation. Display space, after the primary controls.
    let centrePx = res * 0.5;
    // Flight reprojection: the camera advances 0.5 u/s; at 60 fps a point at ray
    // depth t was (1 - dz/t) as far from the centre a frame ago.
    let prevPos = centrePx + (vec2<f32>(id.xy) + 0.5 - centrePx) * (1.0 - (0.5 / 60.0) / max(t, 1.0));
    let prevCoord = clamp(vec2<i32>(floor(prevPos)), vec2<i32>(0), vec2<i32>(res) - vec2<i32>(1));
    let prevC = textureLoad(dataTextureC, prevCoord, 0);
    let lumW = vec3<f32>(0.299, 0.587, 0.114);
    let released = max(dot(prevC.rgb, lumW) - dot(finalColor.rgb, lumW), 0.0);
    let excitation = released * smoothstep(0.04, 0.25, released);
    let phosphor = vec3<f32>(0.32, 1.0, 0.72);
    let afterglow = phosphor * excitation * 0.75;
    finalColor = vec4<f32>(min(finalColor.rgb + afterglow, vec3<f32>(1.0)),
                           max(finalColor.a, clamp(excitation * 0.75, 0.0, 1.0)));
    textureStore(writeTexture, coords, finalColor);
    textureStore(dataTextureA, coords, finalColor);
    // Raymarched depth (near = 1)
    let _depth = clamp(1.0 - t / 20.0, 0.0, 1.0);
    textureStore(writeDepthTexture, coords, vec4<f32>(_depth, 0.0, 0.0, 0.0));
}
