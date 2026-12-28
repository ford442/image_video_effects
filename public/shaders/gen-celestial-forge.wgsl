// ═══════════════════════════════════════════════════════════════════
//  Celestial Forge — Batch 63
//  Category: generative
//  A stellar engine hammering at speed: contra-rotating greebled rings,
//  psychedelic plasma spectra, cursor orbit, held forge surge,
//  capped click hammer-strike shockwaves.
//  Upgraded: 2026-10-17, 2026-12-13, 2026-12-27
//  Ideas: temper gradient by ring index; hammer flats on the tube; hammer scale; quench collar;
//         pattern-welded Damascus lamination riding each ring; strike heat that
//         travels ring-to-ring outward and cools along the blackbody locus;
//         stellar photosphere on the core (limb darkening + granulation); corona streamers;
//         strike sparks with carbon bursts (click); heat shimmer in the gaps between
//         contra-rotating rings (music, hold); scale flakes cooling on the outer ring (click, bass)
//  Default look: the 2026-12-27 ideas wait for sound, a held pointer or a click; at rest the picture is unchanged
//  Rescue 2026-12-13: strike fronts and the cursor halo took the pointer without the generative y flip
//  A packing: ACES display RGBA
//  Contract: 13 bindings, ACES, semantic alpha, dataTextureA writeback only,
//            exact textureLoad from dataTextureC, plasmaBuffer three-band audio,
//            stateless (no extraBuffer).
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"
// zoom_params: x=Rotation Speed, y=Complexity, z=Ring Scale, w=Core Intensity

const TAU: f32 = 6.28318530718;

var<private> g_bass: f32;
var<private> g_mids: f32;
var<private> g_treble: f32;
var<private> g_strike: f32;
var<private> g_held: f32;
var<private> g_heatAge: f32;

// --- Helper Functions ---

fn rot(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn rotX(a: f32) -> mat3x3<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat3x3<f32>(1.0, 0.0, 0.0, 0.0, c, -s, 0.0, s, c);
}

fn rotY(a: f32) -> mat3x3<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat3x3<f32>(c, 0.0, s, 0.0, 1.0, 0.0, -s, 0.0, c);
}

fn rotZ(a: f32) -> mat3x3<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat3x3<f32>(c, -s, 0.0, s, c, 0.0, 0.0, 0.0, 1.0);
}

