// ═══════════════════════════════════════════════════════════════════
//  Luminescent Singularity Loom
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-10; 2026-11-19, 2026-11-29, 2026-12-07
//  Ideas: gravitational ray-bending; shuttle beads; bass pluck; heddle shed; pluck antinode glint; spun-yarn ply twist on the threads; singularity key light (soft inverse-square, §12.2F); weft afterglow (C read: shuttle-bead and pluck-antinode excitation kept in A.a, the luminescent yarn keeps glowing behind each bead and pluck wave); yarn sheen (Kajiya-Kay anisotropic fibre highlight across each thread)
//  Rescue (2026-11-29): overshooting rays were shaded as hits (salt-and-pepper halo); mids no longer multiplies loom time;
//    camera clearing so low Thread Density no longer renders one flat colour;
//    far-weave sparkle faded into the void; flat-sided (octagon) core rounded
//  A packing: A.rg = ACES+gamma display RG without the weft afterglow; A.b = frame clock (time mod 4 s, for the afterglow's dt);
//    A.a = -28 - E, E = bead/pluck excitation 0..0.98 (C.a in (-29,-28] = ours; zero C / other effects read as E = 0).
//    writeTexture = display RGBA with the afterglow, alpha unchanged (semantic). No other reader of A.
// ═══════════════════════════════════════════════════════════════════
// zoom_params: x = Thread Density, y = Loom Speed, z = Glow Intensity, w = Color Shift

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

// Radius of the clearing round the eye; non-zero only while a thread engulfs it.
var<private> eyeClear: f32 = 0.0;

// Helper: 2D Rotation
fn rot2D(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + vec3<f32>(0.03))) / (x * (2.43 * x + vec3<f32>(0.59)) + vec3<f32>(0.14)),
                 vec3<f32>(0.0), vec3<f32>(1.0));
}

// Helper: Palette
fn palette(t: f32, shift: f32) -> vec3<f32> {
    let a = vec3<f32>(0.5, 0.5, 0.5);
    let b = vec3<f32>(0.5, 0.5, 0.5);
    let c = vec3<f32>(1.0, 1.0, 1.0);
    let d = vec3<f32>(0.263, 0.416, 0.557) + shift; // Shift this based on zoom_params.w
    return a + b * cos(TAU * (c * t + d));
}

// Pluck: bass twangs the threads. A travelling sine along the thread axis
// swells the cylinder radius; slider-independent, silent at zero bass.
fn threadPluck(axis: f32, fi: f32, tm: f32) -> f32 {
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    return bass * 0.55 * sin(axis * 5.0 - tm * 14.0 + fi * 1.7);
}

// Thread lattice. Returns the distance, thread-axis coordinate, thread index and
// cross-section offset of the nearest thread so the shading can run shuttle beads
// along it and wind a ply around it.
struct Thread {
    d: f32,
    axis: f32,
    idx: f32,
    cross: vec2<f32>,
}

