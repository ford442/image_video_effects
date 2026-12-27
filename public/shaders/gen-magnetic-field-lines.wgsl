// ═══════════════════════════════════════════════════════════════════
//  Magnetic Field Lines
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-10, 2026-10-18, 2026-12-14, 2026-12-27
//  Fixed: 2026-12-14 (pointer and clicks in storage orientation; tearing islands kept inside the field-line shells); 2026-12-27 (no 0/0 at a source centre)
//  Ideas: iron-filing LIC along B; reconnection X-point; cyclotron gyration helices; magnetic-mirror pile-up; equatorial current sheet; polar cusp; tearing-mode islands; moment barb; traced separator lines from the X-point; plasmoid pinched off the current sheet; filings coloured by field strength
//  A packing: ACES display RGBA in A
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"
// zoom_params: .x = Field Strength, .y = Particle Speed, .z = Number of Dipoles, .w = Trail Length

// Separator lines: the null and the field lines that leave it are the same for
// every pixel, so one tile (workgroup) finds and traces them once and shares them.
const NULL_SEEDS: u32 = 16u;
const SEP_NODES: u32 = 34u;
var<workgroup> wgNulls: array<vec4<f32>, 16>;   // xy = null, z = |det J| / |J|^2 (0 = not found), w = 1 for a saddle
var<workgroup> wgSep: array<vec3<f32>, 136>;    // 4 branches x SEP_NODES: xy = point, z = arc length
var<workgroup> wgSepFade: array<f32, 4>;        // how surely the null was found, 0..1
var<workgroup> wgSepSpan: array<vec2<u32>, 4>;  // segments that can touch this tile: first, end

// Magnetic dipole field: B ∝ (3(m·r)r - m) / |r|³
fn dipoleField(p: vec2<f32>, dipolePos: vec2<f32>, moment: vec2<f32>, strength: f32) -> vec2<f32> {
    let r = p - dipolePos;
    let rLen = length(r);
    let rLen3 = rLen * rLen * rLen + 0.001; // avoid division by zero
    
    let mDotR = dot(moment, r);
    let term1 = 3.0 * mDotR * r / max(rLen3 * rLen, 1e-9);  // 0/0 at the source centre
    let term2 = moment / rLen3;
    
    return (term1 - term2) * strength;
}

// Field magnitude
fn fieldMagnitude(field: vec2<f32>) -> f32 {
    return length(field);
}

// Distance to field line (simplified)
fn distToFieldLine(uv: vec2<f32>, dipolePos: vec2<f32>, moment: vec2<f32>) -> f32 {
    let r = uv - dipolePos;
    let rLen = length(r);
    let angle = atan2(r.y, r.x);
    let momentAngle = atan2(moment.y, moment.x);
    
    // Simplified dipole field line equation in polar coords
    // r = sin²(θ) for a dipole
    let fieldAngle = angle - momentAngle;
    let expectedR = sin(fieldAngle) * sin(fieldAngle);
    
    return abs(rLen - expectedR * 0.5);
}

// Particle position along field line
fn particleOnFieldLine(t: f32, dipolePos: vec2<f32>, moment: vec2<f32>, radius: f32) -> vec2<f32> {
    let angle = t * 6.28318;
    let r = radius * sin(angle) * sin(angle);
    
    let momentAngle = atan2(moment.y, moment.x);
    let worldAngle = angle + momentAngle;
    
    return dipolePos + vec2<f32>(cos(worldAngle), sin(worldAngle)) * r;
}

// Color based on field strength
fn fieldColor(strength: f32, isNorth: bool) -> vec3<f32> {
    if (isNorth) {
        // North pole: blue shades
        return mix(vec3<f32>(0.2, 0.3, 0.8), vec3<f32>(0.5, 0.7, 1.0), strength);
    } else {
        // South pole: red shades
        return mix(vec3<f32>(0.8, 0.2, 0.2), vec3<f32>(1.0, 0.5, 0.5), strength);
    }
}

// Smooth minimum for field lines
fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * (1.0 / 4.0);
}


// Hash function for randomness
fn hash21(p: vec2<f32>) -> f32 {
    let k = vec3<f32>(0.3183099, 0.3678794, 0.1031);
    let x = p.x * k.x + p.y * k.y;
    return fract(sin(x) * 43758.5453);
}

fn sdSegment(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
    let pa = p - a;
    let ba = b - a;
    let h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.000001), 0.0, 1.0);
    return length(pa - ba * h);
}

fn hash22(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}

