// ═══════════════════════════════════════════════════════════════════
//  Chromodynamic Glass Labyrinth
//  Category: generative
//  Features: audio-reactive, mouse-driven, temporal, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-10, 2026-11-08, 2026-11-28, 2026-11-30, 2026-12-06
//  Ideas: real interior march with per-channel Beer-Lambert replacing the fake dot(r_rd,1) colour; checkerboard-parity counter-rotating cells with per-cell ior and hollow radius; audio bands as wavelength (bass widens red eta, treble blue eta, mids nudge ior); Cauchy dispersion (§12.2F); Fresnel-Schlick from per-cell ior + exit-face transmittance (§12.2F); one-bounce reflection march into the neighbouring glass cell; colour-confinement flux tubes along each cube-frame edge inside the glass (one colour charge per edge axis, parity swaps the cycle, pulses run along them; read along the refracted interior rays, red and blue fringing about green); SDF-curvature bevel flash on cut edges and hole rims (§12.2E); photoelastic isochromatics from the cell's spin, spaced by Dispersion; a seed bubble skimmed by the green interior ray; gluon afterglow (single-charge flux pulses leave a fading streak in the glass, C read, §12.9 I); baryon Y-junctions (white colour-singlet glints where the three charge tubes meet at frame corners)
//  Rescue 2026-11-28: held pointer scales the folded domain, map() now returns the true world distance (was up to 1.5x over, rays stopped inside the glass)
//  Rescue 2026-11-08: camera-in-glass (on-axis ride crossed cell corners at every integer second) -> start ray marched out through the glass, Beer-Lambert tinted
//  A packing: ACES display RGBA (alpha = glass transmission coverage); C read back as display colour (Idea 9)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: .x = Structural Density, .y = Refraction Index, .z = Dispersion, .w = Chromatic Phase

const PI: f32 = 3.14159265359;

fn rot2D(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn smax(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (a - b) / k, 0.0, 1.0);
    return mix(b, a, h) + k * h * (1.0 - h);
}

// Rescue 2026-11-28: while held, warp_p() stretches the domain by 1 + (mouseY - 0.5), so a
// distance measured there is multiplied by the inverse (set once in main) to stay a true
// world distance. Exactly 1.0 when not held.
var<private> warp_inv: f32 = 1.0;

// Mouse structural warp (shared by map() and the per-cell lookup so ids agree).
fn warp_p(p_in: vec3<f32>) -> vec3<f32> {
    var p = p_in;
    if (u.zoom_config.w > 0.5) {
        let mouse_offset = (u.zoom_config.yz - vec2<f32>(0.5)) * 2.0;
        let rot_xy = rot2D(mouse_offset.x * 2.0);
        let p_xy = p.xy * rot_xy;
        p = vec3<f32>(p_xy, p.z);
        // y axis warp expansion
        p *= (1.0 + mouse_offset.y * 0.5);
    }
    return p;
}

fn cell_hash(id: vec3<f32>) -> f32 {
    return fract(sin(dot(id, vec3<f32>(127.1, 311.7, 74.7))) * 43758.5453);
}

// Idea 2: lattice cell id of a world point (same fold as map()).
fn cell_id_at(p_in: vec3<f32>) -> vec3<f32> {
    let cell_size = 4.0 / u.zoom_params.x;
    return floor(warp_p(p_in) / cell_size + 0.5);
}

fn map(p_in: vec3<f32>) -> f32 {
    // Mouse Interaction for structural warping
    var p = warp_p(p_in);

    // Spatial folding
    let s_density = u.zoom_params.x;
    let cell_size = 4.0 / s_density;
    let g = p / cell_size + 0.5;
    let id = floor(g);
    p = (fract(g) - 0.5) * cell_size;

    // Idea 2: checkerboard parity -> neighbouring cells spin in opposite directions;
    // hash(id) varies speed and the radius of the hollow.
    let h = cell_hash(id);
    let parity = select(-1.0, 1.0, fract((id.x + id.y + id.z) * 0.5) < 0.25);
    let spin = parity * (0.85 + 0.3 * h);

    let p_xz = p.xz * rot2D(u.config.x * 0.2 * spin);
    p = vec3<f32>(p_xz.x, p.y, p_xz.y);
    let p_yz = p.yz * rot2D(u.config.x * 0.15 * spin);
    p = vec3<f32>(p.x, p_yz.x, p_yz.y);

    let d_box = length(max(abs(p) - vec3<f32>(cell_size * 0.3), vec3<f32>(0.0))) - cell_size * 0.05;
    let d_sphere = length(p) - cell_size * (0.35 + 0.08 * (h - 0.5));

    // rounded intersection / subtraction
    let d = smax(d_box, -d_sphere, cell_size * 0.1);

    return d * warp_inv;
}

