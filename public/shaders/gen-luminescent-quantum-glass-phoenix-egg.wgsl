// ═══════════════════════════════════════════════════════════════════
//  Luminescent Quantum-Glass Phoenix-Egg
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-18, 2026-12-14
//  Ideas: voronoi shell cracks leaking ember light; glass caustic threads; ember afterglow memory from exact C; hatching pip (bass-shivered shell + white-hot hole); feather-barb filaments in the core volume; anisotropic Henyey-Greenstein embryo scattering & twisted chalaza suspension cords (§12.2F Henyey–Greenstein phase); 5-tap eggshell crevice AO & blunt-end air-cell meniscus (§12.2E 5-tap AO); embryo heartbeat (a constant-rate lub-dub swells the core, lifts its glow and makes the crack seams throb); tap ring (a click taps the glass: a ring of light runs outward over the shell from the tapped point and sets the crack seams alight); pip fracture arms (jagged fracture arms radiate from the hatching pip, longer with Core Activity and bass)
//  A packing: raw fields — x=ember heat (decayed, read back from C.x), y=core density, z=fog accum, w=alpha (not tone-mapped)
//  Rescue (2026-12-14): (1) the core noise ran at time * Core Activity, so moving the slider at a large t slid the noise by t * delta and re-randomised the whole core; it
//       runs at the fixed rate 0.5 now (HEAD's rate at the default) and the slider scales the turbulence amplitude (0.4 * (0.5 + activity), HEAD's 0.4 at the default).
//       (2) a pointer that has left the canvas parks at (-1,-1), which the orbit read as m = (-3,-3): the camera spun nearly a full turn and the egg flipped to its
//       back; a parked pointer is read as the centre (m = 0), the same as an idle one.
// ═══════════════════════════════════════════════════════════════════
// History: Visualist upgrade — multi-source lighting, volumetric internal
// plasma fog, iridescent glass shell, Fresnel rim, god rays, ACES + hue clamp + IGN dither.

#include "_prelude.wgsl"
// zoom_params: x=Plasma Hue, y=Core Activity, z=Glass Refraction, w=Glow Intensity

const PI: f32 = 3.14159265359;

