// ═══════════════════════════════════════════════════════════════════════════════
//  Audiovisual Mandelbulb Raymarcher
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-18, 2026-12-14, 2026-12-27
//  Ideas: escape-time strata (smooth escape-count onion shells, Escape Radius = real bailout); DE soft shadow + 5-tap AO; trap-coloured silhouette halo from closest approach; cusp-caustic glints; chromatic wedge dispersion; three-band ring traps (orbit-trap tori keyed to bass/mids/treble paint audio filigree on the surface); lobe-shadowed light shafts (key-light in-scatter through the gaps between lobes); crevice embers (the occluded creases between lobes glow like cooling lava, pulsing at a constant rate and swelling with bass); pointer lantern (a warm point light floats off the bulb under the cursor and lights the lobes from where you point; held, it flares); strata wave (a band of light travels outward through the escape-time shells)
//  Second pass (2026-12-27; zero in silence with nothing held and no click): terminator (bass: a warm line where the key light grazes a lobe, cool shade just past it); micro-pitting
//       (mids: ember-lipped pits in the creases); counter-rim (held, faint with treble: a thin blue line on the silhouette on the side away from the lantern); sutures (click: the seams
//       between the n - 1 lobes round the axis light up from pole to pole behind a moving front)
//  A packing: A.rgb = linear HDR scene colour after trail blend (pre-tint, pre-ACES), A.a = semantic alpha; C read as the same HDR
//  Rescue (2026-12-14): uv01.y is up on screen (storage row 0 is the bottom) but the pointer and the ripple y are top-down, so (1) the cursor bloom and (2) the click shock rings
//       sat at the mirror image of the pointer / click; (3) a pointer that has left the canvas parks at (-1,-1) and spun the orbit camera over the top (it is read as the centre
//       now, with the bloom off); (4) depth was written near = 1 with a miss = 0, the app's depth is 0 = near, 1 = far.
//  Fast power morphing, orbit-trap spectra, greebled micro-detail; cursor orbits
//  the camera, held dollies in, clicks fire shock rings.
//  Note: extraBuffer[133..138] spring is inert (slots are zeroed every frame).
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"
// zoom_params: x=Iterations, y=Escape Radius, z=Glow, w=Video Blend

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

// ── state slots (safe zone only) ───────────────────────────────────────────
const SPRING_X: i32 = 133;
const SPRING_Y: i32 = 134;
const SPRING_VX: i32 = 135;
const SPRING_VY: i32 = 136;
const SPRING_T: i32 = 137;
const SPRING_INIT: i32 = 138;

var<private> g_power: f32;
var<private> g_iters: i32;
var<private> g_shock: f32;
var<private> g_time: f32;
var<private> g_trap: f32;
var<private> g_bailout: f32;  // Idea 1: Escape Radius slider -> true bailout radius
var<private> g_esc: f32;      // Idea 1: smooth escape count from the last DE call
var<private> g_ring: vec3<f32>; // Idea 6: closest approach of the orbit to the three band tori

// Idea 6: major radii of the bass / mids / treble ring traps (in the y=0 plane).
const RING_R: vec3<f32> = vec3<f32>(0.45, 0.78, 1.1);

fn rotY(a: f32) -> mat3x3<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat3x3<f32>(c, 0.0, s, 0.0, 1.0, 0.0, -s, 0.0, c);
}

fn rotX(a: f32) -> mat3x3<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat3x3<f32>(1.0, 0.0, 0.0, 0.0, c, -s, 0.0, s, c);
}