fn threadField(p: vec3<f32>) -> Thread {
    // Loom distortion
    var q = p;
    let time = u.config.x * u.zoom_params.y;

    // Mouse Interaction: Gravity Well
    if (u.zoom_config.w > 0.0) {
        let mouse_pos = vec2<f32>(u.zoom_config.y - 0.5, (1.0 - u.zoom_config.z) - 0.5) * 5.0; // rough mapping
        let dist_to_mouse = length(q.xy - mouse_pos);
        let pull = exp(-dist_to_mouse * 2.0);

        let qxy = q.xy - mouse_pos * pull;
        q = vec3<f32>(qxy, q.z);
    }

    // Space folding
    let rot = rot2D(time * 0.2 + length(q) * 0.5);
    let qxz = q.xz * rot;
    q = vec3<f32>(qxz.x, q.y, qxz.y);

    // Threads (fractal cylinders)
    var d = 100.0;
    var axisBest = 0.0;
    var idxBest = 0.0;
    var crossBest = vec2<f32>(0.0);
    let density = u.zoom_params.x * 2.0 + 1.0;

    for (var i = 0; i < 4; i++) {
        let fi = f32(i);
        q = abs(q) - vec3<f32>(0.5, 0.5, 0.5) * density;
        let qr = q.xy * rot2D(time * 0.1 + fi);
        q = vec3<f32>(qr, q.z);
        // ── Idea 1: heddle shed ──────────────────────────────────────
        // Alternate threads lift and drop with loom speed so a shed opens
        // through the same fold. The shuttle beads already run the axis.
        let shed = sin(time * 0.85) * 0.07 * select(-1.0, 1.0, (i & 1) == 0);
        q = vec3<f32>(q.x, q.y + shed, q.z);
        // Idea 3: plucked thread — radius swells along a travelling wave
        let cyl = length(q.xy) - 0.05 * (fi + 1.0) * (1.0 + threadPluck(q.z, fi, time));
        if (cyl < d) {
            d = cyl;
            axisBest = q.z;
            idxBest = fi;
            crossBest = q.xy;
        }
    }
    return Thread(d, axisBest, idxBest, crossBest);
}

// Map function (SDF)
fn map(p: vec3<f32>) -> vec2<f32> {
    let d = threadField(p).d;

    // Central Singularity
    let r = length(p);
    let sphere = r - 0.8;

    // Combine with smooth minimum
    let k = 0.5;
    let h = clamp(0.5 + 0.5 * (sphere - d) / k, 0.0, 1.0);
    // Threads inside the blend radius dragged the core into a flat-sided
    // octagon: cap the fused blob to a round core with a thin gap round it.
    let fused = mix(sphere, d, h) - k * h * (1.0 - h);
    let rounded = max(fused, min(r - 0.815, 1.25 - r));
    // at low density the folded threads can swallow the camera and flatten the
    // whole frame: open a clearing only then (see main)
    let dist = max(rounded, eyeClear - length(p - vec3<f32>(0.0, 0.0, -4.0)));

    // We return dist and a material ID for coloring
    let mat_id = mix(0.0, 1.0, h);
    return vec2<f32>(dist, mat_id);
}