// `d` is map(p), which both callers' marches have already sampled.
fn get_normal(p: vec3<f32>, d: f32) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    let n = vec3<f32>(
        map(p + e.xyy) - d,
        map(p + e.yxy) - d,
        map(p + e.yyx) - d
    );
    return normalize(n);
}

fn palette(t: f32) -> vec3<f32> {
    let a = vec3<f32>(0.5, 0.5, 0.5);
    let b = vec3<f32>(0.5, 0.5, 0.5);
    let c = vec3<f32>(1.0, 1.0, 1.0);
    let d = vec3<f32>(0.263, 0.416, 0.557) + u.zoom_params.w; // Chromatic Phase
    return a + b * cos(6.28318 * (c * t + d));
}

// ── Idea 5: Fresnel-Schlick base reflectance from the (per-cell) ior ──
fn schlickF0(eta: f32) -> f32 {
    let r = (eta - 1.0) / (eta + 1.0);
    return r * r;
}

// ── Idea 6: one-bounce reflection march ──────────────────────────
// `refl` used to feed only a white spec dot. March it ≤14 steps through the
// same lattice; a hit returns the neighbouring cell's own glass tint (its
// palette colour at that spot, attenuated with distance), a miss the sky.
fn reflectLattice(p: vec3<f32>, refl: vec3<f32>, n: vec3<f32>) -> vec3<f32> {
    let o = p + n * 0.01;
    var t = 0.04;
    var hit = false;
    for (var i = 0; i < 14; i++) {
        let d = map(o + refl * t);
        if (d < 0.003) { hit = true; break; }
        t += d;
        if (t > 6.0) { break; }
    }
    let q = o + refl * t;
    let neighbour = palette(length(q) * 0.1 + u.config.x * 0.5) * 0.6 * exp(-t * 0.25);
    let sky = palette(refl.y + u.config.x * 0.1) * 0.1;
    return select(sky, neighbour, hit);
}

// ── Idea 7: colour-confinement flux tubes ────────────────────────
// The rotating frame of lattice cell `id` (same transform as map()), built once per hit.
struct Frame {
    origin: vec3<f32>,
    r_xz: mat2x2<f32>,
    r_yz: mat2x2<f32>,
};

fn cell_frame(id: vec3<f32>, h: f32) -> Frame {
    let cell_size = 4.0 / u.zoom_params.x;
    let parity = select(-1.0, 1.0, fract((id.x + id.y + id.z) * 0.5) < 0.25);
    let spin = parity * (0.85 + 0.3 * h);
    return Frame(id * cell_size, rot2D(u.config.x * 0.2 * spin), rot2D(u.config.x * 0.15 * spin));
}

fn cell_local(p_world: vec3<f32>, f: Frame) -> vec3<f32> {
    var p = warp_p(p_world) - f.origin;
    let p_xz = p.xz * f.r_xz;
    p = vec3<f32>(p_xz.x, p.y, p_xz.y);
    let p_yz = p.yz * f.r_yz;
    return vec3<f32>(p.x, p_yz.x, p_yz.y);
}

// One family of four parallel frame edges, seen end-on. Only the edge in the quadrant of
// the green interior ray's middle can come close enough to show, so the closest approach is
// found analytically on that ray a -> (bu.y, bv.y); red and blue are measured at the same
// fraction of their own exit rays, so a thin tube stays continuous and still fringes.
// sa -> sb is the coordinate along the edges. Returns (rgb glow, ray fraction).
fn edgeGlow(a: vec2<f32>, bu: vec3<f32>, bv: vec3<f32>, sa: f32, sb: f32,
            e: f32, w: f32, flow: f32) -> vec4<f32> {
    let ab = vec2<f32>(bu.y, bv.y) - a;
    let inv = 1.0 / max(dot(ab, ab), 1e-6);
    let m = a + ab * 0.5;
    let cu = select(-e, e, m.x > 0.0);
    let cv = select(-e, e, m.y > 0.0);
    let h = clamp(((cu - a.x) * ab.x + (cv - a.y) * ab.y) * inv, 0.0, 1.0);
    let tau = h;
    let eu = a.x + (bu - a.x) * tau - cu;
    let ev = a.y + (bv - a.y) * tau - cv;
    let x = vec3<f32>(1.0) / (vec3<f32>(1.0) + (eu * eu + ev * ev) / (w * w));
    let along = mix(sa, sb, tau);
    let ends = 1.0 - smoothstep(e, e * 1.2, abs(along));
    let tri = abs(fract((along / e * 7.0 - flow) * 0.15915494) * 2.0 - 1.0);
    let wave = tri * tri * (3.0 - 2.0 * tri);
    return vec4<f32>(x * x * x * (ends * (0.25 + 1.5 * wave * wave * wave)), tau);
}