// ─── OkLab color utilities ───
fn srgb_to_linear(c: vec3<f32>) -> vec3<f32> {
    return pow(max(c, vec3<f32>(0.0)), vec3<f32>(2.2));
}
fn linear_to_srgb(c: vec3<f32>) -> vec3<f32> {
    return pow(max(c, vec3<f32>(0.0)), vec3<f32>(1.0 / 2.2));
}
fn linear_to_oklab(c: vec3<f32>) -> vec3<f32> {
    let lms = mat3x3<f32>(
        0.8189330101, 0.3618667424, -0.1288597137,
        0.0329845436, 0.9293118715,  0.0361456387,
        0.0482003018, 0.2643662691,  0.6338517070
    ) * c;
    let lms_ = sign(lms) * pow(abs(lms), vec3<f32>(1.0 / 3.0));
    return mat3x3<f32>(
        0.2104542553,  0.7936177850, -0.0040720468,
        1.9779984951, -2.4285922050,  0.4505937099,
        0.0259040371,  0.7827717662, -0.8086757660
    ) * lms_;
}
fn oklab_to_linear(c: vec3<f32>) -> vec3<f32> {
    let lms_ = mat3x3<f32>(
        0.2104542553,  0.7936177850, -0.0040720468,
        1.9779984951, -2.4285922050,  0.4505937099,
        0.0259040371,  0.7827717662, -0.8086757660
    ) * c;
    let lms = lms_ * lms_ * lms_;
    return mat3x3<f32>(
        1.2270138511, -0.5577992887,  0.2812561490,
       -0.0405801784,  1.1122568696, -0.0716766787,
       -0.0763812845, -0.4214819784,  1.5861632204
    ) * lms;
}
fn oklab_mix(a: vec3<f32>, b: vec3<f32>, t: f32) -> vec3<f32> {
    let a_ok = linear_to_oklab(srgb_to_linear(a));
    let b_ok = linear_to_oklab(srgb_to_linear(b));
    return linear_to_srgb(oklab_to_linear(mix(a_ok, b_ok, t)));
}

// ─── Psychedelic spectral palette — hue wheel with audio-driven phase split ───
fn psychePalette(t: f32, drive: f32) -> vec3<f32> {
    let phase = vec3<f32>(0.0, 2.094 + drive * 0.9, 4.189 - drive * 0.9);
    return 0.5 + 0.5 * cos(TAU * t + phase);
}

fn blackbody(t: f32) -> vec3<f32> {
    let temp = clamp(t, 0.0, 1.0);
    let g = mix(0.3, 1.0, smoothstep(0.0, 0.5, temp));
    let b = mix(0.0, 0.8, smoothstep(0.3, 1.0, temp));
    return vec3<f32>(1.0, g, b) * (0.5 + temp * 0.5);
}

fn fresnel_rim(n: vec3<f32>, viewDir: vec3<f32>, power: f32) -> f32 {
    return pow(1.0 - max(dot(n, viewDir), 0.0), power);
}

// Mandelbulb distance estimator with orbit-trap accumulation (geometric detail)
fn mandelbulbDE(p: vec3<f32>) -> f32 {
    var z = p;
    var dr = 1.0;
    var r = 0.0;
    var trap = 1e9;
    var esc = f32(g_iters);
    var ring = vec3<f32>(1e9);
    for (var i: i32 = 0; i < g_iters; i = i + 1) {
        r = length(z);
        if (r > g_bailout) {
            // Idea 1: smooth (continuous) escape-time count, nu in (i-1, i]
            let lr = log(max(r, 1.0001)) / log(g_bailout);
            esc = clamp(f32(i) - log(max(lr, 1e-6)) / log(max(g_power, 1.01)), 0.0, f32(g_iters));
            break;
        }
        trap = min(trap, length(z - vec3<f32>(0.0, 0.35, 0.0)));
        // Idea 6: torus distances |(|z.xz| - R, z.y)| for the three band rings
        let rq = vec3<f32>(length(z.xz)) - RING_R;
        ring = min(ring, sqrt(rq * rq + vec3<f32>(z.y * z.y)));
        let theta = acos(clamp(z.y / max(r, 1e-6), -1.0, 1.0));
        let phi = atan2(z.z, z.x);
        let zr = pow(r, g_power);
        dr = pow(r, g_power - 1.0) * g_power * dr + 1.0;
        let st = sin(theta * g_power);
        let ct = cos(theta * g_power);
        let sp = sin(phi * g_power);
        let cp = cos(phi * g_power);
        z = zr * vec3<f32>(st * cp, ct, st * sp) + p;
    }
    g_trap = trap;
    g_esc = esc;
    g_ring = ring;
    var d = 0.5 * log(max(r, 1e-6)) * r / max(dr, 1e-6);
    // Greeble shell: high-frequency ridging carved into the surface (geometric detail)
    let ridge = sin(p.x * 24.0 + g_time * 3.0) * sin(p.y * 24.0 - g_time * 2.6) * sin(p.z * 24.0 + g_time * 3.4);
    d -= ridge * 0.0035 * (1.0 + g_shock * 2.0);
    return d;
}

fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.0012, 0.0);
    return normalize(vec3<f32>(
        mandelbulbDE(p + e.xyy) - mandelbulbDE(p - e.xyy),
        mandelbulbDE(p + e.yxy) - mandelbulbDE(p - e.yxy),
        mandelbulbDE(p + e.yyx) - mandelbulbDE(p - e.yyx)
    ));
}

// Idea 8 helper: the shape of a lobe without its engraving (a normal over 0.03 instead of 0.0012, four DE calls).
fn lobeNormal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(1.0, -1.0) * 0.03;
    return normalize(e.xyy * mandelbulbDE(p + e.xyy) + e.yyx * mandelbulbDE(p + e.yyx)
                   + e.yxy * mandelbulbDE(p + e.yxy) + e.xxx * mandelbulbDE(p + e.xxx) + vec3<f32>(1e-7));
}

// Idea 9 helper: round pits on a jittered 3D grid. x = how deep inside a pit, y = its lip on the side turned to `toLight`.
fn pitting(p: vec3<f32>, toLight: vec3<f32>) -> vec2<f32> {
    let g = p * 36.0;
    let id = floor(g);
    let h = fract(sin(vec3<f32>(dot(id, vec3<f32>(127.1, 311.7, 74.7)), dot(id, vec3<f32>(269.5, 183.3, 246.1)), dot(id, vec3<f32>(113.5, 271.9, 124.6)))) * 43758.5453);
    let o = fract(g) - (0.35 + 0.3 * h);
    let r = length(o);
    let size = 0.2 + 0.14 * h.x;
    let lip = exp(-pow((r - size) * 14.0, 2.0)) * smoothstep(0.1, 0.9, dot(o, toLight) / max(r, 1e-3));
    return vec2<f32>(1.0 - smoothstep(size * 0.55, size, r), lip);
}

// Idea 2: DE soft shadow — penumbra from the closest approach of the shadow ray
fn softShadow(ro: vec3<f32>, rd: vec3<f32>, k: f32) -> f32 {
    var res = 1.0;
    var t = 0.02;
    for (var i: i32 = 0; i < 20; i = i + 1) {
        let h = mandelbulbDE(ro + rd * t);
        res = min(res, k * h / t);
        t += clamp(h, 0.01, 0.18);
        if (res < 0.003 || t > 2.5) { break; }
    }
    return clamp(res, 0.0, 1.0);
}

// Idea 7: short shadow probe for the light-shaft samples (10 DE steps)
fn shaftShadow(ro: vec3<f32>, rd: vec3<f32>) -> f32 {
    var res = 1.0;
    var t = 0.03;
    for (var i: i32 = 0; i < 10; i = i + 1) {
        let h = mandelbulbDE(ro + rd * t);
        res = min(res, 6.0 * h / t);
        t += clamp(h, 0.03, 0.25);
        if (res < 0.01 || t > 2.0) { break; }
    }
    return clamp(res, 0.0, 1.0);
}