// Smooth value noise — the "iron dust" substrate that the LIC chains up
fn dustNoise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let w = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash22(i), hash22(i + vec2<f32>(1.0, 0.0)), w.x),
               mix(hash22(i + vec2<f32>(0.0, 1.0)), hash22(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

// Total B at p — the same orbiting dipole family + mouse source as main().
// xy = field, z = distance to the nearest source (to reject core singularities).
fn totalFieldAt(p: vec2<f32>, t: f32, numDipoles: i32, fieldStrength: f32, mousePos: vec2<f32>, mouseStrength: f32) -> vec3<f32> {
    var B = vec2<f32>(0.0);
    var nearest = length(p - mousePos);
    for (var d: i32 = 0; d < numDipoles; d++) {
        let fd = f32(d);
        let angle = fd * 1.256 + t * 0.05;
        let dist = 0.3 + sin(t * 0.1 + fd) * 0.1;
        let dipolePos = vec2<f32>(cos(angle), sin(angle)) * dist;
        let momentAngle = t * 0.2 + fd * 0.5;
        B += dipoleField(p, dipolePos, vec2<f32>(cos(momentAngle), sin(momentAngle)), fieldStrength);
        nearest = min(nearest, length(p - dipolePos));
    }
    let mouseMoment = vec2<f32>(cos(t * 0.7), sin(t * 0.7));
    B += dipoleField(p, mousePos, mouseMoment, mouseStrength);
    return vec3<f32>(B, nearest);
}

// ── IDEA 1: iron-filing line-integral convolution ──
// Iron dust is convolved along the local streamline of B (RK1 steps both ways),
// so grains chain into filaments exactly as filings do on paper. The chain
// length grows with log|B|: long, combed chains near the poles, loose short
// grains in weak-field gaps.
fn ironFilingLIC(p: vec2<f32>, B0: vec2<f32>, t: f32, numDipoles: i32, fieldStrength: f32, mousePos: vec2<f32>, mouseStrength: f32, trail: f32, jitter: f32) -> f32 {
    let mag = length(B0);
    let chainLen = clamp(0.012 + log(1.0 + mag) * 0.016, 0.012, 0.11) * (0.55 + trail * 0.7);
    let steps = 6;
    let h = chainLen / f32(steps);
    let grain = 190.0;
    var acc = dustNoise(p * grain + jitter);
    var wsum = 1.0;
    var qf = p;
    var qb = p;
    var df = B0 / max(mag, 0.0001);
    var db = df;
    for (var k: i32 = 0; k < steps; k++) {
        qf += df * h;
        qb -= db * h;
        let wk = 1.0 - f32(k) / f32(steps + 1);  // tent kernel
        acc += (dustNoise(qf * grain + jitter) + dustNoise(qb * grain + jitter)) * wk;
        wsum += 2.0 * wk;
        let bf = totalFieldAt(qf, t, numDipoles, fieldStrength, mousePos, mouseStrength).xy;
        let bb = totalFieldAt(qb, t, numDipoles, fieldStrength, mousePos, mouseStrength).xy;
        df = bf / max(length(bf), 0.0001);
        db = bb / max(length(bb), 0.0001);
    }
    return acc / wsum;
}

// Jacobian of B at p, forward differences: (dBx/dx, dBx/dy, dBy/dx, dBy/dy).
fn fieldJacobian(p: vec2<f32>, B0: vec2<f32>, t: f32, numDipoles: i32, fieldStrength: f32, mousePos: vec2<f32>, mouseStrength: f32) -> vec4<f32> {
    let h = 0.004;
    let bx = totalFieldAt(p + vec2<f32>(h, 0.0), t, numDipoles, fieldStrength, mousePos, mouseStrength).xy;
    let by = totalFieldAt(p + vec2<f32>(0.0, h), t, numDipoles, fieldStrength, mousePos, mouseStrength).xy;
    return vec4<f32>(bx.x - B0.x, by.x - B0.x, bx.y - B0.y, by.y - B0.y) / h;
}

// Newton steps from one seed towards a null of B. z falls to 0 where a null is
// about to merge with another (det J -> 0), so lines fade in and out with it.
fn seekNull(seed: vec2<f32>, t: f32, numDipoles: i32, fieldStrength: f32, mousePos: vec2<f32>, mouseStrength: f32) -> vec4<f32> {
    var q = seed;
    var stepLen = 1.0;
    var det = 0.0;
    var clear = 0.0;
    var quality = 0.0;
    for (var k = 0; k < 9; k++) {
        let B = totalFieldAt(q, t, numDipoles, fieldStrength, mousePos, mouseStrength);
        let J = fieldJacobian(q, B.xy, t, numDipoles, fieldStrength, mousePos, mouseStrength);
        det = J.x * J.w - J.y * J.z;
        clear = smoothstep(0.05, 0.12, B.z);
        quality = clear * smoothstep(0.02, 0.15, abs(det) / max(dot(J, J), 1e-6));
        let d = -vec2<f32>(J.w * B.x - J.y * B.y, -J.z * B.x + J.x * B.y) / select(-1e-6, det, abs(det) > 1e-6);
        stepLen = length(d);
        q += d * min(1.0, 0.12 / max(stepLen, 1e-5));
    }
    let ok = stepLen < 0.004 && dot(q, q) < 9.0;
    return vec4<f32>(q, select(0.0, quality, ok), select(0.0, 1.0, det < 0.0));
}

// ── Idea: plasmoid ──
// q = (along the sheet away from the dipole, across it), fr = 0..1 life. The
// sheet necks, a closed blob with nested loops breaks off and speeds away.
// Returns x = loops, y = core, z = body.
fn plasmoid(q: vec2<f32>, fr: f32) -> vec3<f32> {
    let env = smoothstep(0.0, 0.14, fr) * (1.0 - smoothstep(0.72, 1.0, fr));
    let c = 0.5 + 0.12 * fr + 1.35 * fr * fr;
    let grow = 0.75 + 0.6 * fr;
    let dx = q.x - c;
    let e = vec2<f32>(dx / select(0.24, 0.1, dx > 0.0), q.y / 0.06) / grow;   // blunt nose, drawn-out tail
    let R = length(e);
    let k = vec3<f32>(R - 1.0, R - 0.68, R - 0.38) / 0.085;
    let loops = exp(-k.x * k.x) + 0.7 * exp(-k.y * k.y) + 0.5 * exp(-k.z * k.z);
    // The neck: two field lines that close on each other behind the blob, then snap.
    let pinchAt = c - 0.26 * grow;
    let pn = (q.x - pinchAt) / 0.1;
    let w = 0.034 * (1.0 - smoothstep(0.0, 0.34, fr) * exp(-pn * pn));
    let nd = (abs(q.y) - w) / 0.0065;
    let span = smoothstep(0.2, 0.32, q.x) * (1.0 - smoothstep(c - 0.16 * grow, c - 0.08 * grow, q.x));
    let neck = exp(-nd * nd) * span * (1.0 - smoothstep(0.3, 0.48, fr));
    return vec3<f32>(loops + neck, exp(-R * R * 9.0), exp(-R * R * 1.1)) * env;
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
fn main(@builtin(global_invocation_id) global_id: vec3<u32>, @builtin(local_invocation_index) lane: u32, @builtin(workgroup_id) tile: vec3<u32>) {
    let resolution = u.config.zw;
    let t = u.config.x;
    
    // Parameters - safe randomization
    let fieldStrength = mix(0.3, 2.0, u.zoom_params.x);
    let particleSpeed = mix(0.2, 2.0, u.zoom_params.y);
    let numDipoles = i32(mix(1.0, 5.0, u.zoom_params.z));
    let trailLength = mix(0.3, 0.95, u.zoom_params.w);
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
    
    // Aspect correction
    let aspect = resolution.x / resolution.y;
    
    // Pointer and ripples arrive with y = 0 at the top; storage row 0 is the
    // bottom of the screen, so flip y into the same space as p.
    let mouseUv = genPointerUv();
    let mousePos = (mouseUv - 0.5) * vec2<f32>(aspect, 1.0) * 2.0;

    let mouseStrength = fieldStrength * (0.28 + u.zoom_config.w * 0.72);

    // ── Idea: separator lines — shared part ──
    // 1. Sixteen lanes look for the null, from seeds round the pointer's magnet.
    // 2. Four lanes trace the field lines that leave it along its two axes until
    //    they reach a magnet: with B on an axis where B points away, against it
    //    where B points in. This field has few saddles, and near the pointer often
    //    none, so an X-point is preferred but a plain null serves too.
    // The barriers must run for every lane, so the bounds guard comes after them.
    let sepGate = clamp(smoothstep(0.0, 0.7, bass) * 0.75 + select(0.0, 0.9, u.zoom_config.w > 0.5), 0.0, 1.0);
    if (sepGate > 0.0 && lane < NULL_SEEDS) {
        let a = f32(lane) * 2.39996;
        let seed = mousePos + vec2<f32>(cos(a), sin(a)) * (0.12 + 0.045 * f32(lane));
        wgNulls[lane] = seekNull(seed, t, numDipoles, fieldStrength, mousePos, mouseStrength);
    }
    workgroupBarrier();
    if (sepGate > 0.0 && lane < 4u) {
        var best = vec2<f32>(0.0);
        var bestD = 1e5;
        var quality = 0.0;
        for (var i = 0u; i < NULL_SEEDS; i++) {
            let c = wgNulls[i];
            let d = length(c.xy - mousePos) * (1.0 - 0.75 * c.w);
            if (c.z > 0.0 && d < bestD) { best = c.xy; bestD = d; quality = c.z; }
        }
        // A rival null at the same distance would make the choice flip: fade there.
        var rival = 1e5;
        for (var i = 0u; i < NULL_SEEDS; i++) {
            let c = wgNulls[i];
            if (c.z > 0.0 && length(c.xy - best) > 0.03) { rival = min(rival, length(c.xy - mousePos) * (1.0 - 0.75 * c.w)); }
        }
        let found = bestD < 1e4;
        wgSepFade[lane] = select(0.0, smoothstep(0.0, 0.012, rival - bestD) * quality, found);
        let B0 = totalFieldAt(best, t, numDipoles, fieldStrength, mousePos, mouseStrength).xy;
        let J = fieldJacobian(best, B0, t, numDipoles, fieldStrength, mousePos, mouseStrength);
        let half = 0.5 * (J.x + J.w);
        let disc = half * half - (J.x * J.w - J.y * J.z);
        let root = sqrt(max(disc, 0.0));
        let major = lane < 2u;
        let lam = half + select(-root, root, major);
        let v1 = vec2<f32>(J.y, lam - J.x);
        let v2 = vec2<f32>(lam - J.w, J.z);
        // A swirling null (disc < 0) has no real axes: use those of its symmetric part.
        let sym = 0.5 * atan2(J.y + J.z, J.x - J.w);
        let axis = select(vec2<f32>(-sin(sym), cos(sym)), vec2<f32>(cos(sym), sin(sym)), major);
        let v = select(axis, select(v2, v1, dot(v1, v1) > dot(v2, v2)), disc > 0.0);
        let side = select(-1.0, 1.0, (lane & 1u) == 0u);
        let along = select(-1.0, 1.0, lam > 0.0);
        var q = best + v / max(length(v), 1e-6) * side * 0.012;
        var arc = 0.012;
        var heading = v / max(length(v), 1e-6) * side;
        var running = found;
        wgSep[lane * SEP_NODES] = vec3<f32>(best, 0.0);
        // Keep only the stretch of line that comes near this tile: most tiles skip it all.
        let tileMid = ((vec2<f32>(tile.xy) * 16.0 + 7.5) / resolution - 0.5) * vec2<f32>(aspect, 1.0) * 2.0;
        let reach = 0.065 + 22.0 / resolution.y;
        var first = SEP_NODES;
        var end = 0u;
        var prev = best;
        for (var k = 1u; k < SEP_NODES; k++) {
            wgSep[lane * SEP_NODES + k] = vec3<f32>(q, arc);
            if (sdSegment(tileMid, prev, q) < reach) { first = min(first, k); end = k + 1u; }
            prev = q;
            let F = totalFieldAt(q, t, numDipoles, fieldStrength, mousePos, mouseStrength);
            running = running && F.z > 0.035;
            if (running) {
                let h = clamp(F.z * 0.22, 0.012, 0.11);
                let m = q + F.xy / max(length(F.xy), 1e-5) * along * h * 0.5;
                let G = totalFieldAt(m, t, numDipoles, fieldStrength, mousePos, mouseStrength).xy;
                let dir = G / max(length(G), 1e-5) * along;
                // Stop at the next null, where the direction flips from step to step.
                // The first steps are exempt: a swirling null has no straight way out.
                running = k < 4u || dot(dir, heading) > 0.5;
                heading = dir;
                if (running) { q += dir * h; arc += h; }
            }
        }
        wgSepSpan[lane] = vec2<u32>(first, select(0u, end, found));
    }
    workgroupBarrier();

    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
    let uv = vec2<f32>(global_id.xy) / resolution;
    let p = (uv - 0.5) * vec2<f32>(aspect, 1.0) * 2.0;
    let rippleCount = min(u32(u.config.y), 50u);

    // Calculate total field and render a compact analytic family of field
    // lines. This replaces the former 20x5 samples for every dipole.
    var totalField = vec2<f32>(0.0);
    var col = vec3<f32>(0.0);
    var lineEnergy = 0.0;
    
    for (var d: i32 = 0; d < numDipoles; d++) {
        let fd = f32(d);
        
        // Dipole position
        let angle = fd * 1.256 + t * 0.05;
        let dist = 0.3 + sin(t * 0.1 + fd) * 0.1;
        let dipolePos = vec2<f32>(cos(angle), sin(angle)) * dist;
        
        // Dipole moment (orientation)
        let momentAngle = t * 0.2 + fd * 0.5;
        let moment = vec2<f32>(cos(momentAngle), sin(momentAngle));
        
        // Calculate field
        let field = dipoleField(p, dipolePos, moment, fieldStrength);
        totalField = totalField + field;
        
        let relative = p - dipolePos;
        let polarAngle = atan2(relative.y, relative.x) - momentAngle;
        let polarRadius = length(relative);
        let angularShape = sin(polarAngle) * sin(polarAngle);
        var minDist = 1000.0;
        for (var shell: i32 = 1; shell <= 6; shell++) {
            let shellRadius = f32(shell) * 0.14;
            let expectedRadius = shellRadius * angularShape;
            minDist = min(minDist, abs(polarRadius - expectedRadius));
        }
        
        // Field line color
        let isNorth = d % 2 == 0;
        let fieldCol = fieldColor(0.5, isNorth);
        let lineThickness = 0.0035 + treble * 0.0015;
        let lineIntensity = smoothstep(lineThickness * 3.0, 0.0, minDist);
        let lineCore = smoothstep(lineThickness, 0.0, minDist);

        // ── Idea: equatorial current sheet ──
        // Bθ flips across the equator. A dark lane with a thin plasma edge, outside the core.
        let sheetArg = cos(polarAngle) * 18.0;
        let sheet = exp(-sheetArg * sheetArg) * smoothstep(0.06, 0.22, polarRadius) * exp(-polarRadius * 0.85);
        // ── Idea: polar cusp ──
        // Field lines dive in along the moment. A bright cap at small radius.
        let cuspAlign = abs(cos(polarAngle));
        let cusp = exp(-polarRadius * 16.0) * cuspAlign * cuspAlign * cuspAlign * cuspAlign * cuspAlign * cuspAlign;
        // Default Particle Speed 0.7 is mix(0.2, 2.0, 0.7) = 1.46, so the old rate is 4 + 1.46 * 3 = 8.38.
        let spectralFlow = 0.6 + 0.4 * sin(polarAngle * 9.0 - (t * 8.38 + (particleSpeed - 1.46) * 1.8) + fd);
        col += fieldCol * lineIntensity * (0.55 + spectralFlow * (0.45 + mids * 0.35)) +
               vec3<f32>(1.0) * lineCore * (0.22 + treble * 0.22);
        col = col * (1.0 - sheet * 0.55);
        col += vec3<f32>(0.16, 0.38, 0.62) * sheet * (0.25 + mids * 0.2);
        col += fieldCol * cusp * (0.55 + bass * 0.35);
        // Tearing-mode islands — bright beads along the current sheet, inside the
        // closed shells (the sheet itself runs to the frame edge; unbounded beads
        // read as a dotted beam across the screen).
        let islandZone = smoothstep(0.1, 0.18, polarRadius) * smoothstep(0.72, 0.42, polarRadius);
        let island = sheet * islandZone * pow(0.5 + 0.5 * cos(polarRadius * 26.0 - fd * 1.7), 8.0);
        col += vec3<f32>(0.86, 0.92, 1.0) * island * 0.55;
        // ── Idea: plasmoid ── bass feeds one every 4.5 s, on alternate sides; a
        // click pinches one off on the side that faces it.
        let sheetAxis = vec2<f32>(-moment.y, moment.x);
        let sheetQ = vec2<f32>(dot(relative, sheetAxis), dot(relative, moment));
        var pl = vec3<f32>(0.0);
        if (bass > 0.0) {
            let cyc = t * 0.22 + fd * 0.37;
            let way = select(-1.0, 1.0, fract(floor(cyc) * 0.5) > 0.25);
            pl += plasmoid(vec2<f32>(sheetQ.x * way, sheetQ.y), fract(cyc)) * smoothstep(0.0, 0.6, bass);
        }
        for (var i = 0u; i < rippleCount; i = i + 1u) {
            let age = t - u.ripples[i].z;
            if (age > 0.0 && age < 2.8) {
                let c = (genRippleUv(i) - 0.5) * vec2<f32>(aspect, 1.0) * 2.0 - dipolePos;
                let facing = smoothstep(-0.2, 0.2, dot(c, sheetAxis) / max(length(c), 0.001));
                pl += plasmoid(sheetQ, age / 2.8) * facing + plasmoid(vec2<f32>(-sheetQ.x, sheetQ.y), age / 2.8) * (1.0 - facing);
            }
        }
        pl = min(pl, vec3<f32>(1.5));
        col = col * (1.0 - clamp(pl.z, 0.0, 1.0) * 0.55);
        col += vec3<f32>(0.42, 0.85, 1.3) * pl.x * 0.75 + vec3<f32>(1.3, 0.95, 0.75) * pl.y * 0.8;
        // Moment barb — a short needle showing which way this dipole points.
        let barbD = sdSegment(p, dipolePos + moment * 0.034, dipolePos + moment * 0.08);
        col += fieldCol * exp(-barbD * barbD * 16000.0) * 0.85;
        lineEnergy = max(lineEnergy, max(lineIntensity, sheet * 0.4 + cusp + island + clamp(pl.x + pl.y, 0.0, 1.0) * 0.8));
        
        // Draw dipole itself
        let dipoleDist = length(p - dipolePos);
        let dipoleSize = 0.03;
        let dipoleMask = smoothstep(dipoleSize, 0.0, dipoleDist);
        col = mix(col, fieldColor(1.0, isNorth), dipoleMask);
    }

    // The cursor becomes a live auxiliary magnetic source in the same
    // aspect-correct field space (y flipped above).
    let mouseMoment = normalize(vec2<f32>(cos(t * 0.7), sin(t * 0.7)));
    let mouseField = dipoleField(p, mousePos, mouseMoment, mouseStrength);
    totalField += mouseField;
    let mouseHalo = exp(-length(p - mousePos) * 9.0) * (0.25 + bass * 0.65);
    col += vec3<f32>(0.25, 0.8, 1.35) * mouseHalo;

    // Eighteen analytic charged-particle segments replace the prior nested
    // per-particle field integrator while preserving visible field motion.
    let numParticles = 18;
    var particleEnergy = 0.0;
    for (var i: i32 = 0; i < numParticles; i++) {
        let fi = f32(i);
        let dipoleIndex = i % numDipoles;
        let fd = f32(dipoleIndex);
        let orbitAngle = fd * 1.256 + t * 0.05;
        let orbitDistance = 0.3 + sin(t * 0.1 + fd) * 0.1;
        let dipolePos = vec2<f32>(cos(orbitAngle), sin(orbitAngle)) * orbitDistance;
        let momentAngle = t * 0.2 + fd * 0.5;
        let moment = vec2<f32>(cos(momentAngle), sin(momentAngle));
        let radius = 0.16 + hash21(vec2<f32>(fi, 3.7)) * 0.58;
        let phase = fract(t * 0.2336 + (particleSpeed - 1.46) * 0.2 + bass * 0.15 + fi * 0.117);
        let particlePos = particleOnFieldLine(phase, dipolePos, moment, radius);
        let flow = dipoleField(particlePos, dipolePos, moment, fieldStrength);
        let bMagP = length(flow);
        let flowDir = flow / max(bMagP, 0.001);
        let streakLength = 0.035 + particleSpeed * 0.035 + bass * 0.035;
        let streakDistance = sdSegment(p, particlePos - flowDir * streakLength, particlePos + flowDir * 0.012);
        let streak = exp(-streakDistance * streakDistance * 9000.0) * (0.45 + treble * 0.75);

        // Idea: cyclotron gyration. The charge circles B; the helix tightens where |B| is strong.
        let gyroR = 0.028 / (0.45 + bMagP);
        let perp = vec2<f32>(-flowDir.y, flowDir.x);
        let omega = 8.84 * (0.6 + bMagP);
        var helix = 0.0;
        var prevNode = particlePos;
        for (var s: i32 = 0; s < 4; s = s + 1) {
            let sp = fract(phase + (f32(s) - 1.5) * 0.018);
            let posS = particleOnFieldLine(sp, dipolePos, moment, radius);
            let node = posS + perp * sin(sp * 48.0 + t * omega + (particleSpeed - 1.46) * 1.5 + fi) * gyroR;
            if (s > 0) {
                let hd = sdSegment(p, prevNode, node);
                helix = max(helix, exp(-hd * hd * 16000.0));
            }
            prevNode = node;
        }

        // Idea: magnetic mirror. Parallel motion stalls where the line pinches (small r).
        let lineR = radius * sin(phase * 6.28318) * sin(phase * 6.28318);
        let mirror = exp(-lineR * 4.5);
        let mirrored = (streak + helix * (0.55 + treble * 0.35)) * (1.0 + mirror * 1.6);
        let streakCol = mix(vec3<f32>(1.0, 0.45, 0.18), vec3<f32>(0.25, 0.8, 1.4), fract(fi * 0.37));
        col += streakCol * mirrored;
        col += vec3<f32>(0.95, 0.85, 1.0) * mirror * helix * 0.8;
        particleEnergy = max(particleEnergy, mirrored);
    }

    // Clicks emit fast coronal-mass wavefronts through the magnetosphere.
    var cmePulse = 0.0;
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = t - ripple.z;
        if (age >= 0.0 && age < 1.5) {
            let delta = (uv - genRippleUv(i)) * vec2<f32>(aspect, 1.0) * 2.0;
            cmePulse = max(cmePulse, exp(-abs(length(delta) - age * 0.75) * 58.0) * exp(-age * 1.7));
        }
    }
    col += vec3<f32>(0.55, 0.3, 1.25) * cmePulse * (0.65 + bass * 0.8);
    
    // Field strength visualization (subtle background)
    let fieldMag = length(totalField);
    let bgCol = vec3<f32>(0.05, 0.05, 0.1) * (1.0 + fieldMag * 0.1);
    col = col + bgCol * (1.0 - clamp(length(col), 0.0, 1.0));
    
    // ── IDEA 1: iron filings chained along B ──
    let lic = ironFilingLIC(p, totalField, t, numDipoles, fieldStrength, mousePos, mouseStrength, trailLength, 0.0);
    let filings = smoothstep(0.5, 0.78, lic) * clamp(log(1.0 + fieldMag) * 0.35, 0.0, 1.0);
    col += vec3<f32>(0.42, 0.46, 0.55) * filings * (0.35 + mids * 0.25);

    // ── Idea: strength in the filings ──
    // The chains show which way B points; colour now shows how strong it is, and
    // contours of |B| walk outward through the gaps between them.
    if (mids > 0.0) {
        let strengthGate = smoothstep(0.0, 0.6, mids);
        let lb = log2(1.0 + fieldMag);
        let s = smoothstep(0.7, 4.2, lb);
        let cool = mix(vec3<f32>(0.3, 0.18, 1.15), vec3<f32>(0.15, 0.95, 1.1), smoothstep(0.0, 0.5, s));
        let tint = mix(cool, vec3<f32>(1.6, 0.95, 0.25), smoothstep(0.45, 1.0, s));
        let band = (fract(lb * 1.7 + t * 0.13) - 0.5) / 0.08;
        let open = 1.0 - smoothstep(3.6, 5.2, lb);   // leave the white cores alone
        col *= 1.0 - strengthGate * 0.2 * exp(-band * band) * (1.0 - filings) * open;
        col = mix(col, tint, strengthGate * 0.8 * filings * open);
    }

    // ── Idea: separator lines — drawing ──
    // The X-point's arms carried on to where they really go, with beads running out.
    var sepLight = 0.0;
    if (sepGate > 0.0) {
        for (var b = 0u; b < 4u; b++) {
            let span = wgSepSpan[b];
            if (span.y <= span.x) { continue; }
            var near = 1e5;
            var arc = 0.0;
            for (var k = span.x; k < span.y; k++) {
                let n0 = wgSep[b * SEP_NODES + k - 1u];
                let n1 = wgSep[b * SEP_NODES + k];
                let ba = n1.xy - n0.xy;
                let h = clamp(dot(p - n0.xy, ba) / max(dot(ba, ba), 1e-8), 0.0, 1.0);
                let d = length(p - n0.xy - ba * h);
                if (d < near) { near = d; arc = mix(n0.z, n1.z, h); }
            }
            let fade = wgSepFade[b] * sepGate * exp(-arc * 0.45);
            let bead = pow(0.5 + 0.5 * cos(arc * 26.0 - t * 5.0), 8.0);
            let line = exp(-near * near * 42000.0) * (0.55 + bead * 0.9) + exp(-near * near * 3600.0) * bead * 0.35;
            col *= 1.0 - exp(-near * near * 2600.0) * 0.45 * fade;
            col += select(vec3<f32>(0.45, 1.15, 1.35), vec3<f32>(1.4, 0.6, 1.25), b < 2u) * line * fade * 1.5;
            sepLight = max(sepLight, line * fade);
        }
    }

    // ── IDEA 2: magnetic reconnection X-point flash ──
    // Newton step to the nearest null: δ = −J⁻¹B. Where opposing fields (the
    // mouse source vs. the orbiting dipoles) cancel, det J < 0 marks an X-type
    // saddle. A hot core flashes at the null and light runs along the two
    // separatrices (eigen-directions of the symmetric Jacobian).
    let jh = 0.004;
    let Bx = totalFieldAt(p + vec2<f32>(jh, 0.0), t, numDipoles, fieldStrength, mousePos, mouseStrength);
    let By = totalFieldAt(p + vec2<f32>(0.0, jh), t, numDipoles, fieldStrength, mousePos, mouseStrength);
    let B0n = totalFieldAt(p, t, numDipoles, fieldStrength, mousePos, mouseStrength);
    let ja = (Bx.x - B0n.x) / jh;
    let jb = (By.x - B0n.x) / jh;
    let jc = (Bx.y - B0n.y) / jh;
    let jd = (By.y - B0n.y) / jh;
    let detJ = ja * jd - jb * jc;
    let safeDet = select(-1e-6, detJ, abs(detJ) > 1e-6);
    let delta = -vec2<f32>(jd * B0n.x - jb * B0n.y, -jc * B0n.x + ja * B0n.y) / safeDet;
    let deltaLen = length(delta);
    let isSaddle = select(0.0, 1.0, detJ < 0.0);
    let clearOfCores = smoothstep(0.25, 0.1, deltaLen / max(B0n.z, 0.001));
    let sepAngle = 0.5 * atan2(0.5 * (jb + jc), 0.5 * (ja - jd));
    let e1 = vec2<f32>(cos(sepAngle), sin(sepAngle));
    let e2 = vec2<f32>(-e1.y, e1.x);
    let armDist = min(abs(dot(delta, e1)), abs(dot(delta, e2)));
    let reconnectRate = 0.55 + 0.45 * sin(t * 5.92 + (particleSpeed - 1.46) * 1.4 + treble * 1.2);
    let xGate = isSaddle * clearOfCores * (0.35 + u.zoom_config.w * 0.9 + bass * 0.5) * reconnectRate;
    let xCore = exp(-deltaLen * deltaLen * 1400.0);
    let xArms = exp(-armDist * armDist * 26000.0) * exp(-deltaLen * 11.0);
    let xFlash = clamp(xGate * (xCore + xArms * 0.6), 0.0, 3.0);
    col += (vec3<f32>(1.3, 0.75, 1.5) * xCore + vec3<f32>(0.6, 1.1, 1.4) * xArms * 0.6) * xGate;

    // Field-advected, bounded auroral history.
    let fieldDir = totalField / max(length(totalField), 0.001);
    let historyVelocity = fieldDir * (2.0 + particleSpeed * 2.5 + bass * 2.0);
    let coord = vec2<i32>(global_id.xy);
    let maxCoord = vec2<i32>(max(i32(resolution.x) - 1, 0), max(i32(resolution.y) - 1, 0));
    let historyCoord = clamp(coord - vec2<i32>(historyVelocity), vec2<i32>(0), maxCoord);
    let history = textureLoad(dataTextureC, historyCoord, 0).rgb;  // display-space (ACES) history from A
    col = clamp(col + history * clamp(trailLength * 0.42, 0.16, 0.4), vec3<f32>(0.0), vec3<f32>(5.0));
    
    // Vignette
    let vignette = 1.0 - length(uv - 0.5) * 0.5;
    col *= vignette;
    
    let alpha = clamp(lineEnergy * 0.7 + particleEnergy * 0.5 + mouseHalo * 0.3 + cmePulse * 0.32 + filings * 0.25 + xFlash * 0.4 + sepLight * 0.4, 0.03, 0.97);
    let depth = clamp(lineEnergy * 0.48 + particleEnergy * 0.35 + fieldMag * 0.025 + filings * 0.1 + xFlash * 0.2, 0.0, 1.0);
    let finalColor = vec4<f32>(acesToneMap(col * (1.15 + bass * 0.2)), alpha);
    textureStore(writeTexture, coord, finalColor);
    textureStore(dataTextureA, coord, finalColor);
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