fn get_normal(p: vec3<f32>) -> vec3<f32> {
    // tetrahedral 4-tap gradient
    let e = vec2<f32>(0.001, -0.001);
    let n = e.xyy * map(p + e.xyy).x + e.yyx * map(p + e.yyx).x +
            e.yxy * map(p + e.yxy).x + e.xxx * map(p + e.xxx).x;
    return n / max(length(n), 1e-8);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let resolution = vec2<f32>(u.config.zw);
    if (f32(id.x) >= resolution.x || f32(id.y) >= resolution.y) {
        return;
    }

    let fragCoord = vec2<f32>(f32(id.x) + 0.5, f32(id.y) + 0.5);
    let uv = (fragCoord - 0.5 * resolution) / resolution.y;

    // Camera setup
    let ro = vec3<f32>(0.0, 0.0, -4.0);
    var rd = normalize(vec3<f32>(uv, 1.0));

    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);

    var t: f32 = 0.0;
    var d: f32 = 0.0;
    var m: f32 = 0.0;
    var p: vec3<f32> = ro;
    var bend: f32 = 0.0;   // accumulated deflection, drives the lensing rim glow

    // Idea 1: gravitational ray-bending. Each march step turns the ray toward
    // the singularity in proportion to step length over squared distance, so
    // threads behind the core wrap round it into a stretched Einstein ring.
    let lensK = 0.32 * (1.0 + bass * 0.5);

    eyeClear = 0.45 * (1.0 - smoothstep(0.0, 0.15, threadField(ro).d));

    var i: i32 = 0;
    var converged = false;
    for (i = 0; i < 80; i++) {
        let res = map(p);
        d = res.x;
        m = res.y;
        converged = abs(d) < 0.001 + t * 0.0004;
        if (converged || t + 2.5 * bend > 12.0) { break; } // fully faded below
        // The folded lattice twists with radius, so its distance can overshoot:
        // take a relaxed step and let a negative distance walk the ray back out.
        let s = d * 0.7;
        let r2 = dot(p, p);
        let pull = lensK * s / (r2 + 0.6);
        rd = normalize(rd - p * pull / sqrt(r2 + 1e-4));
        bend += pull;
        // integrate the position along the (bent) direction so the path is a real curve
        p += rd * s;
        t += s;
    }
    // Only rays that reached a surface are shaded; rays that ran out of steps
    // while grazing one are feathered in by how close they got.
    var cover = 0.0;
    if (converged || t < 12.0) {
        let near = 0.001 + t * 0.0004;
        let far = 0.03 + t * 3.0 / resolution.y; // a few pixel widths at this depth
        cover = select(1.0 - smoothstep(near, far, abs(d)), 1.0, converged);
    }
    // Far and strongly bent threads are thinner than a pixel and sparkle: sink
    // them into the void before they alias.
    cover *= 1.0 - smoothstep(6.0, 12.0, t + 2.5 * bend);
    cover *= 1.0 - smoothstep(40.0, 76.0, f32(i)) * smoothstep(4.0, 6.0, t);
    let isHit = cover > 0.001;
    if (!isHit) { t = 20.0; }

    var col = vec3<f32>(0.05, 0.0, 0.1); // Base void color
    var depth = 1.0;
    var normal = vec3<f32>(0.0);
    var beadAmt: f32 = 0.0;
    var sssOut: f32 = 0.0;
    var beadCol = vec3<f32>(0.0);   // Idea 8: this thread's bead colour (the afterglow's hue)
    var onThread: f32 = 0.0;        // Idea 8: thread coverage of this pixel (afterglow lives only here)
    var exciteAmt: f32 = 0.0;       // Idea 8: bead-packet excitation that charges the afterglow, 0..1

    if (isHit) {
        normal = get_normal(p);
        // silhouette pixels of stalled rays carried beads as white dots
        let facing = smoothstep(0.03, 0.35, dot(normal, -rd));
        if (!converged) { cover *= 0.25 + 0.75 * facing; }

        // Lighting
        let lightPos = vec3<f32>(2.0, 4.0, -3.0);
        let l = normalize(lightPos - p);

        let dif = max(dot(normal, l), 0.0);
        let amb = 0.1 + 0.9 * max(0.0, normal.y);

        // Subsurface scattering / inner glow approximation
        let sss = map(p + normal * 0.1).x;
        let sssGlow = max(0.0, 0.1 - sss) * 10.0 * u.zoom_params.z;

        // Color based on material ID and position
        let baseCol = palette(m + length(p) * 0.2 + u.config.x * 0.1, u.zoom_params.w);

        col = baseCol * (dif * 0.5 + amb * 0.5);
        col += baseCol * sssGlow; // Add subsurface glow
        sssOut = sssGlow;

        // Add fake emission
        col += baseCol * u.zoom_params.z * smoothstep(0.8, 1.0, 1.0 - m);

        // Idea 2: weft shuttle beads. Bright beads run along the nearest
        // thread (its folded axis coordinate), each thread at its own speed
        // and direction; mids quicken the shuttles.
        let th = threadField(p);
        let loomT = u.config.x * u.zoom_params.y;
        let threadMask = smoothstep(0.12, 0.0, th.d) * smoothstep(0.5, 0.9, m);

        // ── Idea 4: spun-yarn ply ────────────────────────────────────
        // Two plies wind helically round each thread (cross-section angle plus
        // axis coordinate): dark grooves, lit crowns. Fades with distance so
        // the far weave does not shimmer.
        let plyAngle = atan2(th.cross.y, th.cross.x);
        let ply = sin(2.0 * plyAngle + th.axis * 13.0 + th.idx * 1.3);
        let plyAmt = threadMask * exp(-max(t - 3.5, 0.0) * 0.55);
        col *= 1.0 + (0.3 * ply - 0.07) * plyAmt;
        col += vec3<f32>(0.1, 0.09, 0.08) * pow(max(ply, 0.0), 6.0) * plyAmt * (0.3 + dif);

        // ── Idea 5: singularity key light (soft inverse-square, §12.2F) ──
        // The core is the loom's lamp: faces turned toward it take a warm light
        // falling off as 1/(r² + r0²). Bass lets it breathe.
        let r2Core = dot(p, p);
        let toCore = -p / sqrt(r2Core + 1e-4);
        let coreFace = max(dot(normal, toCore), 0.0);
        let coreAlbedo = 0.25 + 0.75 * baseCol;
        col += vec3<f32>(1.0, 0.62, 0.28) * coreAlbedo * coreFace * (0.3 + u.zoom_params.z * 2.2) *
               (1.0 + bass * 0.5) / (r2Core + 0.7);

        // direction alternates per thread; mids advance the shuttles by a bounded offset
        let shuttleDir = select(1.0, -1.0, (i32(th.idx) % 2) == 1);
        let beadWave = sin(th.axis * 2.4 - (loomT * (3.0 + th.idx * 1.3) + mids * 2.5) * shuttleDir + th.idx * 2.0);
        // beads belong to the near weave; far ones stack into candy stripes
        let beadNear = 1.0 - 0.85 * smoothstep(3.8, 6.2, t);
        let bead = smoothstep(0.92, 1.0, beadWave) * threadMask * beadNear * facing;
        beadAmt = bead;
        // Idea 8: the afterglow is charged by the bead's full packet (a slightly wider window
        // than the visible bead core), so the tail starts where the bead's light falls off
        exciteAmt = smoothstep(0.82, 1.0, beadWave) * threadMask * beadNear * facing;
        beadCol = palette(m + 0.35 + th.idx * 0.12, u.zoom_params.w);
        onThread = threadMask * beadNear * facing * cover;
        col += beadCol * bead * (1.2 + u.zoom_params.z * 1.5) * (1.0 + treble * 0.4);

        // ── Idea 9 (2026-12-07): yarn sheen (Kajiya-Kay anisotropic fibre highlight) ──
        // Spun fibres scatter the key light into a highlight band running ACROSS the thread,
        // set by the fibre direction rather than the surface normal (the Kajiya-Kay hair/yarn
        // model). The fibre tangent lies in the surface plane, so the gradient of the thread-axis
        // coordinate is taken along two in-plane directions only (2 extra threadField calls);
        // where the nearest thread or the fold changes inside the stencil it is unreliable, so
        // the sheen fades out there. Near weave only (the far weave would alias).
        let sheenReach = threadMask * exp(-max(t - 3.5, 0.0) * 0.55);
        var sheen = 0.0;
        if (sheenReach > 0.02) {
            let eT = 0.004;
            let tu = normalize(cross(normal, select(vec3<f32>(0.0, 1.0, 0.0), vec3<f32>(1.0, 0.0, 0.0), abs(normal.y) > 0.9)));
            let tv = cross(normal, tu);
            let thu = threadField(p + tu * eT);
            let thv = threadField(p + tv * eT);
            let du = thu.axis - th.axis;
            let dv = thv.axis - th.axis;
            let gLen = length(vec2<f32>(du, dv));
            let sameThread = select(0.0, 1.0, thu.idx == th.idx && thv.idx == th.idx)
                           * (1.0 - smoothstep(1.5, 3.0, gLen / eT));   // |grad axis| ~1 on a clean thread
            let fibre = (tu * du + tv * dv) / max(gLen, 1e-6);
            let halfV = normalize(l - rd);
            let tDotH = dot(fibre, halfV);
            sheen = pow(max(1.0 - tDotH * tDotH, 0.0), 24.0)   // sin^48(T,H) = (1 - cos^2)^24
                  * smoothstep(-0.1, 0.4, dot(normal, l)) * sameThread * sheenReach;
        }
        col += vec3<f32>(1.0, 0.94, 0.82) * sheen * (0.22 + 0.25 * u.zoom_params.z);
        // ── Idea 2: pluck antinode glint ─────────────────────────────
        // threadPluck already swells the radius. The fat half of that
        // wave catches a cool highlight on the thread surface.
        let pluck = threadPluck(th.axis, th.idx, loomT);
        let antinode = smoothstep(0.1, 0.48, pluck) * smoothstep(0.09, 0.0, th.d);
        col += vec3<f32>(0.7, 0.9, 1.0) * antinode * (0.3 + u.zoom_params.z * 0.45);
        // Idea 8: the pluck's bright antinode charges the luminescent yarn too, so a bass twang
        // leaves a fading shimmer behind its travelling wave
        exciteAmt = max(exciteAmt, antinode * 0.8 * beadNear * facing);

        depth = t / 20.0;
        col = mix(vec3<f32>(0.05, 0.0, 0.1), col, cover);
    }

    // Fog / atmospheric scattering
    col = mix(col, vec3<f32>(0.05, 0.0, 0.1), 1.0 - exp(-0.02 * t * t));

    // Lensing rim: light bent hardest near the singularity warms the void
    col += palette(0.15 + u.zoom_params.w, u.zoom_params.w) * min(bend, 1.5) * 0.12 * u.zoom_params.z;

    // ACES on display RGB (gamma kept after it, so the default look stays close to HEAD)
    let mapped = pow(aces(max(col, vec3<f32>(0.0)) * 1.25), vec3<f32>(1.0 / 2.2));

    // Semantic alpha: surface coverage, subsurface glow, beads, lensing halo
    let hitMask = cover;
    let alpha = clamp(0.06 + hitMask * 0.82 + sssOut * 0.03 + beadAmt * 0.12 + min(bend, 1.0) * 0.1, 0.0, 1.0);

    // ── Idea 8 (2026-12-07): weft afterglow (THE READ) ──
    // The yarn is luminescent: where a shuttle bead has just run, the thread keeps glowing in the
    // bead's colour and fades over a few frames, so every shuttle trails a short comet tail.
    // Last frame's bead excitation E lives in A.a as -28 - E (band (-29,-28]); a zero C or another
    // effect's alpha reads as E = 0. Deficit form: only the light the bead has moved off glows,
    // so a resting bead adds nothing, and it is kept only on thread pixels, so the tail cannot
    // smear into the void. The fade is in TIME, not frames: A.b keeps the frame clock (time mod 4 s),
    // so dt is known and E falls as exp(-dt / 0.11 s) minus a floor (f16 storage cannot stall it):
    // the same short tail at 60 fps and on a slow 10 fps device, and none after a pause (dt > 0.5 s).
    // Added in display space after ACES+gamma; A keeps the tail-free colour (no self-feeding).
    let prevC = textureLoad(dataTextureC, vec2<i32>(id.xy), 0);
    let ePrev = select(0.0, -28.0 - prevC.a, prevC.a <= -28.0 && prevC.a > -29.0);
    let clock = u.config.x - 4.0 * floor(u.config.x * 0.25);
    var dt = clock - prevC.b;
    dt = select(dt, dt + 4.0, dt < 0.0);
    let keep = select(0.0, exp(-dt / 0.11), dt < 0.5);
    let eNow = min(max(exciteAmt, (ePrev * keep - 0.9 * dt) * onThread), 0.98);
    let trail = max(eNow - exciteAmt, 0.0) * onThread;
    let shown = min(mapped + beadCol * trail * (0.55 + 0.35 * u.zoom_params.z) * (1.0 + treble * 0.3), vec3<f32>(1.0));
    let outColor = vec4<f32>(shown, alpha);

    textureStore(writeTexture, vec2<i32>(id.xy), outColor);
    textureStore(writeDepthTexture, vec2<i32>(id.xy), vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, vec2<i32>(id.xy), vec4<f32>(mapped.rg, clock, -28.0 - eNow));
}