// Idea 2: 5-tap ambient occlusion along the normal
fn calcAO(p: vec3<f32>, n: vec3<f32>) -> f32 {
    var occ = 0.0;
    var sca = 1.0;
    for (var i: i32 = 0; i < 5; i = i + 1) {
        let h = 0.01 + 0.11 * f32(i) / 4.0;
        let d = mandelbulbDE(p + n * h);
        occ += max(h - d, 0.0) * sca;
        sca *= 0.9;
    }
    return clamp(1.0 - 2.0 * occ, 0.0, 1.0);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let res = u.config.zw;
    if (id.x >= u32(res.x) || id.y >= u32(res.y)) { return; }

    let coord = vec2<i32>(id.xy);
    let uv01 = vec2<f32>(id.xy) / res;
    let uv = (uv01 - 0.5) * vec2<f32>(res.x / max(res.y, 1.0), 1.0);
    let aspect = vec2<f32>(res.x / max(res.y, 1.0), 1.0);
    let time = u.config.x;
    g_time = time;

    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    let mouseRaw = u.zoom_config.yz;
    let pointerOn = mouseRaw.x >= 0.0 && mouseRaw.y >= 0.0;           // off-canvas parks at (-1,-1)
    let mouse = select(vec2<f32>(0.5), mouseRaw, pointerOn);
    let held = u.zoom_config.w > 0.5;

    // ── spring cursor (extraBuffer[133..138] only) ─────────────────────────
    var smoothMouse = mouse;
    let hasSpring = arrayLength(&extraBuffer) > 138u;
    if (hasSpring && extraBuffer[SPRING_INIT] > 0.5) {
        smoothMouse = vec2<f32>(extraBuffer[SPRING_X], extraBuffer[SPRING_Y]);
    }
    if (hasSpring && id.x == 0u && id.y == 0u) {
        var springPos = smoothMouse;
        var springVel = vec2<f32>(extraBuffer[SPRING_VX], extraBuffer[SPRING_VY]);
        if (extraBuffer[SPRING_INIT] <= 0.5) {
            springPos = mouse;
            springVel = vec2<f32>(0.0);
        } else {
            let dt = clamp(time - extraBuffer[SPRING_T], 0.001, 0.05);
            let omega = 11.0;
            let accel = (mouse - springPos) * (omega * omega) - springVel * (2.0 * omega);
            springVel += accel * dt;
            springPos += springVel * dt;
        }
        extraBuffer[SPRING_X] = springPos.x;
        extraBuffer[SPRING_Y] = springPos.y;
        extraBuffer[SPRING_VX] = springVel.x;
        extraBuffer[SPRING_VY] = springVel.y;
        extraBuffer[SPRING_T] = time;
        extraBuffer[SPRING_INIT] = 1.0;
        smoothMouse = springPos;
    }

    // ── click shock rings: capped, deform the bulb and flash the palette ───
    var shock = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let rp = u.ripples[i];
        let age = time - rp.z;
        if (age >= 0.0 && age < 1.4) {
            let ring = abs(length((uv01 - genRippleUv(i)) * aspect) - age * 0.85);
            shock = max(shock, exp(-ring * 26.0) * (1.0 - age / 1.4));
        }
    }
    shock = min(shock, 1.0);
    g_shock = shock;

    // ── slider mapping ─────────────────────────────────────────────────────
    g_iters = i32(mix(5.0, 14.0, clamp(u.zoom_params.x, 0.0, 1.0)));
    let escapeRadius = clamp(u.zoom_params.y, 0.0, 1.0) * 2.0 + 6.0;
    // Idea 1: the same slider is the real DE bailout; exactly 2.4 (HEAD) at the saved default 0.5.
    // The set boundary barely moves with it (numpy: 99.97% same hit mask) — the escape strata slide.
    g_bailout = 2.4 * exp2((clamp(u.zoom_params.y, 0.0, 1.0) - 0.5) * 1.4);
    let glowStrength = u.zoom_params.z * 2.0;
    let textureBlend = clamp(u.zoom_params.w, 0.0, 1.0);

    // Fast motion: steady orbit, bass kicks the yaw as a bounded push.
    // (fix: HEAD's time * (0.55 + bass * 1.6 + held * 0.9) jumped the whole orbit
    // phase on every bass change or press.)
    let mouseRotY = (smoothMouse.x - 0.5) * PI * 2.0 + time * 0.55 + bass * 0.6;
    // Pointer-down tilts the camera over the top (screen-up after the y fix).
    let mouseRotX = -(smoothMouse.y - 0.5) * 1.5708 + sin(time * 0.9) * 0.25;

    // Held pulls the camera into the fractal; shock rings punch it back out
    let dolly = 2.5 - select(0.0, 0.7, held) + shock * 0.9;
    var ro = vec3<f32>(0.0, 0.0, -dolly);
    var rd = normalize(vec3<f32>(uv.x, -uv.y, 1.25)); // uv.y grows downward; world +y = screen up

    let cam = rotY(mouseRotY) * rotX(mouseRotX);
    ro = cam * ro;
    rd = cam * rd;

    // IDEA 6 — pointer lantern: the pointer's own camera ray met with the bounding sphere (r = 1.5) puts a point light just off the bulb under the cursor.
    let curRd = cam * normalize(vec3<f32>((mouse.x - 0.5) * aspect.x, mouse.y - 0.5, 1.25));
    let bL = dot(ro, curRd);
    let tL = -bL - sqrt(max(bL * bL - (dot(ro, ro) - 2.25), 0.0));
    let lanternPos = normalize(ro + curRd * tL + vec3<f32>(1e-5)) * 1.75;
    let lanternOn = select(0.0, 1.0, pointerOn);
    // IDEA 10 — which way the lantern sits across the view (0 when it hangs in the middle); the counter-rim takes the other side.
    let viewAxis = normalize(-ro);
    let lanternAcross = lanternPos - viewAxis * dot(lanternPos, viewAxis);
    let lanternSide = lanternAcross / max(length(lanternAcross), 1e-3) * smoothstep(0.02, 0.10, length(lanternAcross));

    // Fast power morph — audio-mutated exponent sweeps several times per second
    g_power = 8.0 + bass * 5.0 + sin(time * 2.4) * 2.6 + mids * 2.0 + shock * 3.0;

    var t = 0.0;
    var hit = false;
    var surfTrap = 0.0;
    var glowAccum = 0.0;
    var surfEsc = 0.0;
    var surfRing = vec3<f32>(1e9);
    // Idea 3: closest approach of the ray to the bulb, with the trap / radius seen there
    var minD = 1e9;
    var minTrap = 0.0;
    var minR = 0.0;
    var minT = 0.0;
    // Second pass gates: exactly 0 in silence with nothing held.
    let bassOn = clamp(bass, 0.0, 1.0) / (clamp(bass, 0.0, 1.0) + 0.3);
    let midsOn = clamp(mids, 0.0, 1.0) / (clamp(mids, 0.0, 1.0) + 0.25);
    let trebleOn = clamp(treble, 0.0, 1.0) / (clamp(treble, 0.0, 1.0) + 0.25);
    let rimOn = (select(0.0, 1.0, held) + 0.45 * trebleOn) * lanternOn;
    for (var i: i32 = 0; i < 90; i = i + 1) {
        let p = ro + rd * t;
        let d = mandelbulbDE(p);
        glowAccum += exp(-abs(d) * 22.0) * 0.012;
        if (d < 0.0009) {
            hit = true;
            surfTrap = g_trap;
            surfEsc = g_esc;
            surfRing = g_ring;
            break;
        }
        if (d < minD) {
            minD = d;
            minTrap = min(g_trap, 4.0);
            minR = length(p);
            minT = t;
        }
        t += d * 0.92;
        if (t > escapeRadius) { break; }
    }

    var col = vec3<f32>(0.0);
    var depth = 0.0;
    var hitFresnel = 0.0;

    if (hit) {
        let p = ro + rd * t;
        let n = calcNormal(p);
        let viewDir = -rd;

        // Psychedelic orbit-trap spectrum, hue racing with treble
        // (fix: time * (0.35 + treble * 0.9) jumped the hue on treble changes)
        let orbit = fract(length(p) * 0.7 + surfTrap * 1.4 + time * 0.35 + treble * 0.6);
        let orbitCol = psychePalette(orbit, mids * 1.4 + shock);
        let bb = blackbody(orbit * 0.8 + bass * 0.3);
        let fractalCol = oklab_mix(orbitCol, bb, 0.32 + bass * 0.2);

        let texUV = vec2<f32>(atan2(n.z, n.x) / TAU + 0.5, n.y * 0.5 + 0.5);
        let videoCol = textureSampleLevel(readTexture, u_sampler, texUV, 0.0).rgb;
        col = mix(fractalCol, videoCol, textureBlend);

        let lig = normalize(vec3<f32>(0.8, 0.7, -0.6));
        let dif = max(dot(n, lig), 0.0);
        let hal = normalize(lig + viewDir);
        let spec = pow(max(dot(n, hal), 0.0), 48.0);
        // Idea 2: lobes shadow each other, crevices between greebled lobes occlude
        let pn = p + n * 0.003;
        // Shadow keeps a 0.4 sky-fill floor: numpy shows ~60% of lit-facing points are occluded by
        // neighbouring lobes, so a hard shadow would drown the key light.
        let sha = 0.4 + 0.6 * select(0.0, softShadow(pn, lig, 8.0), dif > 0.0);
        let ao = calcAO(pn, n);
        let albedo = col;
        col = col * (0.28 * (0.4 + 0.6 * ao) + dif * 0.72 * sha) + vec3<f32>(1.0, 0.95, 0.9) * spec * sha * (0.35 + treble * 0.6);

        // IDEA 5 — crevice embers: where the lobes close in (low ambient occlusion) the surface glows like cooling lava, pulsing at a constant rate, swelling with bass.
        let crev = clamp(1.0 - ao, 0.0, 1.0);
        let embers = crev * crev * (0.6 + 0.4 * sin(surfTrap * 30.0 - time * 1.8)) * (0.5 + bass * 1.2);
        col += blackbody(0.35 + crev * 0.5) * embers * 0.8;

        // IDEA 6 — the lantern's light: diffuse and a soft highlight from the point light under the cursor, flaring while held.
        let toL = lanternPos - p;
        let dL2 = dot(toL, toL);
        let dirL = toL * inverseSqrt(dL2 + 1e-4);
        let lantern = max(dot(n, dirL), 0.0) / (1.0 + 2.2 * dL2) * lanternOn * (1.0 + select(0.0, 1.2, held));
        let specL = pow(max(dot(n, normalize(dirL + viewDir)), 0.0), 32.0);
        col += vec3<f32>(1.0, 0.82, 0.55) * ((albedo * 0.6 + vec3<f32>(0.12)) * lantern * 1.0 + specL * lantern * 0.5);

        // Micro-detail bands read off the orbit trap — reads as engraved geometry
        let bands = 0.5 + 0.5 * sin(surfTrap * 90.0 - time * 6.0);
        col *= 0.78 + bands * 0.44;

        // Idea 1: escape-time strata — onion shells of the escape count, each shell ramps dark->light
        // toward its outer edge, with a thin hue-stepped contour at every integer escape crossing.
        if (surfEsc < f32(g_iters) - 0.001) {
            let sf = fract(surfEsc);
            let shell = floor(surfEsc);
            col *= 0.74 + 0.26 * smoothstep(0.0, 1.0, sf);
            let edge = abs(fract(surfEsc + 0.5) - 0.5);
            let contour = 1.0 - smoothstep(0.0, 0.06, edge);
            col += psychePalette(orbit + shell * 0.083, mids) * contour * 0.55;
            // IDEA 7 — strata wave: a band of light travels outward through the escape-time shells (the outer shells have the smaller counts).
            let wave = pow(0.5 + 0.5 * cos(TAU * (surfEsc * 0.2 + time * 0.4)), 8.0);
            col += psychePalette(orbit + 0.5 + shell * 0.083, mids) * wave * 0.3 * (1.0 + shock);
        }

        hitFresnel = fresnel_rim(n, viewDir, 2.0 + bass * 2.0);
        col += psychePalette(orbit + 0.4, treble) * hitFresnel * 0.75 * (1.0 + bass);
        // Idea 4: cusp-caustic glints where tight lobes focus highlights.
        let cusp = pow(max(0.0, 1.0 - abs(dot(n, normalize(p)))), 8.0);
        col += vec3<f32>(1.0, 0.96, 0.8) * cusp * (0.12 + spec * 0.25);

        // Idea 6: three-band ring traps — orbits that pass through the bass / mids /
        // treble tori leave engraved filigree that lights with that band's level.
        let ringLine = exp(-surfRing * 30.0);
        let bands3 = vec3<f32>(bass, mids, treble) * 1.4 + vec3<f32>(0.12);
        col += blackbody(0.85) * ringLine.x * bands3.x * 0.8;
        col += psychePalette(orbit + 0.33, mids) * ringLine.y * bands3.y * 0.8;
        col += vec3<f32>(0.75, 0.9, 1.0) * ringLine.z * bands3.z * 0.8;

        // ── Second pass (2026-12-27): form drawn with shade and thin lines, because the frame is already near the top of the tone curve ──
        if (bassOn + midsOn + rimOn > 0.0) {
            let nl = lobeNormal(p);
            // IDEA 8 — terminator: a narrow warm line where the key light grazes a lobe, cool shade just past it.
            let graze = dot(nl, lig);
            let line = (graze - 0.05) / 0.055;
            let night = 1.0 - smoothstep(-0.16, 0.02, graze);
            col = mix(col, col * vec3<f32>(0.24, 0.36, 0.62), night * 0.8 * bassOn);
            col = mix(col, vec3<f32>(1.5, 0.5, 0.12), exp(-line * line) * 0.8 * bassOn);
            // IDEA 9 — micro-pitting: only in the creases; fades out where a pit would be under about three pixels.
            let deep = smoothstep(0.08, 0.35, crev) * midsOn * smoothstep(2.5, 6.0, res.y * 1.25 / (36.0 * max(t, 0.1)));
            if (deep > 0.0) {
                let pit = pitting(p, lig);
                col = col * (1.0 - 0.82 * pit.x * deep) + blackbody(0.45 + 0.3 * bass) * pit.y * deep * 1.1;
            }
            // IDEA 10 — counter-rim on the surface: the silhouette on the side away from the lantern.
            let pAcross = p - viewAxis * dot(p, viewAxis);
            let away = smoothstep(0.1, 0.8, -dot(pAcross, lanternSide) / max(length(pAcross), 1e-3));
            let facing = dot(nl, viewDir);
            let outer = smoothstep(0.75, 1.0, length(p - rd * dot(p, rd)));   // the bulb's own outline, not the outlines of lobes in front of others
            let edgeOn = pow(1.0 - clamp(facing, 0.0, 1.0), 2.5) * smoothstep(-0.25, 0.0, facing) * outer;
            col = mix(col, vec3<f32>(0.10, 0.45, 2.2), clamp(edgeOn * away * rimOn * 1.2, 0.0, 0.9));
        }
        // IDEA 11 — sutures: a power-n bulb has n - 1 lobes round its axis. After a click the seams between them open from pole to pole behind a moving front, then close.
        for (var i = 0u; i < rippleCount; i = i + 1u) {
            let age = time - u.ripples[i].z;
            if (age < 0.0 || age > 3.0) { continue; }
            let lobes = g_power - 1.0;
            let rxz = length(p.xz);
            let seamD = abs(fract(lobes * atan2(p.z, p.x) / TAU) - 0.5) * TAU / lobes * rxz;
            let since = age - (0.5 + 0.5 * p.y / max(length(p), 1e-3)) * 1.3;   // seconds since the front passed this latitude
            let open = smoothstep(0.0, 0.1, since) * exp(-max(since, 0.0) * 0.9) * (1.0 - smoothstep(2.4, 3.0, age));
            let seam = exp(-pow(seamD / (0.009 + 0.020 * open), 2.0)) * smoothstep(0.12, 0.35, rxz);
            let tip = exp(-pow((since - 0.05) / 0.09, 2.0));
            col = mix(col, vec3<f32>(0.05, 0.015, 0.03), seam * open * 0.85);
            col = mix(col, vec3<f32>(2.2, 0.35, 0.9), min(seam * 1.4 + 0.10, 1.0) * tip * 0.85);
        }

        depth = clamp(t / escapeRadius, 0.0, 1.0);   // the app's depth is 0 = near, 1 = far
    } else {
        let bgUV = uv * 0.5 + vec2<f32>(0.5);
        col = textureSampleLevel(readTexture, u_sampler, bgUV, 0.0).rgb * 0.22;
        let glow = glowStrength * 0.02 / (t * t + 0.1);
        col += psychePalette(time * 0.12 + length(uv) * 0.6, mids) * glow * (1.0 + bass);

        // Idea 3: trap-coloured silhouette halo — grazing rays glow in the hue the surface
        // would have at their closest approach (same orbit-trap formula as the hit branch)
        let haloOrbit = fract(minR * 0.7 + minTrap * 1.4 + time * 0.35 + treble * 0.6);
        let halo = exp(-max(minD, 0.0) * 30.0) * glowStrength * 0.9;
        col += psychePalette(haloOrbit, mids * 1.4 + shock) * halo * (1.0 + bass * 0.5);
        // IDEA 10 — counter-rim off the surface: a hairline a few pixels outside the silhouette, on the side away from the lantern.
        if (rimOn > 0.0 && minD < 1.0) {
            let pMin = ro + rd * minT;
            let mAcross = pMin - viewAxis * dot(pMin, viewAxis);
            let away = smoothstep(0.1, 0.8, -dot(mAcross, lanternSide) / max(length(mAcross), 1e-3));
            let wide = max(minT / (res.y * 1.25) * 0.7, 0.0022);
            let hair = (minD - 2.5 * wide) / wide;
            col = mix(col, col * 0.2, exp(-minD / wide) * away * min(rimOn, 1.0) * 0.8);   // a dark gap keeps the line off the lobes
            col = mix(col, vec3<f32>(0.25, 0.95, 2.6), exp(-hair * hair) * away * min(rimOn, 1.0) * 0.9);
        }
        depth = 1.0;
    }

    // Idea 7: lobe-shadowed light shafts — the key light in-scatters inside the
    // bulb's bounding sphere and is blocked by the lobes, so shafts stream
    // through the gaps. The view ray is clipped to the r = 1.5 sphere first, so
    // all 3 samples land inside it; static per-pixel interleaved-gradient jitter
    // (no time term) keeps the estimate stable frame to frame.
    let lig7 = normalize(vec3<f32>(0.8, 0.7, -0.6));
    let segEnd = select(min(t, escapeRadius), t, hit);
    let bOc = dot(ro, rd);
    let disc = bOc * bOc - (dot(ro, ro) - 2.25);
    var shafts = 0.0;
    if (disc > 0.0) {
        let sq = sqrt(disc);
        let s0 = max(-bOc - sq, 0.0);
        let s1 = min(-bOc + sq, segEnd);
        if (s1 > s0) {
            let jit = fract(52.9829189 * fract(dot(vec2<f32>(f32(id.x), f32(id.y)), vec2<f32>(0.06711056, 0.00583715))));
            for (var k: i32 = 0; k < 3; k = k + 1) {
                let ps = ro + rd * mix(s0, s1, (f32(k) + jit) / 3.0);
                let rs = length(ps);
                shafts += shaftShadow(ps, lig7) * exp(-rs * 1.2) * smoothstep(0.15, 0.35, rs);
            }
            shafts = shafts / 3.0 * (s1 - s0);
        }
    }
    let phaseFS = 0.35 + 0.65 * pow(max(dot(rd, lig7), 0.0), 3.0);
    col += blackbody(0.55 + bass * 0.35) * shafts * phaseFS * glowStrength * 0.55 * (1.0 + bass * 0.8);

    // Volumetric spectral haze gathered along the march
    col += psychePalette(time * 0.2 + glowAccum, treble * 1.5) * min(glowAccum, 2.0) * (0.25 + glowStrength * 0.2);

    // Shock ring flare
    col += psychePalette(time * 0.9, 1.0) * shock * 1.3;

    // Treble sparkle
    let sparkle = hash(vec2<f32>(f32(id.x), f32(id.y)) + time);
    col += vec3<f32>(1.0, 0.9, 0.7) * treble * step(0.9965 - treble * 0.002, sparkle);

    // Cursor bloom — the pointer lights the volume even when not pressed
    let cursorDist = length((uv01 - genFlipY(smoothMouse)) * aspect);
    let cursorGlow = exp(-cursorDist * 7.0) * (0.18 + select(0.0, 0.45, held)) * lanternOn;
    col += psychePalette(time * 0.5 + cursorDist, bass) * cursorGlow;

    // ── temporal feedback — exact load, no filtering ───────────────────────
    let prev = textureLoad(dataTextureC, coord, 0);
    let trailAmount = 0.06 + bass * 0.05;
    col = mix(col, prev.rgb * 0.93, trailAmount);
    // A packing (fix: HEAD stored post-ACES colour here and re-ACES'd it next frame):
    // store the HDR scene colour so C decodes as the same space it is blended into.
    let hdrScene = clamp(col, vec3<f32>(0.0), vec3<f32>(64.0));

    let caStr = 0.004 * (1.0 + bass) + shock * 0.01;
    // Idea 5: chromatic wedge dispersion tied to radial view angle.
    let wedge = (uv.x * uv.x - uv.y * uv.y);
    col = vec3<f32>(col.r + caStr * (1.0 + wedge * 0.6), col.g, col.b - caStr * 0.5 * (1.0 - wedge * 0.4));

    col = acesToneMap(clamp(col, vec3<f32>(0.0), vec3<f32>(64.0)) * (1.3 + mids * 0.25));

    // Semantic alpha: surface presence + spectral energy, transparent in the void
    let luma = dot(col, vec3<f32>(0.299, 0.587, 0.114));
    let alpha = clamp(
        select(0.0, 0.45 + hitFresnel * 0.35, hit)
        + luma * 0.45 + min(glowAccum, 1.0) * 0.25 + shock * 0.25,
        0.0, 1.0);

    textureStore(writeTexture, coord, vec4<f32>(col, alpha));
    textureStore(dataTextureA, coord, vec4<f32>(hdrScene, alpha));
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
