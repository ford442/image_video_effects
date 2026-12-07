// ═══════════════════════════════════════════════════════════════════
//  Sentient Holographic Neuro-Lace Matrix
//  Category: generative
//  Features: raymarching, audio-reactive, mouse-driven, held-drag, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-10-10, 2026-11-08, 2026-11-29, 2026-12-07
//  Ideas: breathing lace wave (bass-driven thickness swell travelling down the flight axis); bioluminescent depth fog (step-count-lit haze); held-mouse neuron bloom (camera-borne pull node with glow); re-entrant synaptic vortex loops; myelin-like conduction bead trains; cybernetic grid scanning line; data corruption block glitches; scan-lit lace with trailing wake (the grid scan line lights the strands it sweeps); saltatory conduction with refractory tail (beads hop between myelin internodes); neurite filigree (a finer gyroid traces a thread network on the membrane, lit by the bead trains); fenestrated membrane (Beer-Lambert see-through windows between threads show the next lace layer, §12.2F); Hebbian potentiation trace (C read: bead excitation kept in A.a, reprojected into last frame's camera, leaves a fading gold glow on strands a spike just crossed); rainbow-hologram highlights (glints split into a spectrum by vertical reflection angle)
//  A packing: A.rgb = ACES display RGB without the gold Hebbian trace (writeTexture rgb adds it); A.a = -12 - (bead excitation E, 0..2) = Hebbian trace history (C.a in [-14.1, -11.99] = ours). writeTexture alpha = fogged lace coverage raised by node glow, unchanged.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Complexity, y=ColorShift, z=GrowthSpeed, w=Specular

const MAX_STEPS: i32 = 120;
const SURF_DIST: f32 = 0.001;
const MAX_DIST: f32 = 40.0;        // fog reaches ~95% here, so no distance moiré
const PULL_R: f32 = 2.0;           // HEAD pull radius
const PULL_DEPTH: f32 = 3.5;       // pull node rides this far ahead of the camera (> PULL_R: camera never warped)
const FOG_DENSITY: f32 = 0.075;
const GYROID_LIP: f32 = 1.7320508; // max |grad g| per unit scale (numpy-verified)