// Light the three interior rays (cell-local a -> qr/qg/qb) pick up from the 12 frame edges:
// three colour charges, one per edge axis, dimmed by the same Beer-Lambert law.
fn fluxTubes(a: vec3<f32>, qr: vec3<f32>, qg: vec3<f32>, qb: vec3<f32>,
             cx: vec3<f32>, cy: vec3<f32>, cz: vec3<f32>, absorbance: vec3<f32>,
             flow: f32, footprint: f32) -> vec3<f32> {
    let cell_size = 4.0 / u.zoom_params.x;
    let e = cell_size * 0.29;
    let w0 = cell_size * 0.018;
    let w = max(w0, footprint);          // never thinner than a pixel: widen and dim instead
    let xs = vec3<f32>(qr.x, qg.x, qb.x);
    let ys = vec3<f32>(qr.y, qg.y, qb.y);
    let zs = vec3<f32>(qr.z, qg.z, qb.z);
    let gx = edgeGlow(a.yz, ys, zs, a.x, qg.x, e, w, flow);
    let gy = edgeGlow(a.zx, zs, xs, a.y, qg.y, e, w, flow + 2.094);
    let gz = edgeGlow(a.xy, xs, ys, a.z, qg.z, e, w, flow + 4.189);
    let kx = absorbance * gx.w;
    let ky = absorbance * gy.w;
    let kz = absorbance * gz.w;
    let lit = cx * gx.rgb / (1.0 + kx * (1.0 + 0.6 * kx))
            + cy * gy.rgb / (1.0 + ky * (1.0 + 0.6 * ky))
            + cz * gz.rgb / (1.0 + kz * (1.0 + 0.6 * kz));
    return lit * (w0 / w);
}

// ── Idea 8: SDF curvature (§12.2E). Hole rims and bevels bend across the direction that
// leads back toward the cell centre, so one tap along that tangent measures the curvature
// that matters: on the surface the gradient has no tangential part. d0 is the march's own
// sample at the hit; scaled by cell size so a bevel reads the same at any density.
fn curvature(p: vec3<f32>, n: vec3<f32>, centre: vec3<f32>, d0: f32) -> f32 {
    let cell_size = 4.0 / u.zoom_params.x;
    let e = cell_size * 0.016;
    let inward = centre - warp_p(p);
    let across = inward - n * dot(inward, n);
    let t1 = across / max(length(across), 1e-4);   // zero on a face centre -> curvature 0
    return 2.0 * (map(p + t1 * e) - d0) / (e * e) * cell_size;
}

// Idea 1: march INSIDE the glass for one wavelength. Returns (exit-direction
// phase for the palette lookup, interior path length). Inside, -map() is the
// distance to the nearest wall; rays that hit total internal reflection leave
// along the mirror direction.
// Returns (exit-direction phase, interior path length, exit-face transmittance) and the
// exit point q for Idea 7.
struct Inner {
    v: vec3<f32>,
    q: vec3<f32>,
};