fn acesToneMapping(color: vec3<f32>) -> vec3<f32> {
    return clamp((color * (2.51 * color + 0.03)) / (color * (2.43 * color + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Psychedelic forge spectrum — molten wheel spun by the audio
fn forgePalette(t: f32, drive: f32) -> vec3<f32> {
    let phase = vec3<f32>(0.1, 1.9 + drive * 1.3, 4.0 - drive * 1.0);
    return 0.5 + 0.5 * cos(TAU * t + phase);
}

// --- SDFs ---

fn sdSphere(p: vec3<f32>, r: f32) -> f32 {
    return length(p) - r;
}

fn sdTorus(p: vec3<f32>, t: vec2<f32>) -> f32 {
    let q = vec2<f32>(length(p.xz) - t.x, p.y);
    return length(q) - t.y;
}

fn sdBox(p: vec3<f32>, b: vec3<f32>) -> f32 {
    let q = abs(p) - b;
    return length(max(q, vec3<f32>(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

// --- Noise Functions ---
fn hash31(p: vec3<f32>) -> f32 {
    var p3 = fract(p * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

fn noise3D(p: vec3<f32>) -> f32 {
    let i = floor(p);
    var f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(
            mix(hash31(i + vec3<f32>(0.0, 0.0, 0.0)), hash31(i + vec3<f32>(1.0, 0.0, 0.0)), f.x),
            mix(hash31(i + vec3<f32>(0.0, 1.0, 0.0)), hash31(i + vec3<f32>(1.0, 1.0, 0.0)), f.x),
            f.y
        ),
        mix(
            mix(hash31(i + vec3<f32>(0.0, 0.0, 1.0)), hash31(i + vec3<f32>(1.0, 0.0, 1.0)), f.x),
            mix(hash31(i + vec3<f32>(0.0, 1.0, 1.0)), hash31(i + vec3<f32>(1.0, 1.0, 1.0)), f.x),
            f.y
        ),
        f.z
    );
}

fn fbm(p: vec3<f32>) -> f32 {
    var value = 0.0;
    var amplitude = 0.5;
    var frequency = 1.0;
    for (var i = 0; i < 4; i++) {
        value += amplitude * noise3D(p * frequency);
        amplitude *= 0.5;
        frequency *= 2.0;
    }
    return value;
}

// Convective granulation: 3-D Worley field. Returns F2 - F1 (0 in the dark intergranular lane,
// rising to a cell's bright interior). 27 cells, used only on the core's own pixels.
fn granulation(p: vec3<f32>) -> f32 {
    let i = floor(p);
    let f = p - i;
    var d1 = 8.0;
    var d2 = 8.0;
    for (var z = -1; z <= 1; z++) {
        for (var y = -1; y <= 1; y++) {
            for (var x = -1; x <= 1; x++) {
                let o = vec3<f32>(f32(x), f32(y), f32(z));
                let c = i + o;
                let h = vec3<f32>(hash31(c), hash31(c + 31.7), hash31(c + 67.3));
                let r = o + h - f;
                let d = dot(r, r);
                if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
            }
        }
    }
    return sqrt(d2) - sqrt(d1);
}

// Shared ring frame (map + shading). Audio nudges phase, never the clock rate.
fn ringRot(i: i32) -> mat3x3<f32> {
    let fi = f32(i);
    let speed = u.zoom_params.x * 3.2;
    let kick = g_bass * 0.35 * (1.0 + fi * 0.3);
    let rotSpeed1 = u.config.x * speed * (0.5 + fi * 0.2) + kick;
    let rotSpeed2 = u.config.x * speed * (0.3 - fi * 0.15) - kick * 0.5;
    if (i % 2 == 0) {
        return rotY(rotSpeed2 * 0.5) * rotX(rotSpeed1);
    }
    return rotZ(rotSpeed2 * 0.7) * rotY(rotSpeed1);
}

// Idea: blackbody locus for cooling strike heat (1 = white-hot, 0 = dark).
fn blackbody(h: f32) -> vec3<f32> {
    return vec3<f32>(
        smoothstep(0.0, 0.35, h),
        smoothstep(0.25, 0.75, h) * 0.85,
        smoothstep(0.6, 1.0, h) * 0.7
    );
}

// Idea: strike sparks. A hammer blow throws a fan of sparks from the point it lands: ballistic arcs
// that cool from white to cherry; some burst into a small star at the end, the carbon burst a smith
// reads steel by. Stateless: position, streak and heat follow from the click age. q is measured from
// the click in screen heights, y up.
fn strikeSparks(q: vec2<f32>, age: f32, seed: f32, px: f32) -> vec3<f32> {
    var glow = vec3<f32>(0.0);
    for (var k = 0; k < 20; k++) {
        let key = vec3<f32>(f32(k) * 1.7 + 0.3, seed, 4.1);
        let h1 = hash31(key * 7.3);
        let h2 = hash31(key * 11.9 + 5.0);
        let h3 = hash31(key * 5.1 + 9.0);
        let life = 0.5 + 0.7 * h3;
        let x = age / life;
        if (x >= 1.0) { continue; }
        // Mostly up and outward, two in the fan skid low.
        let a = mix(0.06, 0.94, (f32(k) + h1) / 20.0) * 3.14159265;
        let v0 = vec2<f32>(cos(a), sin(a)) * (0.34 + 0.62 * h2);
        let vel = v0 - vec2<f32>(0.0, 1.15 * age);
        let pos = v0 * age - vec2<f32>(0.0, 0.575 * age * age);
        let tail = vel * min(age, 0.075);
        let rel = q - pos + tail;
        let along = clamp(dot(rel, tail) / max(dot(tail, tail), 1e-9), 0.0, 1.0);
        let d = length(rel - tail * along);
        let w = max(0.0024, px * 0.7) * (1.0 - 0.4 * x);
        let heat = 1.0 - x * 0.78;
        let core = exp(-(d * d) / (w * w)) * (0.25 + 0.75 * along) + exp(-d / (w * 4.0)) * 0.12;
        glow += (blackbody(heat) * vec3<f32>(1.0, 0.72, 0.8) + vec3<f32>(0.25, 0.03, 0.0)) * core * 4.0 * (1.0 - smoothstep(0.85, 1.0, x));
        if (h1 < 0.45) {
            let b = clamp((x - 0.7) / 0.3, 0.0, 1.0);
            if (b > 0.0) {
                let r = q - pos;
                let rl = length(r);
                let ray = 6.2831853 / 7.0;
                let turn = atan2(r.y, r.x + 1e-7) + h2 * 6.0;
                let off = abs(turn - ray * round(turn / ray)) * rl;
                let size = 0.034 * (0.6 + h3) * sqrt(b);
                let star = exp(-(off * off) / (w * w)) * (1.0 - smoothstep(size * 0.5, size, rl));
                glow += vec3<f32>(1.0, 0.72, 0.32) * star * (1.0 - b) * 2.4;
            }
        }
    }
    return glow;
}

// --- Map Function ---
// Returns vec3: x = distance, y = material ID, z = emission
fn map(p_in: vec3<f32>) -> vec3<f32> {
    let p = p_in;
    let time = u.config.x;
    // Fast motion: the forge spins hard; bass kicks phase in ringRot()
    let speed = u.zoom_params.x * 3.2;
    let bassPhase = g_bass * 0.35;
    let complexity = u.zoom_params.y;
    let scale = u.zoom_params.z;

    var d = 1000.0;
    var mat = 0.0;
    var emission = 0.0;

    // --- Central energy core ---
    let corePulse = 1.0 + sin(time * 6.0) * (0.12 + g_bass * 0.08) + g_strike * 0.25;
    let coreRadius = 0.8 * corePulse * scale;
    let dCore = sdSphere(p, coreRadius);

    let plasmaNoise = fbm(p * 3.0 + time * 1.6);
    let dCorePlasma = dCore - plasmaNoise * 0.1;

    if (dCorePlasma < d) {
        d = dCorePlasma;
        mat = 1.0;
        emission = u.zoom_params.w * (1.0 + plasmaNoise * 0.5);
    }

    // --- Contra-rotating rings ---
    let numRings = 3 + i32(complexity * 3.0);

    for (var i = 0; i < numRings; i++) {
        let fi = f32(i);

        let ringRadius = (1.5 + fi * 0.8) * scale;
        let ringThickness = 0.08 + complexity * 0.05;

        let ringP = ringRot(i) * p;

        var dTorus = sdTorus(ringP, vec2<f32>(ringRadius, ringThickness));

        // Hammer flats: low-count chamfer on the tube. Greeble noise stays below.
        let radial = length(ringP.xz);
        let minorAng = atan2(ringP.y, radial - ringRadius);
        let flatFrac = abs(fract(minorAng * 4.0 / TAU + 0.5) - 0.5);
        dTorus += (0.5 - flatFrac) * ringThickness * (0.28 + g_strike * 0.9);

        // Greeble pass: hull plating + rivet rows carved into every ring
        let ringAngle = atan2(ringP.z, ringP.x);
        let plating = sin(ringAngle * (24.0 + fi * 8.0)) * sin(ringP.y * 30.0);
        dTorus -= plating * 0.008 * (1.0 + complexity);

        // Boolean trenches
        let trenchCount = 6.0 + fi * 4.0;
        let trenchAngle = ringAngle * trenchCount + time * speed + bassPhase;
        let trenchPos = vec3<f32>(
            ringRadius * cos(trenchAngle / trenchCount),
            ringP.y,
            ringRadius * sin(trenchAngle / trenchCount)
        );
        let dTrench = sdBox(ringP - trenchPos, vec3<f32>(0.02, 0.15, 0.02) * scale);

        let dRingDetail = max(dTorus, -dTrench);

        // Glowing panels
        let panelCount = 12.0;
        let panelPhase = sin(ringAngle * panelCount + time * speed * 3.0 + bassPhase * 3.0);
        let isPanel = panelPhase > 0.7 - g_treble * 0.2;

        if (dRingDetail < d) {
            d = dRingDetail;
            let ringT = fi / max(f32(numRings - 1), 1.0);
            mat = 2.0 + ringT * 0.99;
            if (isPanel) {
                mat = 3.0 + ringT * 0.99;
                emission = 0.5 * u.zoom_params.w;
            }
        }
    }

    // --- Plasma arcs — fast, and click strikes fire extra ones ---
    let arcTime = fract(time * 1.1);
    if (arcTime < 0.3 + g_mids * 0.15 + g_strike * 0.4) {
        let arcAngle = time * 6.0;
        let arcRadius = 1.2 * scale;
        let arcPos = vec3<f32>(
            arcRadius * cos(arcAngle),
            sin(time * 12.0) * 0.35,
            arcRadius * sin(arcAngle)
        );
        let dArc = sdSphere(p - arcPos, 0.05 * scale * max(1.0 - arcTime * 3.0, 0.05));

        if (dArc < d) {
            d = dArc;
            mat = 4.0;
            emission = 2.0 * u.zoom_params.w * max(1.0 - arcTime * 3.0, 0.0);
        }
    }

    return vec3<f32>(d, mat, emission);
}

fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    return normalize(vec3<f32>(
        map(p + e.xyy).x - map(p - e.xyy).x,
        map(p + e.yxy).x - map(p - e.yxy).x,
        map(p + e.yyx).x - map(p - e.yyx).x
    ));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let dims = vec2<f32>(u.config.z, u.config.w);
    let fragCoord = vec2<f32>(id.xy);

    if (fragCoord.x >= dims.x || fragCoord.y >= dims.y) {
        return;
    }

    let coord = vec2<i32>(id.xy);
    let uv01 = fragCoord / dims;
    let uv = (fragCoord * 2.0 - dims) / dims.y;
    let aspect = vec2<f32>(dims.x / max(dims.y, 1.0), 1.0);
    let time = u.config.x;

    g_bass = plasmaBuffer[0].x;
    g_mids = plasmaBuffer[0].y;
    g_treble = plasmaBuffer[0].z;

    let rawMouse = u.zoom_config.yz;
    let held = u.zoom_config.w > 0.5;
    g_held = select(0.0, 1.0, held);

    // Raw cursor: the old extraBuffer spring never persisted (re-uploaded each frame).
    let smoothMouse = rawMouse;
    // Rescue: generative input presents storage row 0 at the screen bottom while the pointer's y
    // runs from the screen top, so a screen-space effect at the pointer sits at row 1 - y.
    // The camera orbit below keeps the raw pointer: it is a control, not a position.
    let cursorUV = genPointerUv();

    // ── click hammer strikes (capped, bounded) ─────────────────────────
    var strike = 0.0;
    var heatAge = 99.0;
    var sparks = vec3<f32>(0.0);
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let rp = u.ripples[i];
        let age = time - rp.z;
        if (age >= 0.0) {
            heatAge = min(heatAge, age);
        }
        if (age >= 0.0 && age < 1.1) {
            let front = abs(length((uv01 - genRippleUv(i)) * aspect) - age * 1.05);
            strike = max(strike, exp(-front * 32.0) * (1.0 - age / 1.1));
        }
        if (age >= 0.0 && age < 1.2) {
            let q = (uv01 - genRippleUv(i)) * aspect;
            if (dot(q, q) < (age + 0.08) * (age + 0.08) * 1.6) {
                sparks += strikeSparks(q, age, fract(rp.z * 0.731) * 40.0, 1.0 / dims.y);
            }
        }
    }
    strike = min(strike, 1.0);
    g_strike = strike;
    g_heatAge = heatAge;

    // Camera — orbit steered by the smoothed cursor, auto-spin runs fast
    var ro = vec3<f32>(0.0, 0.0, 6.0 - g_held * 1.2 + strike * 0.8);
    let mouseX = smoothMouse.x * 2.0 - 1.0;
    let mouseY = smoothMouse.y * 2.0 - 1.0;

    let temp_ro_yz = rot(-mouseY * 1.5) * ro.yz;
    ro.y = temp_ro_yz.x;
    ro.z = temp_ro_yz.y;

    let temp_ro_xz = rot(mouseX * 3.14159 + time * 0.55 + g_bass * 0.25) * ro.xz;
    ro.x = temp_ro_xz.x;
    ro.z = temp_ro_xz.y;

    let ta = vec3<f32>(0.0, 0.0, 0.0);
    let ww = normalize(ta - ro);
    let uu = normalize(cross(ww, vec3<f32>(0.0, 1.0, 0.0)));
    let vv = normalize(cross(uu, ww));
    // uv.y grows downward on screen; negate so world-up is screen-up.
    let rd = normalize(uv.x * uu - uv.y * vv + 1.8 * ww);

    // Idea: heat shimmer. The air between two rings that turn against each other is sheared and hot,
    // so a ray crossing one of those gaps leaves it slightly bent, in wavering columns that rise.
    // The bend starts behind the core: near rings stay crisp, far arcs and the corona swim.
    let camDist = length(ro);
    var bend = vec3<f32>(0.0);
    var haze = vec2<f32>(0.0);
    let shear = clamp(g_mids * 0.55 + g_bass * 0.6 + g_held * 0.75, 0.0, 1.0);
    if (shear > 0.0) {
        let gapPos = (length(uv) * camDist / (1.8 * max(u.zoom_params.z, 0.1)) - 1.5) / 0.8;
        let gaps = f32(2 + i32(u.zoom_params.y * 3.0));
        if (gapPos > 0.0 && gapPos < gaps) {
            let open = sin(gapPos * TAU * 0.5);
            let column = vec3<f32>(uv.x * 7.0, uv.y * 3.2 - time * 1.5, time * 0.35);
            haze = (vec2<f32>(noise3D(column), noise3D(column * 1.9 + 17.3)) - 0.5) * open * open * shear;
            bend = (uu * haze.x - vv * haze.y) * 0.2;
        }
    }

    // Raymarching
    var t = 0.0;
    var d = 0.0;
    var m = 0.0;
    var accumEmission = 0.0;
    let maxSteps = 96;
    let maxDist = 30.0;

    for (var i = 0; i < maxSteps; i++) {
        let p = ro + rd * t + bend * max(t - camDist, 0.0);
        let res = map(p);
        d = res.x;
        m = res.y;
        accumEmission += res.z;

        if (d < 0.001 || t > maxDist) { break; }
        let stepScale = select(0.85, 0.6, d < 0.3);
        t += d * stepScale;
    }

    // Space background with subtle nebula
    var col = vec3<f32>(0.005, 0.01, 0.02);
    let nebula = fbm(rd * 2.0 + time * 0.25);
    col += forgePalette(nebula + time * 0.05, g_mids) * nebula * 0.06 * max(0.0, rd.y + 0.4);

    let stars = pow(hash31(rd * 500.0), 20.0);
    col += vec3<f32>(stars);

    var fre = 0.0;

    // Idea 8: corona streamers. Rays that missed everything see the core's corona: a radial falloff
    // from its projected silhouette (the camera always looks at the origin, so the core is at the
    // screen centre), with streamers that rotate slowly. Integer harmonics keep the atan2 seam closed.
    if (t >= maxDist) {
        let dcam = max(length(ro), 1.0);
        let coreR = 0.8 * u.zoom_params.z * (1.0 + sin(time * 6.0) * (0.12 + g_bass * 0.08));
        let rCore = 1.8 * tan(asin(clamp(coreR / dcam, 0.0, 0.95)));
        let uvAir = uv + haze * 0.2;
        let rc = length(uvAir);
        if (rc > rCore) {
            let ang = atan2(uvAir.y, uvAir.x);
            let streamer = 0.5 + 0.5 * sin(ang * 5.0 + time * 0.21 + 2.0 * sin(ang * 3.0 - time * 0.13))
                         + 0.35 * sin(ang * 11.0 - time * 0.3);
            let fall = exp(-(rc - rCore) / (0.55 * rCore + 0.05));
            let rays = exp(-(rc - rCore) / (1.6 * rCore + 0.1)) * clamp(streamer, 0.0, 1.5);
            let coronaI = u.zoom_params.w * (1.0 + g_bass * 0.8);
            let coronaHue = fract(coreR * 0.14 + time * 0.25 + g_mids * 0.3);
            let coronaCol = mix(vec3<f32>(1.0, 0.9, 0.8), forgePalette(coronaHue, 1.0 + g_bass), smoothstep(0.0, 0.6, rc - rCore));
            col += coronaCol * (fall * 0.5 + rays * 0.3) * coronaI * 0.5;
        }
    }

    if (t < maxDist) {
        let p = ro + rd * t + bend * max(t - camDist, 0.0);
        let n = calcNormal(p);
        let v = normalize(ro - p);

        let corePos = vec3<f32>(0.0);
        let toCore = normalize(corePos - p);
        let distToCore = length(p);
        let coreIntensity = u.zoom_params.w * (1.0 + g_bass * 0.8 + strike * 0.6);

        // Hue races around the forge with the mids
        let hue = fract(distToCore * 0.14 + time * 0.25 + g_mids * 0.3 + strike * 0.35);

        let matId = floor(m + 1.0e-4);
        let ringT = fract(m);
        if (matId == 1.0) {
            let plasmaDetail = fbm(p * 5.0 + time * 2.0);
            col = forgePalette(hue, 1.0 + g_bass) * (1.0 + plasmaDetail * 0.4) * coreIntensity * 2.0;
            // Idea 7: stellar photosphere. Limb darkening (the edge looks through cooler, higher
            // layers) and convective granulation (bright cell interiors, dark intergranular lanes)
            // that boils slowly, so the core reads as a star rather than a flat disc.
            let mu = max(dot(n, v), 0.0);
            let limb = 1.0 - 0.65 * (1.0 - mu);
            let gran = smoothstep(0.0, 0.2, granulation(n * 3.4 + vec3<f32>(0.0, time * 0.12, time * 0.07)));
            col *= limb * mix(0.55, 1.15, gran);

        } else if (matId == 2.0 || matId == 3.0) {
            let dif = max(dot(n, toCore), 0.0);
            let hal = normalize(toCore - rd);
            let spec = pow(max(dot(n, hal), 0.0), 64.0);
            fre = pow(1.0 - max(dot(n, v), 0.0), 5.0);

            // Temper: inner rings white-hot, outer rings straw then blue.
            let hot = vec3<f32>(1.0, 0.96, 0.9);
            let straw = vec3<f32>(0.92, 0.62, 0.22);
            let blue = vec3<f32>(0.28, 0.48, 0.82);
            let temper = mix(mix(hot, straw, smoothstep(0.0, 0.5, ringT)), blue, smoothstep(0.35, 1.0, ringT));
            let metalCol = temper;
            let warmRim = forgePalette(hue + 0.2, g_treble) * fre * coreIntensity * 1.3;
            let ambientCore = coreIntensity / (distToCore * distToCore + 1.0);

            col = metalCol * (dif * coreIntensity + ambientCore * 0.3);
            col += vec3<f32>(1.0) * spec * coreIntensity;
            col += warmRim;

            // Plating banding — surfaces the greebled ring detail
            let band = 0.5 + 0.5 * sin(atan2(p.z, p.x) * 24.0 + p.y * 30.0);
            col *= 0.82 + band * 0.36;

            // Ring-local frame for the welded-in details below
            let numRingsS = 3 + i32(u.zoom_params.y * 3.0);
            let ringIdx = i32(round(ringT / 0.99 * f32(numRingsS - 1)));
            let lp = ringRot(ringIdx) * p;
            let ringR = (1.5 + f32(ringIdx) * 0.8) * u.zoom_params.z;
            let theta = atan2(lp.z, lp.x);
            let phi = atan2(lp.y, length(lp.xz) - ringR);

            // Idea: Damascus lamination — folded-steel layers ride the ring as
            // warped contour bands (fixed in the ring frame, so they spin with it).
            let fold = phi * 1.6 + sin(theta * (5.0 + f32(ringIdx) * 2.0) + phi * 2.0) * 0.9
                     + fbm(lp * 3.5 + f32(ringIdx) * 7.1) * 2.2;
            let layer = abs(fract(fold * 3.0) - 0.5) * 2.0;
            let etch = smoothstep(0.15, 0.0, layer) * (0.5 + u.zoom_params.y * 0.6);
            col *= 1.0 - etch * 0.35;
            col += temper * smoothstep(0.85, 1.0, layer) * spec * coreIntensity * 0.6;

            // Idea: strike heat travels ring-to-ring outward from the core and
            // cools along the blackbody locus (white -> straw -> cherry -> dark).
            let ringAge = g_heatAge - f32(ringIdx) * 0.12;
            if (ringAge >= 0.0 && ringAge < 2.5) {
                let heat = exp(-ringAge * 1.8) * smoothstep(0.0, 0.05, ringAge);
                col += blackbody(heat) * heat * 2.2 * (0.5 + coreIntensity * 0.5);
            }

            // Idea: hammer scale — oxide flakes on the cooler outer rings, bright when struck.
            let flake = hash31(floor(p * 18.0));
            let scaleFlake = smoothstep(0.82, 0.93, flake) * smoothstep(0.25, 0.9, ringT);
            col = col * (1.0 - scaleFlake * 0.5);
            col += vec3<f32>(1.0, 0.72, 0.35) * scaleFlake * g_strike * 1.6;

            // Idea: cooling flakes — loose scale on the outermost ring holds its heat longer than the
            // ring under it. Each flake cools at its own pace from orange to dull red and goes out;
            // heavy bass warms a few of them again. Cells ride the ring frame, so flakes turn with it.
            if (ringIdx == numRingsS - 1) {
                let flakeAge = max(g_heatAge - f32(ringIdx) * 0.12, 0.0);
                let cells = 28.0 + f32(ringIdx) * 10.0;
                let q = vec2<f32>(theta * cells / TAU, phi * 6.0 / TAU) + vec2<f32>(0.0, 0.31 * sin(theta * 9.0));
                let cid = floor(q);
                let h1 = hash31(vec3<f32>(cid, 2.0) + 11.0);
                let h2 = hash31(vec3<f32>(cid, 5.0) + 23.0);
                let tilt = rot(h2 * TAU) * (fract(q) - vec2<f32>(0.5) - (vec2<f32>(h2, h1) - 0.5) * 0.25);
                let body = max(abs(tilt.x) * 1.25 + abs(tilt.y) * 0.45, abs(tilt.y)) - (0.16 + 0.17 * h1);
                let warmth = smoothstep(0.0, 0.12, flakeAge) * exp(-flakeAge / (0.9 + 2.4 * h2));
                let rewarmed = smoothstep(0.4, 1.0, g_bass) * smoothstep(0.72, 0.8, h2) * 0.8;
                let temp = max(max(warmth, rewarmed) - 0.05, 0.0) / 0.95 * step(0.3, h1);
                if (temp > 0.0) {
                    let flakeMask = 1.0 - smoothstep(-0.03, 0.03, body);
                    let lifted = (1.0 - smoothstep(0.0, 0.1, body)) * (1.0 - flakeMask);
                    let present = smoothstep(0.0, 0.12, temp);
                    col *= 1.0 - (lifted * 0.6 + flakeMask * 0.94) * present;
                    let bright = 0.75 + 0.5 * smoothstep(-0.16, 0.0, body);   // edges curl up and glow
                    col += (blackbody(temp * 0.72) * 2.6 * temp + vec3<f32>(0.4, 0.05, 0.02) * present) * bright * flakeMask;
                }
            }

            if (matId == 3.0) {
                col += forgePalette(hue + 0.55, 1.0) * (0.6 + g_treble * 0.8) * coreIntensity;
            }

        } else if (matId == 4.0) {
            col = forgePalette(hue + 0.7, 1.0 + g_treble) * coreIntensity * 3.2;
        }

        // Idea: quench collar — pale steam just outside the core.
        let coreR = 0.85 * u.zoom_params.z + 0.15;
        let collar = exp(-abs(distToCore - coreR) * 7.0);
        col += vec3<f32>(0.72, 0.82, 0.9) * collar * (0.12 + coreIntensity * 0.28);

        col += accumEmission * forgePalette(time * 0.3, g_mids) * 0.05;
        col = mix(col, vec3<f32>(0.005, 0.01, 0.02), 1.0 - exp(-0.08 * t));
    }

    // Idea: strike sparks, in front of the forge.
    col += min(sparks, vec3<f32>(6.0));

    // Hammer-strike flash + cursor forge halo
    col += forgePalette(time * 1.2, 1.0) * strike * 1.5;
    let cursorDist = length((uv01 - cursorUV) * aspect);
    col += forgePalette(time * 0.5 + cursorDist, g_bass) * exp(-cursorDist * 7.5) * (0.14 + g_held * 0.5);

    // Vignette
    col *= max(1.0 - 0.4 * length(uv), 0.0);

    // ── temporal feedback — exact load, no filtering ────────────────────
    let prev = textureLoad(dataTextureC, coord, 0);
    col = mix(col, prev.rgb * 0.93, 0.07 + g_bass * 0.04);

    col = acesToneMapping(min(col, vec3<f32>(16.0)) * (1.0 + g_mids * 0.25));

    // IGN dither — suppresses banding in the dark-space nebula gradient
    let ign = fract(52.9829189 * fract(dot(fragCoord, vec2<f32>(0.06711056, 0.00583715))));
    col = clamp(col + (ign - 0.5) * (1.0 / 255.0), vec3<f32>(0.0), vec3<f32>(1.0));

    // Semantic alpha: structure presence + forge emission
    let luma = dot(col, vec3<f32>(0.299, 0.587, 0.114));
    let alpha = clamp(
        select(0.0, 0.45 + fre * 0.3, t < maxDist)
        + luma * 0.45 + min(accumEmission, 2.0) * 0.12 + strike * 0.3,
        0.0, 1.0);

    textureStore(writeTexture, coord, vec4<f32>(col, alpha));
    textureStore(dataTextureA, coord, vec4<f32>(col, alpha));

    let sceneDepth = select(1.0, t / maxDist, t < maxDist);
    textureStore(writeDepthTexture, coord, vec4<f32>(sceneDepth, 0.0, 0.0, 0.0));
}