fn rot(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn hash3(p: vec3<f32>) -> vec3<f32> {
    var q = fract(p * vec3<f32>(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yxz + vec3<f32>(33.33));
    return fract((q.xxy + q.yxx) * q.zyx);
}

fn snoise(p: vec3<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (vec3<f32>(3.0) - 2.0 * f);
    let n = mix(
        mix(mix(dot(hash3(i + vec3<f32>(0.0,0.0,0.0)), f - vec3<f32>(0.0,0.0,0.0)),
                dot(hash3(i + vec3<f32>(1.0,0.0,0.0)), f - vec3<f32>(1.0,0.0,0.0)), u.x),
            mix(dot(hash3(i + vec3<f32>(0.0,1.0,0.0)), f - vec3<f32>(0.0,1.0,0.0)),
                dot(hash3(i + vec3<f32>(1.0,1.0,0.0)), f - vec3<f32>(1.0,1.0,0.0)), u.x), u.y),
        mix(mix(dot(hash3(i + vec3<f32>(0.0,0.0,1.0)), f - vec3<f32>(0.0,0.0,1.0)),
                dot(hash3(i + vec3<f32>(1.0,0.0,1.0)), f - vec3<f32>(1.0,0.0,1.0)), u.x),
            mix(dot(hash3(i + vec3<f32>(0.0,1.0,1.0)), f - vec3<f32>(0.0,1.0,1.0)),
                dot(hash3(i + vec3<f32>(1.0,1.0,1.0)), f - vec3<f32>(1.0,1.0,1.0)), u.x), u.y), u.z);
    return n;
}

fn fbm(p: vec3<f32>) -> f32 {
    var v = 0.0;
    var a = 0.5;
    var shift = vec3<f32>(100.0);
    var p2 = p;
    for (var i = 0; i < 5; i++) {
        v += a * snoise(p2);
        p2 = p2 * vec3<f32>(2.0) + shift;
        a *= 0.5;
    }
    return v;
}

fn hsv2rgb(c: vec3<f32>) -> vec3<f32> {
    let k = vec4<f32>(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
    let p = abs(fract(c.xxx + k.xyz) * vec3<f32>(6.0) - k.www);
    return c.z * mix(k.xxx, clamp(p - k.xxx, vec3<f32>(0.0), vec3<f32>(1.0)), c.y);
}

fn rgb2hsv(c: vec3<f32>) -> vec3<f32> {
    let v = max(c.r, max(c.g, c.b));
    let minc = min(c.r, min(c.g, c.b));
    let s = select(0.0, (v - minc) / v, v > 0.0);
    let delta = v - minc;
    var h = 0.0;
    if (delta > 0.0) {
        if (v == c.r) { h = (c.g - c.b) / delta; }
        else if (v == c.g) { h = 2.0 + (c.b - c.r) / delta; }
        else { h = 4.0 + (c.r - c.g) / delta; }
    }
    h = fract(h / 6.0 + 1.0);
    return vec3<f32>(h, s, v);
}

fn hue_preserving_clamp(c: vec3<f32>, max_val: f32) -> vec3<f32> {
    let hsv = rgb2hsv(c);
    return hsv2rgb(vec3<f32>(hsv.x, hsv.y, min(hsv.z, max_val)));
}

fn aces_tone_map(x: vec3<f32>) -> vec3<f32> {
    let a = vec3<f32>(2.51);
    let b = vec3<f32>(0.03);
    let c = vec3<f32>(2.43);
    let d = vec3<f32>(0.59);
    let e = vec3<f32>(0.14);
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn ign_dither(uv: vec2<f32>) -> f32 {
    let p = floor(uv);
    return fract(52.9829189 * fract(0.06711056 * p.x + 0.00583715 * p.y));
}

fn iridescent_shell(cosTheta: f32, hueBase: f32, time: f32) -> vec3<f32> {
    let t = 1.0 - cosTheta;
    let hue = fract(hueBase + 0.18 * sin(t * 8.0 + time * 0.6) + 0.12 * cos(t * 5.0 - time * 0.4));
    return hsv2rgb(vec3<f32>(hue, 0.7, 1.0));
}

// Idea 1 helper: 3D cellular crack field. Returns F2-F1 edge distance
// (0 on a crack seam) so hairline fractures follow Voronoi cell borders.
fn crackEdge(p: vec3<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    var f1 = 8.0;
    var f2 = 8.0;
    for (var z = -1; z <= 1; z++) {
        for (var y = -1; y <= 1; y++) {
            for (var x = -1; x <= 1; x++) {
                let g = vec3<f32>(f32(x), f32(y), f32(z));
                let o = hash3(i + g);
                let d = length(g + o - f);
                let lower = d < f1;
                f2 = select(min(f2, d), f1, lower);
                f1 = select(f1, d, lower);
            }
        }
    }
    return f2 - f1;
}

// Idea 2 helper: glass caustic filaments — thin bright lines where two drifting
// noise wavefronts cross zero together (light focused by the uneven shell).
fn causticThreads(p: vec3<f32>, time: f32) -> f32 {
    let a = snoise(p * vec3<f32>(3.2) + vec3<f32>(0.0, time * 0.35, 0.0));
    let b = snoise(p * vec3<f32>(5.7) - vec3<f32>(time * 0.22, 0.0, time * 0.18));
    let line = 1.0 - clamp(abs(a + 0.6 * b) * 6.0, 0.0, 1.0);
    return line * line * line * line;
}

// Idea 4: hatching pip. One fixed point on the shell (egg space) where the
// chick is breaking out: the shell shivers around it on bass and a white-hot
// hole opens with Core Activity.
const PIP_DIR: vec3<f32> = vec3<f32>(0.29, -0.10, 0.95);

// Idea 5: embryo heartbeat envelope for this frame (set once in main, read by mapCore every march step).
var<private> gBeat: f32 = 0.0;

// Egg outer shell SDF
fn mapEgg(p: vec3<f32>) -> f32 {
    var p2 = p;
    p2.y *= 1.0 - 0.2 * p.y;
    let base = length(p2) - 1.5;
    let noise = snoise(p * vec3<f32>(5.0)) * 0.05;
    let pipNear = smoothstep(0.55, 0.98, dot(normalize(p + vec3<f32>(1e-5)), normalize(PIP_DIR)));
    let tremor = clamp(plasmaBuffer[0].x, 0.0, 1.0) * 0.02 * sin(p.y * 14.0 + p.x * 9.0 + u.config.x * 26.0) * pipNear;
    return base + noise + tremor;
}

// Inner plasma core SDF
fn mapCore(p: vec3<f32>) -> f32 {
    let act = u.zoom_params.y;
    let t = u.config.x * 0.5;
    let base = length(p) - 0.7 - plasmaBuffer[0].x * 0.12 - gBeat * 0.05; // bass swells the core, the heartbeat thumps it
    let noise = fbm(p * vec3<f32>(3.0) + vec3<f32>(0.0, t, 0.0)) * (0.4 * (0.5 + clamp(act, 0.0, 1.5)));
    return base + noise;
}

fn getNormalEgg(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    let n = vec3<f32>(
        mapEgg(p + e.xyy) - mapEgg(p - e.xyy),
        mapEgg(p + e.yxy) - mapEgg(p - e.yxy),
        mapEgg(p + e.yyx) - mapEgg(p - e.yyx)
    );
    return normalize(n);
}

// ── Idea 6 helper: Henyey-Greenstein phase function (§12.2F Henyey–Greenstein phase) ──
fn hgPhase(cosTheta: f32, g: f32) -> f32 {
    let g2 = g * g;
    return (1.0 - g2) / (12.56637 * pow(max(1.0 + g2 - 2.0 * g * cosTheta, 1e-3), 1.5));
}

// ── Idea 7 helper: 5-Tap Eggshell Crevice AO (§12.2E 5-tap AO) ──
fn calcEggAO(p: vec3<f32>, n: vec3<f32>) -> f32 {
    var occ = 0.0;
    var w = 1.0;
    for (var i = 1; i <= 5; i++) {
        let h = 0.025 * f32(i);
        let d = mapEgg(p + n * h);
        occ += (h - d) * w;
        w *= 0.65;
    }
    return clamp(1.0 - 2.5 * occ, 0.25, 1.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let dim = textureDimensions(writeTexture);
    if (global_id.x >= dim.x || global_id.y >= dim.y) {
        return;
    }

    let fragCoord = vec2<f32>(f32(global_id.x), f32(global_id.y));
    let iResolution = vec2<f32>(u.config.z, u.config.w);
    var uv = (fragCoord - 0.5 * iResolution) / iResolution.y;

    let time = u.config.x;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    // Mouse is canvas uv 0..1 -> -1..1 orbit (was divided by resolution: dead)
    // A pointer that has left the canvas parks at (-1,-1): read it as the centre (HEAD spun the orbit to m = (-3,-3) and flipped the view).
    let pointerOn = u.zoom_config.y >= 0.0 && u.zoom_config.z >= 0.0;
    let m = select(vec2<f32>(0.0), vec2<f32>(u.zoom_config.y, u.zoom_config.z) * vec2<f32>(2.0) - vec2<f32>(1.0), pointerOn);
    let held = select(0.0, 1.0, u.zoom_config.w > 0.5);

    // Idea 3: previous ember heat — exact load of our own raw A packing
    let prevField = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0);

    var ro = vec3<f32>(0.0, 0.0, 4.0);
    var rd = normalize(vec3<f32>(uv, -1.0));

    // Rotate camera based on mouse and time
    let rotX = rot(-m.y * 2.0);
    let rotY = rot(time * 0.1 + m.x * 3.0);

    ro = vec3<f32>(ro.x, ro.y * rotX[0][0] + ro.z * rotX[1][0], ro.y * rotX[0][1] + ro.z * rotX[1][1]);
    ro = vec3<f32>(ro.x * rotY[0][0] + ro.z * rotY[1][0], ro.y, ro.x * rotY[0][1] + ro.z * rotY[1][1]);

    rd = vec3<f32>(rd.x, rd.y * rotX[0][0] + rd.z * rotX[1][0], rd.y * rotX[0][1] + rd.z * rotX[1][1]);
    rd = vec3<f32>(rd.x * rotY[0][0] + rd.z * rotY[1][0], rd.y, rd.x * rotY[0][1] + rd.z * rotY[1][1]);

    let refr = u.zoom_params.z;
    let glow = u.zoom_params.w;
    let hue = u.zoom_params.x;

    // IDEA 5 — embryo heartbeat: a lub-dub at a constant 1.0 s period (a strong beat, then a softer one 0.24 of a period later). Never driven by audio or by the sliders.
    let beatPh = fract(time);
    let lub = (beatPh - 0.12) / 0.05;
    let dub = (beatPh - 0.36) / 0.06;
    gBeat = exp(-lub * lub) + 0.6 * exp(-dub * dub);

    // IDEA 6 — tap ring: each live click (newest first, up to four) becomes a point on the glass: its camera ray is met with the egg's bounding sphere, then walked
    // onto the real shell in three steps. Ripple xy is canvas uv with y top-down; the pixel uv above has y up, so y is 0.5 - y.
    var tapDir = array<vec3<f32>, 4>(vec3<f32>(0.0), vec3<f32>(0.0), vec3<f32>(0.0), vec3<f32>(0.0));
    var tapAge = array<f32, 4>(0.0, 0.0, 0.0, 0.0);
    var tapN = 0;
    let aspect = iResolution.x / iResolution.y;
    let clickCount = min(u32(u.config.y), 50u);
    for (var ci = 0u; ci < clickCount; ci = ci + 1u) {
        if (tapN >= 4) { break; }
        let rp = u.ripples[clickCount - 1u - ci];
        let cAge = time - rp.z;
        if (cAge < 0.0 || cAge > 3.5) { continue; }
        var cr = normalize(vec3<f32>((rp.x - 0.5) * aspect, 0.5 - rp.y, -1.0));
        cr = vec3<f32>(cr.x, cr.y * rotX[0][0] + cr.z * rotX[1][0], cr.y * rotX[0][1] + cr.z * rotX[1][1]);
        cr = vec3<f32>(cr.x * rotY[0][0] + cr.z * rotY[1][0], cr.y, cr.x * rotY[0][1] + cr.z * rotY[1][1]);
        let bC = dot(ro, cr);
        var tC = -bC - sqrt(max(bC * bC - (dot(ro, ro) - 2.25), 0.0));
        for (var k = 0; k < 3; k++) { tC = max(tC + mapEgg(ro + cr * tC), 0.0); }
        tapDir[tapN] = normalize(ro + cr * tC + vec3<f32>(1e-5));
        tapAge[tapN] = cAge;
        tapN = tapN + 1;
    }

    // Light sources
    let keyLight = normalize(vec3<f32>(0.8, 1.0, -0.6));
    let fillLight = normalize(vec3<f32>(-0.9, 0.3, -0.4));
    let rimLightDir = normalize(vec3<f32>(0.0, -1.0, 1.0));
    let keyColor = vec3<f32>(1.3, 0.8, 0.35);
    let fillColor = vec3<f32>(0.25, 0.55, 1.35);
    let rimColor = vec3<f32>(1.2, 0.4, 1.5);

    // Raymarch outer shell
    var t = 0.0;
    var d = 0.0;
    var hitEgg = false;
    for(var i=0; i<100; i++) {
        let p = ro + rd * t;
        d = mapEgg(p);
        if (d < 0.001) {
            hitEgg = true;
            break;
        }
        if (t > 10.0) { break; }
        t += d;
    }

    var col = vec3<f32>(0.0);
    var depth = 1.0;
    var emission = 0.0;
    var density = 0.0;

    if (hitEgg) {
        let p = ro + rd * t;
        let n = getNormalEgg(p);
        depth = t * 0.1;

        // Refraction into the egg
        // Glass Refraction slider -> IOR 1.0..1.6 (old eta >1 hit total internal reflection)
        let rdIn = refract(rd, n, 1.0 / (1.0 + clamp(refr, 0.0, 1.0) * 0.6));

        // ── Idea 6: Anisotropic Henyey-Greenstein Embryo Scattering & Twisted Chalaza Suspension Cords (§12.2F Henyey–Greenstein phase) ──
        let coreHG = (0.65 + 2.2 * hgPhase(dot(rdIn, keyLight), 0.58)) * (1.0 + gBeat * 0.8);

        // Volumetric inner core raymarch
        var tIn = 0.1;
        var colCore = vec3<f32>(0.0);
        density = 0.0;

        for(var i=0; i<64; i++) {
            let pIn = p + rdIn * tIn;
            let dCore = mapCore(pIn);

            if(dCore < 0.0) {
                density += 0.04 * glow;
                let coreCol = hsv2rgb(vec3<f32>(hue + fbm(pIn)*0.2, 0.85, 1.0));
                colCore += coreCol * 0.06 * glow * coreHG;
                // Idea 5: feather barbs. Radial filaments sweep the core volume
                let barbAng = atan2(pIn.y, pIn.x);
                let barbR = length(pIn);
                let barb = pow(abs(sin(barbAng * 14.0 + barbR * 18.0 - time * 1.4)), 10.0)
                         * smoothstep(0.0, 0.6, -dCore + 0.05);
                colCore += hsv2rgb(vec3<f32>(fract(hue + 0.09), 0.65, 1.0)) * barb * 0.07 * glow * coreHG;
                density += barb * 0.012 * glow;
            }

            // Twisted polar chalaza suspension cords anchoring embryo along Y axis
            let chalazaHelix = vec2<f32>(cos(pIn.y * 8.0 + time * 0.9), sin(pIn.y * 8.0 + time * 0.9)) * 0.12;
            let dChalaza = min(length(pIn.xz - chalazaHelix), length(pIn.xz + chalazaHelix));
            let chalazaCord = exp(-dChalaza * 18.0) * smoothstep(0.35, 1.15, abs(pIn.y));
            colCore += vec3<f32>(1.0, 0.92, 0.82) * chalazaCord * 0.035 * glow;
            density += chalazaCord * 0.01 * glow;

            // Tendril emissive surface
            let tendril = max(0.0, 0.025 - abs(dCore)) * 0.6 * glow;
            colCore += hsv2rgb(vec3<f32>(hue + 0.5, 0.9, 1.0)) * tendril;
            density += tendril;

            tIn += max(0.02, abs(dCore) * 0.5);
            if(tIn > 3.0) { break; }
        }

        // Fresnel reflection on glass shell
        let fresnel = pow(1.0 - max(dot(n, -rd), 0.0), 5.0);
        let iris = iridescent_shell(fresnel, hue, time) * fresnel * 2.5;

        // ── Idea 7: 5-Tap Eggshell Crack Crevice AO & Blunt-End Air-Cell Meniscus (§12.2E 5-tap AO) ──
        let eggAO = calcEggAO(p, n);
        let airCellMeniscus = exp(-abs(p.y - 0.86) * 26.0) * (0.4 + 0.6 * fresnel);

        // External lighting on shell
        let diffKey = max(dot(n, keyLight), 0.0);
        let diffFill = max(dot(n, fillLight), 0.0) * 0.5;
        let rim = pow(1.0 - max(dot(n, rimLightDir), 0.0), 3.0);

        let shellLit = (vec3<f32>(0.05, 0.08, 0.15) * (keyColor * diffKey + fillColor * diffFill)
                     + rimColor * rim * 1.5) * eggAO;

        // Idea 1 — voronoi cracks: seams open with Core Activity + bass (+ held mouse),
        // shell darkens along the fracture and ember light from the core leaks out.
        let act = u.zoom_params.y;
        let crackW = 0.015 + 0.05 * clamp(act, 0.0, 1.5) * (1.0 + bass * 0.6) + held * 0.04;
        let edge = crackEdge(p * vec3<f32>(2.3) + vec3<f32>(0.0, 7.1, 0.0));
        let crack = 1.0 - smoothstep(crackW * 0.3, crackW, edge);
        let emberHue = fract(hue + 0.04);
        let ember = hsv2rgb(vec3<f32>(emberHue, 0.9, 1.0)) * vec3<f32>(1.6, 0.9, 0.5);
        // Idea 6 — the tap ring on the glass: a ring of light leaves each tapped point at 1.7 rad/s and sets the crack seams alight as it crosses them.
        let pn = normalize(p);
        var tap = 0.0;
        for (var ci = 0; ci < tapN; ci++) {
            let ringD = acos(clamp(dot(pn, tapDir[ci]), -1.0, 1.0)) - 1.7 * tapAge[ci];
            tap += (exp(-ringD * ringD / 0.005) + 0.3 * exp(-ringD * ringD / 0.05)) * exp(-tapAge[ci] * 0.7);
        }
        let leak = crack * (0.4 + density * 1.2) * glow * (1.0 + bass * 0.5) * (1.0 + gBeat * 0.6) * (1.0 + tap * 3.0);

        // Idea 2 — caustic threads on the glass, fed by core light, fading at grazing Fresnel
        let caustic = causticThreads(p, time) * (1.0 - fresnel) * (0.3 + density) * glow * (0.7 + mids * 0.5);
        let causticCol = mix(hsv2rgb(vec3<f32>(hue, 0.5, 1.0)), vec3<f32>(1.0, 0.95, 0.85), 0.5);

        // Idea 4: the pip. Angular radius grows with Core Activity and bass;
        // the shell is knocked out inside it and the core burns through.
        let pipCos = dot(normalize(p), normalize(PIP_DIR));
        let pipAng = acos(clamp(pipCos, -1.0, 1.0));
        let pipR = 0.06 + 0.09 * clamp(act, 0.0, 1.5) * (1.0 + bass * 0.6) + held * 0.05;
        let pipHole = 1.0 - smoothstep(pipR * 0.55, pipR, pipAng);
        let pipRim = exp(-abs(pipAng - pipR) * 40.0);
        let pipHot = vec3<f32>(1.6, 1.15, 0.8) * (pipHole * (1.0 + density) + pipRim * 0.5) * glow;

        // Idea 7 — pip fracture arms: six jagged arms radiate from the pip axis (a periodic jitter, so there is no seam), thinning with distance; their reach grows with
        // Core Activity and bass. The shell is half knocked out along them and the core burns through.
        let pipAx = normalize(PIP_DIR);
        let pipT1 = normalize(cross(pipAx, vec3<f32>(0.0, 1.0, 0.0)));
        let pipT2 = cross(pipAx, pipT1);
        let pipPhi = atan2(dot(pn, pipT2), dot(pn, pipT1));
        let armJag = snoise(vec3<f32>(pipAng * 9.0, cos(pipPhi) * 1.2 + 3.7, sin(pipPhi) * 1.2)) * 0.9;
        let armReach = pipR + 0.62 * (0.35 + clamp(act, 0.0, 1.5)) * (1.0 + bass * 0.6);
        let armRad = clamp((pipAng - pipR) / max(armReach - pipR, 1e-3), 0.0, 1.0);
        let arm = pow(abs(cos((pipPhi + armJag) * 3.0)), mix(4.0, 30.0, armRad)) * (1.0 - armRad) * smoothstep(pipR * 0.8, pipR * 1.05, pipAng);
        let armHot = vec3<f32>(1.5, 0.95, 0.55) * arm * (0.8 + density * 1.2) * glow * 2.0;
        let shellKeep = 1.0 - max(pipHole, arm * 0.85);

        col = colCore * (1.0 - crack * 0.25) + (shellLit * (1.0 - crack * 0.7) + iris * (1.0 + treble * 0.3) + vec3<f32>(0.85, 0.92, 1.0) * airCellMeniscus * 0.55) * shellKeep
            + ember * leak + causticCol * caustic * 1.4 * shellKeep + pipHot
            + armHot + mix(vec3<f32>(0.75, 0.92, 1.0), hsv2rgb(vec3<f32>(hue + 0.5, 0.6, 1.0)), 0.4) * tap * 1.4 * shellKeep;
        emission = density + fresnel * 1.5 * shellKeep + leak * 0.8 + caustic * 0.5 + pipHole * 0.8 + airCellMeniscus * 0.3 + arm * 0.6 + tap * 0.6;
    }

    // Background cosmic dust + god rays
    let bgDust = fbm(rd * vec3<f32>(10.0) + vec3<f32>(time * 0.1));
    var bg = vec3<f32>(bgDust * 0.05);

    // External volumetric fog / god rays
    var fogAccum = 0.0;
    for (var i = 0; i < 24; i++) {
        let fi = f32(i);
        let fp = ro + rd * (fi * 0.35);
        let fogDen = max(0.0, fbm(fp * 0.8 + vec3<f32>(time * 0.05)) - 0.3);
        fogAccum += fogDen * 0.03;
    }
    let fogColor = mix(vec3<f32>(0.15, 0.0, 0.25), vec3<f32>(0.0, 0.45, 0.65), 0.5);
    bg += fogColor * fogAccum * 1.5;

    // God ray bursts from behind egg
    let rayAngle = atan2(rd.y, rd.x);
    let rays = pow(max(0.0, sin(rayAngle * 8.0 + time * 0.2)), 12.0) * 0.6;
    bg += vec3<f32>(1.1, 0.7, 1.4) * rays;

    if (!hitEgg) {
        col = bg;
    } else {
        col = mix(bg, col, clamp(0.7 + emission * 0.2, 0.0, 1.0));
    }

    // Idea 3 — ember afterglow: heat decays from C.x and is re-lit by emission;
    // the cooling residue glows warm around the core and crack seams.
    let heat = max(emission, clamp(prevField.x, 0.0, 16.0) * 0.93);
    let afterglow = max(heat - emission, 0.0);
    col += hsv2rgb(vec3<f32>(fract(hue + 0.02), 0.85, 1.0)) * afterglow * glow * 0.35;

    // Audio bloom (bass, controlled)
    col += vec3<f32>(1.0, 0.5, 0.2) * bass * glow * 0.2 * clamp(emission, 0.0, 1.0);

    // HDR hue-preserving clamp
    col = hue_preserving_clamp(col, 8.0);

    // ACES tone mapping
    col = aces_tone_map(col);

    // IGN dither
    let dither = (ign_dither(vec2<f32>(global_id.xy)) - 0.5) / 255.0;
    col = clamp(col + vec3<f32>(dither), vec3<f32>(0.0), vec3<f32>(1.0));

    // Alpha: glass transparency based on Fresnel + core density + fog
    let alpha = clamp(0.2 + emission * 0.5 + afterglow * 0.2 + fogAccum * 0.3, 0.0, 1.0);

    textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(col, alpha));
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, global_id.xy, vec4<f32>(heat, density, fogAccum, alpha));
}