// Rotation matrix
fn rot(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

// ── Idea 13: rainbow-hologram highlights ─────────────────────────────────────
// A rainbow (Benton) hologram throws white light into a spectrum fanned out vertically, so
// the hue of a glint is set by the vertical angle it leaves at. x = 0 violet .. 1 red; a
// violet-green-red fan of roughly even luma.
fn spectrumRGB(x: f32) -> vec3<f32> {
    // violet -> green -> red fan from two linear ramps (a handful of MADs per pixel)
    let lo = mix(vec3<f32>(0.55, 0.25, 1.35), vec3<f32>(0.2, 1.3, 0.45), clamp(x * 2.0, 0.0, 1.0));
    return mix(lo, vec3<f32>(1.45, 0.35, 0.15), clamp(x * 2.0 - 1.0, 0.0, 1.0));
}

fn acesFilm(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Lattice coordinate of a world point: xyz = warped, offset gyroid coordinate, w = Lipschitz
// bound of the pointer warp. Shared by the distance field, the surface and the second layer.
// pull.xyz = camera-relative pull node, pull.w = pull strength (0.5 hover as HEAD, 1.0 held)
fn laceQ(p_in: vec3<f32>, pull: vec4<f32>) -> vec4<f32> {
    var p = p_in;

    // Mouse distortion: pull strands towards the node. Smooth radial gather so the
    // warp stays Lipschitz (<= 1 + w) and the distance is divided by that bound.
    var lip = 1.0;
    let toM = p - pull.xyz;
    let r2 = dot(toM, toM) / (PULL_R * PULL_R);
    if (r2 < 1.0) {
        let fall = (1.0 - r2) * (1.0 - r2);
        p = pull.xyz + toM * (1.0 + pull.w * fall);
        lip = 1.0 + pull.w;
    }

    // Gyroid-like intertwined lattice. The gyroid is already periodic, so HEAD's
    // fract() repeat (spacing 2 vs period 2pi/scale -> seams) is dropped. The y offset
    // puts the flight axis (x=0, y=0) on the channel line where g == 1 exactly.
    let scale = u.zoom_params.x * 2.0 + 1.0;
    let q = p + vec3<f32>(0.0, 1.5707963 / scale, 0.0);
    return vec4<f32>(q, lip);
}

// Idea 1 — breathing lace wave: HEAD's pulse term, now a thickness swell whose
// crests roll away down the flight axis (-z, faster than the camera); bass fattens them.
fn laceThick(qz: f32) -> f32 {
    // Audio reactivity (plasmaBuffer[0].x = bass)
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let wave = 0.5 + 0.5 * sin(qz * 0.9 + u.config.x * u.zoom_params.z * 2.0);
    return 0.3 + (0.06 + 0.3 * bass) * wave;
}

// Distance estimator for the neuro-lace.
fn map(p: vec3<f32>, pull: vec4<f32>) -> f32 {
    let lq = laceQ(p, pull);
    let q = lq.xyz;
    let scale = u.zoom_params.x * 2.0 + 1.0;
    let g = dot(sin(q * scale), cos(q.zxy * scale));

    // Thin lace sheet |g| < thick, scaled by the gyroid + wave gradient bound
    let d = (abs(g) - laceThick(q.z)) / (scale * GYROID_LIP + 0.17);
    return d / lq.w;
}

// ── Idea 10: neurite filigree ──────────────────────────────────────────────
// Neural lace is a net, not a skin. A second gyroid at three times the lattice
// frequency cuts the membrane along thread-like curves. Returns the world-space
// distance (approx.) to the nearest thread. s, c = sine / cosine of the 1x lattice:
// the triple-angle identities give the 3x gyroid without further trigonometry.
fn filigreeDist(s: vec3<f32>, c: vec3<f32>, scale: f32) -> f32 {
    let s3 = s * (3.0 - 4.0 * s * s);
    let c3 = c * (4.0 * c * c - 3.0);
    return abs(s3.x * c3.z + s3.y * c3.x + s3.z * c3.y) / (scale * 4.2);
}

struct Surface {
    n: vec3<f32>,     // unit normal
    fd: f32,          // distance to the nearest neurite thread
    qz: f32,          // lattice z, for the sheet thickness
}

// Surface normal from the analytic gradient of the sheet function |g| - thick: one sine /
// cosine pair instead of three more map() calls. The pointer warp's Jacobian is
// J = (1 + w * fall) I + b * m m^T (symmetric). The 1 / lip factor does not turn the
// normal on the surface, where the distance is zero.
// RESCUE 2026-11-29: HEAD's finite differences straddled the jump of that factor at the
// pull sphere's edge and drew a dotted ring there; the analytic gradient has no jump.
fn getSurface(p: vec3<f32>, pull: vec4<f32>) -> Surface {
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let q = laceQ(p, pull).xyz;
    let scale = u.zoom_params.x * 2.0 + 1.0;
    let sq = sin(q * scale);
    let cq = cos(q * scale);
    let g = sq.x * cq.z + sq.y * cq.x + sq.z * cq.y;
    let gradG = vec3<f32>(cq.x * cq.z - sq.y * sq.x, cq.y * cq.x - sq.z * sq.y, cq.z * cq.y - sq.x * sq.z);
    var v = gradG * (scale * select(-1.0, 1.0, g >= 0.0));
    v.z -= (0.06 + 0.3 * bass) * 0.45 * cos(q.z * 0.9 + u.config.x * u.zoom_params.z * 2.0);   // d thick / dz
    let m = p - pull.xyz;
    let r2 = dot(m, m) / (PULL_R * PULL_R);
    if (r2 < 1.0) {
        let k = 1.0 - r2;
        v = v * (1.0 + pull.w * k * k) - m * (4.0 * pull.w * k / (PULL_R * PULL_R) * dot(m, v));
    }
    return Surface(normalize(v), filigreeDist(sq, cq, scale), q.z);
}

// One sample of the lace behind: x = sheet function, y = shading, z = thread coverage.
fn backTap(q: vec3<f32>, scale: f32, thick: f32) -> vec3<f32> {
    let sq = sin(q * scale);
    let cq = cos(q * scale);
    let g = sq.x * cq.z + sq.y * cq.x + sq.z * cq.y;
    let grad = vec3<f32>(cq.x * cq.z - sq.y * sq.x, cq.y * cq.x - sq.z * sq.y, cq.z * cq.y - sq.x * sq.z);
    // soft sign: the sheet normal flips across g = 0, and a hard sign() would print that
    // mid-surface as an edge on samples that land inside the sheet
    let facing = dot(grad, normalize(vec3<f32>(1.0, 1.0, -1.0))) * inverseSqrt(max(dot(grad, grad), 1e-4)) * clamp(g * 5.0, -1.0, 1.0);
    let thread = 1.0 - smoothstep(0.02, 0.09, filigreeDist(sq, cq, scale));
    return vec3<f32>(abs(g) - thick, 0.12 + 0.75 * max(facing, 0.0), thread);
}

// Main compute shader
@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let dimensions = textureDimensions(writeTexture);
    if (id.x >= dimensions.x || id.y >= dimensions.y) {
        return;
    }

    let res = vec2<f32>(dimensions);
    let uv = (vec2<f32>(id.xy) - 0.5 * res) / res.y;
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);

    // Camera setup (screen y grows downward -> flip for a y-up scene)
    let ro = vec3<f32>(0.0, 0.0, -3.0 - u.config.x * u.zoom_params.z * 0.5);
    let rd = normalize(vec3<f32>(uv.x, -uv.y, 1.0));

    // Idea 3 — held-mouse neuron bloom: the pull node sits under the cursor, PULL_DEPTH
    // ahead of the camera, so it travels with the flight instead of receding.
    // Idea 2: data corruption block glitches (shift UV periodically)
    let glitch = step(0.98, fract(u.config.x * 5.0 + uv.y * 10.0)) * 0.1 * step(0.9, fract(u.config.x * 12.0));
    // RESCUE 2026-11-29: Generative present puts storage row 0 at the screen bottom, so the
    // pointer's rd.y is (mouse.y - 0.5); HEAD's (0.5 - mouse.y) mirrored the node vertically.
    let mUv = vec2<f32>((u.zoom_config.y - 0.5) * res.x / res.y, u.zoom_config.z - 0.5) + vec2<f32>(glitch, 0.0);
    
    let held = select(0.0, 1.0, u.zoom_config.w > 0.5);
    let pullC = ro + normalize(vec3<f32>(mUv, 1.0)) * PULL_DEPTH;
    let pull = vec4<f32>(pullC, 0.5 + 0.5 * held);

    var p = ro;
    var t = 0.0;
    var steps: i32 = 0;
    var hit = false;
    var dHit = 0.0;      // map() at the hit point, reused by the bead strand mask

    for (var i = 0; i < MAX_STEPS; i++) {
        p = ro + rd * t;
        let d = map(p, pull);
        steps = i;
        if (d < SURF_DIST * (1.0 + t)) {
            hit = true;
            dHit = d;
            break;
        }
        if (t > MAX_DIST) {
            break;
        }
        t += d;
    }

    let colorShift = u.zoom_params.y;
    let baseColor = vec3<f32>(0.1, 0.5 + colorShift * 0.5, 0.8 - colorShift * 0.3);
    let nodeCol = mix(baseColor, vec3<f32>(0.85, 1.0, 1.0), 0.6);

    var col = vec3<f32>(0.0);
    var laceLit = 0.0;   // lit-lace term (diffuse * step-AO + spec) reused by the scan-lit lace
    var windowT = 0.0;   // Idea 11: fraction of the lace behind that shows through this pixel
    var beadExcite = 0.0; // Idea 12: bead light on the strand at this hit, 0..2
    var pixPrev = vec2<i32>(-1); // Idea 12: this hit in last frame's camera (x < 0 = none)

    if (hit) {
        let surf = getSurface(p, pull);
        let n = surf.n;
        let lightDir = normalize(vec3<f32>(1.0, 1.0, -1.0));
        let diff = max(dot(n, lightDir), 0.0);
        let spec = pow(max(dot(reflect(-lightDir, n), -rd), 0.0), 32.0) * u.zoom_params.w;

        // Ambient occlusion based on steps
        let ao = 1.0 - f32(steps) / f32(MAX_STEPS);

        // Idea 13: the glint keeps its strength (laceLit below still uses the scalar spec) but
        // is split into a spectrum by the vertical angle of the reflected ray.
        let rainbowX = clamp(0.5 + 0.9 * reflect(rd, n).y, 0.0, 1.0);
        col = baseColor * diff * ao + spec * (0.25 + 0.75 * spectrumRGB(rainbowX));
        laceLit = clamp(diff * ao + 0.5 * spec, 0.0, 1.0);

        // Idea 3 — the gathered lace around the held node is lit by it
        let toNode = pullC - p;
        let nodeLight = exp(-dot(toNode, toNode) * 0.7) * (0.3 + 0.7 * max(dot(n, normalize(toNode + vec3<f32>(1e-5))), 0.0));
        col += nodeCol * held * (0.5 + bass) * nodeLight;
        // Idea 4 — re-entrant synaptic vortex loops around the active node.
        let rel = p - pullC;
        let loopRing = exp(-pow((length(rel.xy) - 0.42) * 5.5, 2.0)) * exp(-rel.z * rel.z * 4.5);
        // RESCUE 2026-11-08: HEAD multiplied TIME by (5 + 3*bass), so every bass change jumped the
        // phase by tens of radians. Constant rate now; bass keeps its amplitude role below.
        let loopSpin = 0.5 + 0.5 * sin(atan2(rel.y, rel.x) * 9.0 + u.config.x * 5.0);
        col += nodeCol.brg * held * loopRing * loopSpin * (0.2 + 0.35 * bass);
        // Idea 5 — myelin-like conduction bead trains flowing down lace channels.
        // ── Idea 9: saltatory conduction with a refractory tail ───────────────────
        // A spike in a myelinated axon does not glide: it dwells under each internode and
        // hops to the next node of Ranvier, leaving a sharp front, an exponential tail and a
        // refractory (hyperpolarised) dip behind it. Same internode length (2pi/16 along z),
        // same mean speed (0.25 u/s) as HEAD's sinusoid; time quantised through a smoothstep.
        // (RESCUE: HEAD's phase was time * (4 + 2.5*bass) -> audio jumped it; rate is constant now.)
        let beadTau = u.config.x * 0.6366198;                 // 4 rad/s in cycles
        let beadHop = floor(beadTau) + smoothstep(0.55, 1.0, fract(beadTau));
        let beadLag = fract(beadHop - p.z * 2.5464791);       // cycles behind the front (16 / 2pi)
        let beads = 1.4 * smoothstep(0.0, 0.05, beadLag) * exp(-beadLag * 7.0);
        let refractory = smoothstep(0.25, 0.5, beadLag) * (1.0 - smoothstep(0.7, 0.95, beadLag));
        let strand = exp(-abs(dHit) * 60.0);
        col *= 1.0 - 0.15 * refractory * strand;
        col += vec3<f32>(1.0, 0.9, 0.55) * beads * strand * (0.1 + mids * 0.2);
        beadExcite = clamp(beads * strand, 0.0, 2.0);
        // Idea 12: reproject the hit into last frame's dolly camera (one 60 fps step back) now,
        // so only a pixel coordinate stays live until the trace is applied after ACES.
        let v = p - (ro + vec3<f32>(0.0, 0.0, u.zoom_params.z * 0.5 / 60.0));
        if (v.z > 0.05) {
            let uvPrev = vec2<f32>(v.x, -v.y) / v.z;
            pixPrev = clamp(vec2<i32>(floor(uvPrev * res.y + 0.5 * res + 0.5)),   // round: id = uv*res.y + res/2
                            vec2<i32>(0), vec2<i32>(dimensions) - vec2<i32>(1));
        }

        // ── Idea 10 (cont.): draw the threads, fading them out before they alias ──
        let ndv = clamp(abs(dot(n, rd)), 0.0, 1.0);
        let scale = u.zoom_params.x * 2.0 + 1.0;
        let pixel = t / res.y;                                   // world size of one pixel at t
        let cellPx = (1.0472 / scale) / pixel * (0.35 + 0.65 * ndv); // thread spacing in pixels
        let detail = smoothstep(4.0, 9.0, cellPx);
        let fd = surf.fd;
        let aa = max(pixel * 1.5 / max(ndv, 0.35), 0.014);
        let thread = (1.0 - smoothstep(0.018, 0.018 + aa, fd)) * detail;
        let threadCol = mix(baseColor, nodeCol, 0.65);
        col += threadCol * thread * (0.07 + 0.3 * laceLit);
        col += vec3<f32>(1.0, 0.9, 0.55) * thread * beads * (0.22 + 0.3 * mids);

        // ── Idea 11: fenestrated membrane (Beer-Lambert) ───────────────────────
        // Between the threads the membrane is thinned. Transmission falls with the
        // path length through it (thickness / |n.v|): face-on cells open onto the
        // next lace layer, grazing views stay solid.
        let cell = smoothstep(0.1 / scale, 0.22 / scale, fd);
        windowT = cell * detail * exp(-0.8 * laceThick(surf.qz) / max(ndv, 0.1));
    } else {
        // Background glow
        col = vec3<f32>(0.01, 0.02, 0.05);
    }

    // Idea 2 — bioluminescent depth fog: rays that grazed many strands (high step count)
    // light the haze in the lace colour; distant lace dissolves into it.
    let stepGlow = f32(steps) / f32(MAX_STEPS);
    let haze = vec3<f32>(0.01, 0.02, 0.05) + baseColor * (0.04 + 0.55 * stepGlow * stepGlow);
    let fog = select(1.0, 1.0 - exp(-t * FOG_DENSITY), hit);
    col = mix(col, haze, fog);

    // ── Idea 11 (cont.): what the window opens onto ──────────────────────────
    // Three fixed samples of the sheet function behind the front membrane, composited
    // front to back with soft coverage (no hits to miss, so no cut-out edges). The first
    // only tests that the ray has left the front sheet; the other two can cover. Their
    // sines give the lighting normal and the threads for free, so the back layer costs far
    // less than a second march. Written out flat: as a loop it was much slower.
    let seeThrough = windowT * (1.0 - fog) * smoothstep(0.1, 0.24, windowT * (1.0 - fog));
    if (seeThrough > 0.0) {
        let scale = u.zoom_params.x * 2.0 + 1.0;
        let ds = 1.1 / scale;
        let backThick = laceThick(laceQ(ro + rd * (t + 2.0 * ds), pull).z);
        let s1 = t + ds * 1.6;
        let s2 = t + ds * 2.6;
        let q0 = laceQ(ro + rd * (t + ds * 0.6), pull).xyz;
        let out0 = smoothstep(0.0, 0.55, abs(dot(sin(q0 * scale), cos(q0.zxy * scale))) - backThick);
        let b1 = backTap(laceQ(ro + rd * s1, pull).xyz, scale, backThick);
        let b2 = backTap(laceQ(ro + rd * s2, pull).xyz, scale, backThick);
        let w1 = smoothstep(0.65, -0.2, b1.x) * out0;
        let w2 = (1.0 - w1) * smoothstep(0.65, -0.2, b2.x) * max(out0, smoothstep(0.0, 0.55, b1.x));
        let cover = w1 + w2;
        let acc = w1 * b1.y + w2 * b2.y;
        let sAcc = w1 * s1 + w2 * s2;
        let tAcc = w1 * b1.z + w2 * b2.z;
        var behind = haze;
        if (cover > 0.001) {
            let sMean = sAcc / cover;
            let lit2 = baseColor * (acc / cover) + mix(baseColor, nodeCol, 0.65) * (tAcc / cover) * 0.22;
            behind = mix(haze, mix(lit2, haze, 1.0 - exp(-sMean * FOG_DENSITY)), cover);
        }
        col = mix(col, behind * vec3<f32>(0.8, 0.95, 1.0), seeThrough);
    }

    // Idea 3 — the neuron node itself: a glow point in the air, hidden behind nearer lace
    let tc = max(dot(pullC - ro, rd), 0.0);
    let dRay = length(ro + rd * tc - pullC);
    let nodeVis = select(1.0, 0.0, hit && t < tc);
    let nodeGlow = held * (0.6 + 0.8 * bass) * (exp(-dRay * dRay * 10.0) * 1.5 + exp(-dRay * 2.5) * 0.25) * nodeVis;
    col += nodeCol * nodeGlow;

    // Post-processing (holographic scanlines)
    col *= 0.9 + 0.1 * sin(uv.y * 100.0 + u.config.x * 5.0);
    
    // Idea 1: cybernetic grid scanning line
    let scanPhase = fract(uv.y * 2.0 - u.config.x * 1.5);
    let scanline = smoothstep(0.95, 1.0, scanPhase) * 0.5;
    // ── Idea 8: scan-lit lace with a trailing wake ────────────────────────────
    // A projector's scan line lights the volume it sweeps. Over the void the bar stays the flat
    // HEAD bar; over the lace its light is modulated by the lit-lace term (diffuse*AO + spec), so
    // it reveals strands instead of painting over them, and an exponential afterglow trails
    // behind the sweep (the bar moves down-screen, the wake is the soft side above it).
    let scanWake = exp(-(0.95 - scanPhase) * 9.0) * step(scanPhase, 0.95);
    let onLace = select(0.0, 1.0 - fog, hit);
    let laceStruct = clamp(0.25 + 1.1 * laceLit, 0.0, 1.4);
    let scanLight = scanline * mix(1.0, laceStruct, onLace) + 0.22 * scanWake * laceStruct * onLace;
    col += vec3<f32>(0.2, 0.8, 1.0) * scanLight * (1.0 + bass);

    var outCol = acesFilm(max(col, vec3<f32>(0.0)));
    let coverage = select(0.0, 1.0 - fog, hit);
    let alpha = clamp(max(coverage, nodeGlow * 0.8 + stepGlow * 0.3), 0.0, 1.0);

    // ── Idea 12: Hebbian potentiation trace (THE READ) ───────────────────────────
    // "Cells that fire together wire together": a strand a bead train has just crossed stays
    // potentiated and keeps a fading gold glow after the spike hops on. Last frame's bead
    // excitation E lives in A.a as -12 - E (window [-14.1, -11.99], so zero C, other shaders'
    // alphas and their negative keys all read as E = 0). The hit point is reprojected into last
    // frame's dolly camera (one 60 fps step back), so the trace stays on the strand while the
    // lace streams past. Deficit form: only the light the strand has lost glows, so a resting
    // train adds nothing and the loop cannot grow (E <= 2, decays x0.8 per frame). A keeps the
    // trace-free colour (the gold goes to writeTexture only), so the surface gate compares like with
    // like and a mis-reprojected tap cannot validate itself at low frame rates.
    var eNow = 0.0;
    let cleanCol = outCol;
    if (pixPrev.x >= 0 && fog < 0.5) {   // a strand half lost in the fog shows no trace: skip its history
        let prevC = textureLoad(dataTextureC, pixPrev, 0);
        // Disocclusion gate: a reprojected tap that lands on a different strand (lit edge vs
        // fogged layer behind it) differs in brightness by far more than the scanline ripple,
        // so its history is dropped instead of ghosting the silhouette.
        let lumW = vec3<f32>(0.2126, 0.7152, 0.0722);
        let lp = dot(prevC.rgb, lumW) + 0.03;
        let ln = dot(cleanCol, lumW) + 0.03;
        let lumRatio = max(lp, ln) / min(lp, ln);                 // exp(|log ratio|), no log()
        let sameSurf = 1.0 - smoothstep(1.16, 1.49, lumRatio);    // = |log| 0.15 .. 0.4
        let ePrev = select(0.0, -prevC.a - 12.0, prevC.a < -11.99 && prevC.a > -14.1) * sameSurf;
        eNow = max(beadExcite, min(ePrev, 2.0) * 0.8);
        let trace = (eNow - beadExcite) * (1.0 - fog) * (0.4 + 0.5 * mids);
        outCol = min(outCol + vec3<f32>(1.0, 0.78, 0.32) * trace, vec3<f32>(1.0));
    }
    let rgba = vec4<f32>(outCol, alpha);

    let depth = select(1.0, clamp(t / MAX_DIST, 0.0, 1.0), hit);
    textureStore(writeTexture, id.xy, rgba);
    textureStore(dataTextureA, id.xy, vec4<f32>(cleanCol, -12.0 - eNow));
    textureStore(writeDepthTexture, id.xy, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