fn interior(p: vec3<f32>, rd: vec3<f32>, n: vec3<f32>, eta: f32) -> Inner {
    var r = refract(rd, n, 1.0 / eta);
    if (dot(r, r) < 0.5) { r = reflect(rd, n); }
    var t = 0.03;
    var di = 0.0;
    var onWall = false;
    for (var i = 0; i < 12; i++) {
        di = -map(p + r * t);
        if (di < 0.002) { onWall = true; break; }
        t += max(di, 0.01);
    }
    let q = p + r * t;
    if (!onWall) { di = -map(q); }
    let n_out = get_normal(q, -di);
    var e = refract(r, -n_out, eta);
    let tir = dot(e, e) < 0.5;
    if (tir) { e = reflect(r, -n_out); }
    // ── Idea 5b: exit-face transmittance — glass->air Schlick (angle in glass,
    // same F0 as the entry face); total internal reflection passes only a
    // fraction of the light on.
    let cosIn = clamp(dot(r, n_out), 0.0, 1.0);
    let f0 = schlickF0(eta);
    let fExit = f0 + (1.0 - f0) * pow(1.0 - cosIn, 5.0);
    return Inner(vec3<f32>(dot(e, vec3<f32>(1.0)), t, select(1.0 - fExit, 0.4, tir)), q);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let dims = u.config.zw;
    if (f32(id.x) >= dims.x || f32(id.y) >= dims.y) {
        return;
    }

    let uv = (vec2<f32>(id.xy) - 0.5 * dims) / dims.y;
    warp_inv = select(1.0, 1.0 / max(0.5 + u.zoom_config.z, 0.25), u.zoom_config.w > 0.5);

    // Audio reactivity
    let audio_val = plasmaBuffer[0].x;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    var ro = vec3<f32>(0.0, 0.0, -3.0 + u.config.x * 2.0);
    var rd = normalize(vec3<f32>(uv, 1.0));

    // Mouse Interaction for perspective
    if (u.zoom_config.w > 0.5) {
        let mouse_offset = (u.zoom_config.yz - vec2<f32>(0.5)) * 2.0;
        let rd_xz = rd.xz * rot2D(-mouse_offset.x * PI);
        rd = vec3<f32>(rd_xz.x, rd.y, rd_xz.y);
        let rd_yz = rd.yz * rot2D(-mouse_offset.y * PI * 0.5);
        rd = vec3<f32>(rd.x, rd_yz.x, rd_yz.y);
    }

    // Rescue: camera-in-glass. The on-axis ride crosses a cell boundary at every
    // integer second (ro.z odd) where rotating cube corners (reach r=1.21) hold
    // the camera point (r=1): map(ro)<0 and every ray hit at t~0 -> one flat
    // colour. March out through the glass first and tint by the path (same
    // Beer-Lambert form as the interior march).
    // The ride also passes within ~0.2 of a corner at every boundary (a smooth
    // wall-in-face frame): a soft near plane opens only when the camera is that
    // close, so the lattice beyond is visible instead.
    let camClear = map(ro);
    var t = 0.8 * (1.0 - smoothstep(0.05, 0.5, camClear));
    var camPath = 0.0;
    // `d` always holds map() at the current t, so no point is sampled twice.
    var d = camClear;
    if (t > 0.0) { d = map(ro + rd * t); }
    for (var k = 0; k < 20; k++) {
        if (d > 0.01) { break; }
        let stepIn = max(-d, 0.02);
        t += stepIn;
        camPath += stepIn;
        d = map(ro + rd * t);
    }
    let camSigma = (vec3<f32>(1.0) - palette(length(ro) * 0.1 + u.config.x * 0.5)) * 0.9 + vec3<f32>(0.08);
    let camTrans = exp(-camSigma * camPath);
    var hit = false;
    var steps_taken: i32 = 0;

    for (var i = 0; i < 100; i++) {
        if (d < 0.001) {
            hit = true;
            steps_taken = i;
            break;
        }
        if (t > 20.0) {
            break;
        }
        t += d * 0.8;
        d = map(ro + rd * t);
    }

    var color = vec3<f32>(0.0);
    var depth = 1.0;
    var transmission = 0.0;

    if (hit) {
        let p = ro + rd * t;
        let n = get_normal(p, d);
        let v = -rd;

        // Idea 2: per-cell ior from hash(id)
        let cid = cell_id_at(p - n * 0.01);
        let cell_h = cell_hash(cid);
        // Idea 3: bands as wavelength - mids nudge ior, bass widens the red
        // eta spread, treble widens the blue spread.
        let ior = u.zoom_params.y * (1.0 + 0.10 * (cell_h - 0.5)) + mids * 0.12;
        let dispersion = u.zoom_params.z;
        // ── Idea 4: Cauchy dispersion (§12.2F). n(λ) = A + B/λ² at 650/550/450 nm:
        // (1/λ² − 1/λg²) = −0.94 (R), +1.63 (B); /1.286 keeps the mean spread equal
        // to the old symmetric ±dispersion, so the slider keeps its role but blue
        // now separates 1.7x further than red, like real glass.
        let eta_r = max(ior - dispersion * 0.73 * (1.0 + bass * 1.5), 1.01);
        let eta_g = max(ior, 1.01);
        let eta_b = max(ior + dispersion * 1.27 * (1.0 + treble * 1.5), 1.01);

        // ── Idea 5: Fresnel-Schlick (§12.2F), F0 = ((n-1)/(n+1))^2 from this cell's ior —
        // denser glass is a stronger mirror; replaces the F0=0 (1-cos)^3 stand-in.
        let f0 = schlickF0(max(ior, 1.0));
        let fresnel = f0 + (1.0 - f0) * pow(clamp(1.0 - max(dot(n, v), 0.0), 0.0, 1.0), 5.0);

        let refl = reflect(rd, n);

        let mat_color = palette(length(p) * 0.1 + u.config.x * 0.5);

        // Caustic highlight approx
        let spec = pow(max(dot(refl, normalize(vec3<f32>(1.0, 1.0, -1.0))), 0.0), 32.0);

        // Audio bump
        let audio_bump = audio_val * 0.5 * max(0.0, dot(n, vec3<f32>(0.0, 1.0, 0.0)));

        // Idea 1: real interior march per wavelength + Beer-Lambert absorption
        // (dyed by the palette tint) instead of palette(dot(refracted,1)).
        let inR = interior(p, rd, n, eta_r);
        let inG = interior(p, rd, n, eta_g);
        let inB = interior(p, rd, n, eta_b);
        let ir = inR.v;
        let ig = inG.v;
        let ib = inB.v;
        let sigma = (vec3<f32>(1.0) - mat_color) * 0.9 + vec3<f32>(0.08);
        let trans = vec3<f32>(exp(-sigma.x * ir.y) * ir.z, exp(-sigma.y * ig.y) * ig.z, exp(-sigma.z * ib.y) * ib.z);
        let refr_color = vec3<f32>(palette(ir.x).r, palette(ig.x).g, palette(ib.x).b) * trans;

        let reflCol = reflectLattice(p, refl, n);
        color = mix(refr_color * mat_color, reflCol + vec3<f32>(1.0) * spec + audio_bump, fresnel);
        transmission = clamp((trans.x + trans.y + trans.z) / 3.0, 0.0, 1.0) * (1.0 - fresnel);

        // ── Idea 7: the flux tubes seen through the glass; each channel reads its own
        // refracted ray, so Refraction Index shifts them and Dispersion fringes them.
        let footprint = t / dims.y;
        let frame = cell_frame(cid, cell_h);
        let even = fract((cid.x + cid.y + cid.z) * 0.5) < 0.25;
        let flow = u.config.x * select(-3.0, 3.0, even);
        let red = vec3<f32>(1.0, 0.1, 0.06);
        let green = vec3<f32>(0.08, 1.0, 0.22);
        let blue = vec3<f32>(0.1, 0.28, 1.0);
        // parity swaps the colour cycle (charge <-> anticharge neighbours)
        let cy = select(blue, green, even);
        let cz = select(green, blue, even);
        let flux = fluxTubes(cell_local(p, frame),
            cell_local(inR.q, frame), cell_local(inG.q, frame), cell_local(inB.q, frame),
            red, cy, cz, sigma * vec3<f32>(ir.y, ig.y, ib.y), flow, footprint);
        // screen-like: the tubes read in the dark glass and do not bleach the bright bands
        let room = 1.0 - clamp(dot(color, vec3<f32>(0.299, 0.587, 0.114)), 0.0, 0.8);
        color += flux * (1.0 - fresnel) * room * (0.7 + mids * 1.2);

        // ── Idea 8: polished cut edges. Convex bevels and hole rims (high curvature) flash
        // along the existing reflection vector; the >35 gate drops cell-boundary jumps.
        let kappa = curvature(p, n, cid * (4.0 / u.zoom_params.x), d);
        let bevel = smoothstep(7.0, 22.0, kappa) * (1.0 - smoothstep(35.0, 48.0, kappa));
        let flash = pow(max(dot(refl, normalize(vec3<f32>(-0.6, 0.7, -0.4))), 0.0), 6.0);
        let tint = mix(vec3<f32>(1.0), palette(dot(refl, vec3<f32>(0.35, 0.5, 0.2)) + u.config.x * 0.1), 0.6);
        color += tint * bevel * (0.025 + 1.0 * flash + 0.4 * fresnel) * (1.0 + treble * 0.8);

        // ── Idea (2026-11-30): photoelastic fringes. Neighbouring cells already
        // spin against each other; that stress paints isochromatics. Dispersion
        // sets how fast the colours repeat, the way wavelength does in a real model.
        let face = cell_local(p, frame);
        let strain = length(face.xz);
        let iso = 0.5 + 0.5 * sin(strain * (6.0 + dispersion * 30.0) - flow * 0.2);
        let fringe = vec3<f32>(iso, 0.32 + 0.45 * (1.0 - iso), 0.45 + 0.55 * sin(strain * 9.0 + 1.2));
        color = mix(color, color * fringe * 1.7, 0.22 * (1.0 - fresnel));

        // ── Idea (2026-11-30): seed bubble. Poured glass traps one inclusion
        // in the hashed half of the cells. The green interior ray already
        // runs from the entry to the exit; a skim of that segment is the ring.
        let aLoc = face;
        let bLoc = cell_local(inG.q, frame);
        let bubC = vec3<f32>((cell_h - 0.5) * 0.4, (fract(cell_h * 7.1) - 0.5) * 0.35, (fract(cell_h * 13.7) - 0.5) * 0.35);
        let seg = bLoc - aLoc;
        let alongB = clamp(dot(bubC - aLoc, seg) / max(dot(seg, seg), 1e-4), 0.0, 1.0);
        let missB = length(aLoc + seg * alongB - bubC);
        let inclusion = exp(-abs(missB - 0.05) * 34.0) * step(0.62, cell_h);
        color += vec3<f32>(0.86, 0.95, 1.0) * inclusion * (0.2 + fresnel) * (1.0 - fresnel * 0.5);

        // ── Idea 10: baryon Y-junctions. At every frame corner the three charge tubes (R, G, B)
        // meet and sum to a colour singlet: a white glint where the green interior ray passes
        // closest to the corner nearest its middle (analytic, like edgeGlow), dimmed by the same
        // Beer-Lambert path and pulsing with this cell's flow phase.
        let eJ = (4.0 / u.zoom_params.x) * 0.29;
        let midJ = aLoc + seg * 0.5;
        let cornerJ = select(vec3<f32>(-eJ), vec3<f32>(eJ), midJ > vec3<f32>(0.0));
        let hJ = clamp(dot(cornerJ - aLoc, seg) / max(dot(seg, seg), 1e-4), 0.0, 1.0);
        let dJ = length(aLoc + seg * hJ - cornerJ) / max(eJ * 0.13, footprint);
        let jGlow = 1.0 / (1.0 + dJ * dJ);
        let jPulse = 0.55 + 0.45 * sin(flow * 0.5 + cell_h * 6.2832);
        color += vec3<f32>(1.0, 0.97, 0.92) * jGlow * jGlow * jPulse * exp(-sigma.y * ig.y * hJ)
               * (1.0 - fresnel) * (0.9 + mids);

        // AO
        let ao = 1.0 - f32(steps_taken) / 100.0;
        color *= ao;

        depth = clamp(t / 20.0, 0.0, 1.0);
    } else {
        color = palette(rd.y + u.config.x * 0.1) * 0.1;
    }

    // ACES on display RGB; alpha = coverage (opaque at grazing/dense glass,
    // clearer where light transmits, faint for open sky).
    let alpha = select(0.3, clamp(1.0 - 0.45 * transmission, 0.55, 1.0), hit);
    var display = acesToneMap(max(color * camTrans, vec3<f32>(0.0)));

    // ── Idea 9: gluon afterglow (§12.9 I chroma-preserving decay). The flux tubes are pure
    // single-charge pulses racing along the edges; the glass holds their light for a moment,
    // so a pulse leaves a fading streak of its own colour. Display space (C = last frame's A,
    // ACES display RGB): only one-channel-dominant history survives the purity gate, max()
    // keeps a static picture unchanged, gain 0.84 < 1 cannot run away, zero C is a no-op.
    let prev = textureLoad(dataTextureC, vec2<i32>(id.xy), 0).rgb;
    let pMax = max(prev.r, max(prev.g, prev.b));
    let pMid = prev.r + prev.g + prev.b - pMax - min(prev.r, min(prev.g, prev.b));
    let purity = smoothstep(0.42, 0.75, (pMax - pMid) / max(pMax, 1e-3)) * smoothstep(0.05, 0.2, pMax);
    display = max(display, clamp(prev, vec3<f32>(0.0), vec3<f32>(1.0)) * (0.84 * purity * select(0.0, 1.0, hit)));
    let final_color = vec4<f32>(display, alpha);

    textureStore(writeTexture, id.xy, final_color);
    textureStore(dataTextureA, id.xy, final_color);
    textureStore(writeDepthTexture, id.xy, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
