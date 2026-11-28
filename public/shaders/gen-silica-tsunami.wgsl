// ═══════════════════════════════════════════════════════════════════
//  Silica Tsunami
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-08-03 (Batch 33), 2026-11-01, 2026-11-28
//  Ideas: crest foam (whitewater beads with per-bead sparkle); Beer-Lambert depth absorption;
//         per-channel Cauchy-style dispersion in the transmission; camera uv.y flipped (was upside-down);
//         foam wake persisting behind the crest as thinning lace (C, reprojected along the camera path);
//         crest cleavage (beads riding the crest split in two, showing a deep cut face with a bright rim)
//  A packing: RGB = ACES display, a = foam memory 0..1; texel (0,0).a = fract(time) for the reprojection step
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=waveHeight, y=glassRefraction, z=particleDensity, w=audioReactivity

// Utils
fn hash31(p: vec3<f32>) -> f32 {
    var p3  = fract(p * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

fn rot(a: f32) -> mat2x2<f32> {
    let s = sin(a); let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

// Wave surface height at an xz position (shared by map() and the crest foam idea)
fn waveSurface(pxz: vec2<f32>, time: f32, waveHeight: f32) -> f32 {
    return sin(pxz.x * 0.5 - time) * cos(pxz.y * 0.5 - time) * waveHeight;
}

// Bead-local frame of a world position (shared by map() and the fracture-face shading)
struct Bead {
    q: vec3<f32>,      // position relative to the bead centre
    r: f32,            // bead radius
    n: vec3<f32>,      // cleavage plane normal
    gap: f32,          // half-width of the crack, 0 away from the crest
};

fn beadAt(pos: vec3<f32>, time: f32) -> Bead {
    let waveHeight = u.zoom_params.x; // default 2.0
    let particleDensity = u.zoom_params.z; // default 1.0
    let audioReactivity = u.zoom_params.w; // default 1.5
    let audio = plasmaBuffer[0].x * audioReactivity; // bass swells the wave crests

    var p = pos;
    // Higher Particle Density means tighter repetition; default 1.0 is unchanged.
    let spacing = 1.0 / max(particleDensity, 0.1);
    let half_spacing = spacing * 0.5;

    // Mouse attractor/repulsor
    let mouseActive = u.zoom_config.w;
    let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
    let mousePos = vec3<f32>((mouse.x - 0.5) * 16.0, 0.0, -time * 5.0 + (mouse.y - 0.5) * 16.0);

    if (mouseActive > 0.5) {
        let dToMouse = length(p.xz - mousePos.xz);
        let repel = smoothstep(5.0, 0.0, dToMouse) * 2.0;
        p.y += repel;
    }

    // Wave displacement
    let swell = waveSurface(p.xz, time, 1.0);   // unit-height wave, shared with the cleavage test
    let waveOffset = swell * waveHeight;
    p.y -= waveOffset + audio * sin(p.x * 2.0);

    // Domain repetition
    let id = floor(p / spacing);
    p = fract(p / spacing) * spacing - half_spacing;

    // Base shape
    var bead: Bead;
    bead.q = p;
    let h0 = hash31(id);
    bead.r = 0.3 * (0.5 + 0.5 * h0);
    // ── Idea 5: crest cleavage. A bead riding the crest cracks along its own random plane and
    // the halves drift apart; it heals as the crest moves on.
    // map() runs this every march step, so the plane reuses the radius hash and the swell.
    let riding = smoothstep(0.3, 0.85, swell) * clamp(waveHeight * 2.0, 0.0, 1.0);
    bead.n = normalize(fract(h0 * vec3<f32>(13.7, 37.3, 71.9)) - 0.5 + vec3<f32>(0.001, 0.002, 0.003));
    // beads sliced by the near clip (t = 1.4) stay whole: a crack there is seen from inside
    let fromCam = pos - vec3<f32>(0.0, 5.0, -time * 5.0);
    bead.gap = bead.r * 0.36 * riding * smoothstep(4.0, 9.0, dot(fromCam, fromCam));
    return bead;
}

// Map function
fn map(pos: vec3<f32>, time: f32) -> f32 {
    let bead = beadAt(pos, time);
    let h = dot(bead.q, bead.n);
    let half = length(bead.q - bead.n * (select(-1.0, 1.0, h >= 0.0) * bead.gap)) - bead.r;
    // max with (gap - |h|) opens the crack. Uncracked beads must return the plain sphere: the
    // max would leave a false flat face inside it, which near-clipped beads put on screen.
    return select(half, max(half, bead.gap - abs(h)), bead.gap > 0.0);
}

// Foam memory with manual bilinear taps
fn foamAt(pix: vec2<f32>, size: vec2<i32>) -> f32 {
    let base = floor(pix);
    let f = pix - base;
    let i = vec2<i32>(base);
    if (i.x < 0 || i.y < 0 || i.x >= size.x - 1 || i.y >= size.y - 1) { return 0.0; }
    if (i.x == 0 && i.y == 0) { return 0.0; }   // clock texel
    let a = textureLoad(dataTextureC, i, 0).a;
    let b = textureLoad(dataTextureC, i + vec2<i32>(1, 0), 0).a;
    let c = textureLoad(dataTextureC, i + vec2<i32>(0, 1), 0).a;
    let d = textureLoad(dataTextureC, i + vec2<i32>(1, 1), 0).a;
    return clamp(mix(mix(a, b, f.x), mix(c, d, f.x), f.y), 0.0, 1.0);
}

fn calcNormal(p: vec3<f32>, time: f32) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    let d = map(p, time);
    return normalize(vec3<f32>(
        map(p + e.xyy, time) - d,
        map(p + e.yxy, time) - d,
        map(p + e.yyx, time) - d
    ));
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
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let dims = vec2<f32>(textureDimensions(writeTexture));
    let pixel = vec2<f32>(f32(id.x), f32(id.y));

    if (pixel.x >= dims.x || pixel.y >= dims.y) {
        return;
    }

    var uv = (pixel - 0.5 * dims) / dims.y;
    uv.y = -uv.y; // pixel y runs down; flip so the world is upright (rd.y was inverted)
    let time = u.config.x;

    // Audio reactivity: mids boost fresnel caustics, treble adds spec sparkle
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    var ro = vec3<f32>(0.0, 5.0, -time * 5.0);
    var rd = normalize(vec3<f32>(uv.x, uv.y - 0.5, -1.0)); // look slightly down
    let rot_xz = rot(0.2) * rd.xz;
    rd.x = rot_xz.x;
    rd.z = rot_xz.y;

    // Near clip: the camera sits inside the repeated lattice, so beads right at the lens
    // filled the frame as giant smeared ellipses.
    var t = 1.4;
    var d = 0.0;
    var p = vec3<f32>(0.0);
    var col = vec3<f32>(0.0);

    let max_steps = 80;
    let max_dist = 40.0;

    for (var i = 0; i < max_steps; i++) {
        p = ro + rd * t;
        d = map(p, time);
        if (d < 0.01 || t > max_dist) { break; }
        t += max(d * 0.8, 0.002);
    }

    let hit = t < max_dist;
    var surfFresnel = 0.0;
    var foamWake = 0.0;
    let size = vec2<i32>(textureDimensions(dataTextureC));
    let prevPhase = textureLoad(dataTextureC, vec2<i32>(0), 0).a;
    let dtFrame = min(fract(fract(time) - prevPhase), 0.1);
    if (hit) {
        let n = calcNormal(p, time);
        let l = normalize(vec3<f32>(-1.0, 2.0, -1.0));
        let diff = max(dot(n, l), 0.0);
        let r = reflect(rd, n);

        let glassRefraction = u.zoom_params.y; // default 0.8
        let fresnel = pow(1.0 - max(dot(n, -rd), 0.0), 5.0);
        surfFresnel = fresnel;
        let eta = mix(0.62, 0.92, glassRefraction);
        // Idea 3: Cauchy-style dispersion. Blue bends more than red, so each channel refracts
        // with its own eta and the cosine transmission palette splits into fringes.
        let etaRGB = clamp(vec3<f32>(eta * 1.02, eta, eta * 0.98), vec3<f32>(0.3), vec3<f32>(0.98));
        let refR = refract(rd, n, etaRGB.x);
        let refG = refract(rd, n, etaRGB.y);
        let refB = refract(rd, n, etaRGB.z);
        let transmission = vec3<f32>(
            0.5 + 0.5 * cos(0.0 + refR.y * 5.0 + refR.x * 2.0),
            0.5 + 0.5 * cos(2.1 + refG.y * 5.0 + refG.x * 2.0),
            0.5 + 0.5 * cos(4.2 + refB.y * 5.0 + refB.x * 2.0));

        col = vec3<f32>(0.1, 0.4, 0.8) * diff; // base water color
        col += transmission * (0.25 + glassRefraction * 0.55) * (1.0 - fresnel) * (1.0 + mids * 0.35);
        col += vec3<f32>(0.8, 0.9, 1.0) * fresnel * glassRefraction * (1.0 + mids * 0.6); // caustics
        col += pow(max(dot(r, l), 0.0), 32.0) * vec3<f32>(1.0) * (1.0 + treble * 1.5); // spec

        // Idea 2: Beer-Lambert absorption. Beads sunk below the wave plane have more water
        // above them, and red goes first (teal -> deep blue).
        let surfY = waveSurface(p.xz, time, u.zoom_params.x);
        let sunk = clamp((surfY - p.y) * 0.18 + 0.15, 0.0, 2.0);
        col *= exp(-vec3<f32>(1.1, 0.35, 0.12) * sunk);

        // Idea 1: crest foam. Beads near the wave crest turn to whitewater; each bead
        // sparkles on its own phase (hash of its lattice cell), treble adds glints.
        let wh = max(u.zoom_params.x, 0.1);
        let crest = smoothstep(0.45, 0.95, waveSurface(p.xz, time, 1.0));
        let spacingH = 1.0 / max(u.zoom_params.z, 0.1);
        let cellId = floor(vec3<f32>(p.x, p.y - surfY, p.z) / spacingH);
        let sparkle = 0.55 + 0.45 * sin(time * 6.0 + hash31(cellId) * 40.0);
        let foam = crest * min(wh, 1.0) * sparkle * (0.7 + treble * 0.8);
        col = mix(col, vec3<f32>(1.0, 1.0, 1.0) * (0.9 + 0.5 * diff), clamp(foam, 0.0, 0.85));

        // Idea 5 (surface): the cut face shows the deep glass inside the bead, with a bright
        // broken rim. A face is where the normal lines up with the cleavage normal at the crack.
        let bead = beadAt(p, time);
        if (bead.gap > 0.002) {
            let nearCrack = 1.0 - smoothstep(0.03, 0.09, abs(dot(bead.q, bead.n)) - bead.gap);
            let face = nearCrack * smoothstep(0.75, 0.95, abs(dot(n, bead.n)));
            let across = length(bead.q - bead.n * dot(bead.q, bead.n)) / max(bead.r, 0.01);
            let cut = mix(vec3<f32>(0.01, 0.2, 0.42) * (0.6 + 0.8 * diff),
                vec3<f32>(0.85, 1.05, 1.35), smoothstep(0.68, 0.92, across));
            col = mix(col, cut, face * 0.92);
        }

        // ── Idea 4: foam wake. Whitewater stays behind on the surface after the crest passes and
        // drains into lace. The camera flies -z at 5 units/s, so this point is looked up where
        // last frame's camera saw it (inverse of the rd construction above).
        let pv = p - (ro + vec3<f32>(0.0, 0.0, 5.0 * dtFrame));
        let xz = rot(-0.2) * pv.xz;
        if (xz.y < -0.1) {
            let puv = vec2<f32>(xz.x, pv.y) / -xz.y + vec2<f32>(0.0, 0.5);
            foamWake = foamAt(vec2<f32>(puv.x, -puv.y) * dims.y + 0.5 * dims, size);
        }
        let foamLive = crest * min(wh, 1.0);
        foamWake = max(foamLive, foamWake * 0.97 - 0.003);
        // gain: at low Wave Height the live foam, and so the drained remainder, is faint
        let drained = clamp((foamWake - foamLive) * 1.8, 0.0, 1.0);
        if (drained > 0.01) {
            let w = p * vec3<f32>(11.0, 13.0, 9.0);
            let cells = abs(sin(w.x + sin(w.z * 1.3)) + sin(w.y + sin(w.x * 0.7)) + sin(w.z + sin(w.y * 1.1))) / 3.0;
            let lace = 1.0 - smoothstep(drained * 0.35, drained * 0.35 + 0.18, cells);
            col = mix(col, vec3<f32>(0.92, 0.98, 1.0) * (0.75 + 0.35 * diff), lace * min(drained * 1.5, 0.8));
        }

        // Fog
        col = mix(col, vec3<f32>(0.05, 0.1, 0.2), 1.0 - exp(-0.02 * t * t));
    } else {
        col = vec3<f32>(0.05, 0.1, 0.2); // background
    }

    let uv01 = (pixel + vec2<f32>(0.5)) / dims;
    var clickFracture = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = time - ripple.z;
        if (age >= 0.0 && age < 1.8) {
            let delta = (uv01 - ripple.xy) * vec2<f32>(dims.x / dims.y, 1.0);
            let radius = length(delta);
            let ring = exp(-abs(radius - age * 0.24) * 75.0) * exp(-age * 1.6);
            let shards = pow(max(0.0, cos(atan2(delta.y, delta.x) * 9.0 + age * 3.0)), 16.0);
            clickFracture = max(clickFracture, ring * (0.65 + shards * 0.7));
        }
    }
    col += vec3<f32>(0.65, 0.9, 1.35) * clickFracture * (0.5 + treble * 0.3);
    col = col / (1.0 + max(col, vec3<f32>(0.0)));
    col = pow(max(col, vec3<f32>(0.0)), vec3<f32>(0.4545));

    // Alpha: water surface coverage from fresnel + diffuse body, never flat 1.0
    let alpha = clamp(select(0.0, 0.45, hit) + surfFresnel * 0.5 + clickFracture * 0.25, 0.0, 0.97);
    let out = vec4<f32>(acesToneMap(col * 1.1), alpha);

    // Depth: wave hit distance (near = closer)
    let depth = select(0.0, clamp(1.0 - t / max_dist, 0.0, 1.0), hit);
    let coord = vec2<i32>(id.xy);
    textureStore(writeTexture, coord, out);
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    let isClock = id.x == 0u && id.y == 0u;
    textureStore(dataTextureA, coord, vec4<f32>(out.rgb, select(foamWake, fract(time), isClock)));
}
