// ═══════════════════════════════════════════════════════════════════
//  Mirror Dimension
//  Category: artistic
//  Features: mouse-driven, audio-reactive, upgraded-rgba, click-spin
//  Complexity: Medium
//  Upgraded: 2026-05-17, 2026-11-19, 2026-12-06, 2026-12-07
//  Ideas: mirror bevel; tube caustic; fold fringe; reflection loss with a glass tint (per-bounce, green); object-cell tumble (the bead chamber turns against the tube); seam persistence; eyepiece aperture
//  REPAIR: the "spring" in extraBuffer[133..138] was zeroed every frame and raced (16x16 tiles tore); per-segment shimmer read plasmaBuffer[1..8] (always 0, a constant x0.92); time x bass phase jump; clamp smear beyond the photo (now mirror cell); bevel / fringe / glow marked n of the 2n mirror lines
//  A packing: STATE (r = held seam shade, the bevel of the mirror lines; g = frame clock, time mod 8 s; b = 0;
//             a = tag -111.5, band (-112,-111]). C (previous A) is read by the seam persistence.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn aces(x_in: vec3<f32>) -> vec3<f32> {
    let x = max(x_in, vec3<f32>(0.0));
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// _std_audio.wgsl (copied verbatim): FFT bin i / interpolated at t in [0,1].
fn fftBin(i: u32) -> f32 {
    let idx = 5u + min(i, 127u);
    if (idx >= arrayLength(&extraBuffer)) {
        return 0.0;
    }
    return extraBuffer[idx];
}
fn fftAt(t: f32) -> f32 {
    let x = saturate(t) * 127.0;
    let i = u32(floor(x));
    return mix(fftBin(i), fftBin(i + 1u), fract(x));
}

// The photo is its own mirror cell: past an edge the sample reflects back instead of smearing the edge row.
fn mirrorRepeat(x: vec2<f32>) -> vec2<f32> {
    return vec2<f32>(1.0) - abs(vec2<f32>(1.0) - fract(x * 0.5) * 2.0);
}

fn foldUV(ang: f32, rad: f32, off: f32, zm: f32, aspect: f32) -> vec2<f32> {
    var q = vec2<f32>(cos(ang), sin(ang)) * rad;
    q = q + vec2<f32>(off * 0.1);
    q = q * zm;
    q = vec2<f32>(q.x / max(aspect, 0.001), q.y);
    q = q + vec2<f32>(0.5);
    return mirrorRepeat(q);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }

    let coord = vec2<i32>(global_id.xy);
    let uv = (vec2<f32>(global_id.xy) + vec2<f32>(0.5)) / resolution;

    // Audio reactivity
    let bass   = plasmaBuffer[0].x;
    let mids   = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    let time = u.config.x;
    let aspect = resolution.x / max(resolution.y, 0.001);

    // ── Symmetry center ──────────────────────────────────────────────
    // The centre of symmetry is the raw pointer. (HEAD kept a "spring" in extraBuffer[133..138]: the
    // engine zeroes that range every frame, so the spring restarted at the target each frame and
    // thread (0,0)'s write raced every other workgroup's read. Stateless is both honest and stable.)
    let mouseActive = step(0.001, u.zoom_config.y); // gate on the RAW pointer (parks at -1,-1)
    let center = mix(vec2<f32>(0.5, 0.5), u.zoom_config.yz, mouseActive);

    // Params (saved-preset contract: ids, defaults, mapping order unchanged)
    let segments  = floor(mix(2.0, 12.0, u.zoom_params.x));
    let baseRotSpeed = mix(-1.0, 1.0, u.zoom_params.y);
    // Bass pushes the spin a little further along (bounded phase offset, not a rate x absolute time)
    let offsetVal = u.zoom_params.z;
    // Mids modulate zoom intensity
    let zoom      = mix(0.5, 2.0, u.zoom_params.w) * (1.0 + mids * 0.15);

    // Center UV and correct aspect
    var p = uv - 0.5;
    p.x *= aspect;

    // Branchless mouse offset: apply when zoom_config.y > 0
    let m = (center - 0.5) * vec2<f32>(aspect, 1.0);
    p -= m * mouseActive;

    // Polar coords
    let r = length(p);
    var a = atan2(p.y, p.x);

    // Animate rotation: constant rate x time, bass as a bounded push (no jump when the music changes)
    a += time * baseRotSpeed + baseRotSpeed * bass * 0.6;

    // ── Click mirror spins ───────────────────────────────────────────
    // Each live ripple is a one-way spin impulse: exp(-age * 2.0) * 2.0
    // radians, signed by a hash of the click position, so clicks whirl
    // the kaleidoscope and the whirl relaxes over ~2 seconds.
    var spinKick = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let rp = u.ripples[i];
        let age = time - rp.z;
        if (age < 0.0) { continue; }
        let h = fract(sin(dot(rp.xy, vec2<f32>(12.9898, 78.233))) * 43758.5453);
        let dir = select(-1.0, 1.0, h >= 0.5);
        spinKick += dir * exp(-age * 2.0) * 2.0;
    }
    a += spinKick;

    // Segment angle
    let nSeg = max(segments, 1.0);
    let segmentAngle = 3.14159265 * 2.0 / nSeg;
    let hs = segmentAngle * 0.5;

    // Pre-fold bookkeeping. The 2n wedges alternate reflected / identity parity; wedge 1 is the
    // identity wedge (the object itself). `bounces` = mirror reflections between it and this wedge
    // (the shorter way round the tube). Both indices wrap by whole segments at the atan2 cut.
    let nW = nSeg * 2.0;
    let wedge = floor(a / hs) - 1.0;
    let wRel = wedge - nW * floor(wedge / nW);
    let bounces = min(wRel, nW - wRel);
    let segI = floor(a / segmentAngle);
    let segK = segI - nSeg * floor(segI / nSeg);

    // Branchless modulo into [0, segmentAngle] using fract — handles negatives
    a = fract(a / segmentAngle) * segmentAngle;

    // Triangle fold (mirror half of the segment): mirror lines at a = 0 AND a = hs
    a = abs(a - hs);

    // ── Idea 1: mirror bevel ──────────────────────────────────────
    // The crease is glass, not a line. Inset the sample angle and darken it, at BOTH mirror lines of
    // the wedge (HEAD measured the distance to a = 0 only, so n of the 2n lines had no bevel).
    let crease = min(a, hs - a);
    let bevel = 1.0 - smoothstep(0.0, 0.04, crease);
    a = a + bevel * 0.02 * select(-1.0, 1.0, a < hs * 0.5);

    // ── Idea 5: object-cell tumble ────────────────────────────────
    // The bead chamber turns against the tube at 0.37 of its rate (proportional to Spin Speed, so
    // Spin 0 stays still). Added after the fold: the picture stays exactly mirror-symmetric.
    let tumble = 6.2831853 * fract(-0.37 * baseRotSpeed * time / 6.2831853);

    // ── Idea 3: fold fringe ───────────────────────────────────────
    // Red and blue take a small angular step, and only on the bevel (reflected at the mirror lines).
    let fringe = bevel * 0.05;
    let uvG = foldUV(a + tumble, r, offsetVal, zoom, aspect);
    let uvR = foldUV(hs - abs(hs - abs(a + fringe)) + tumble, r, offsetVal, zoom, aspect);
    let uvB = foldUV(hs - abs(hs - abs(a - fringe)) + tumble, r, offsetVal, zoom, aspect);
    let sampG = textureSampleLevel(readTexture, u_sampler, uvG, 0.0);
    let sampR = textureSampleLevel(readTexture, u_sampler, uvR, 0.0).r;
    let sampB = textureSampleLevel(readTexture, u_sampler, uvB, 0.0).b;
    var sampled = vec4<f32>(sampR, sampG.g, sampB, sampG.a);
    sampled = vec4<f32>(sampled.rgb * (1.0 - bevel * 0.68), sampled.a);

    // ── Idea 4: reflection loss with a glass tint ─────────────────
    // Every bounce costs reflectance, and a back-silvered glass mirror passes the glass twice per
    // bounce, so far images are darker and greener. R = (0.94, 0.97, 0.95) per bounce, counted up to 6
    // (past that the stray light of the tube dominates, and a 12-segment tube would go black).
    sampled = vec4<f32>(sampled.rgb * pow(vec3<f32>(0.94, 0.97, 0.95), vec3<f32>(min(bounces, 6.0))), sampled.a);

    // ── Idea 2: tube caustic ──────────────────────────────────────
    // Reflections pile up on the axis. Zoom tightens the hot spot.
    let caustic = exp(-r * (1.1 + zoom * 0.9)) * 0.38;
    sampled = vec4<f32>(sampled.rgb * (1.0 + caustic), sampled.a);

    // ── Per-segment FFT shimmer ──────────────────────────────────────
    // Each folded segment pulses to its own spectrum bin (log-spaced 86 Hz .. ~12 kHz, tilted for
    // the falling spectrum): ±8% brightness. HEAD read plasmaBuffer[segIdx + 1] (never written, so
    // a constant x0.92); silence still gives x0.92.
    let sx = (segK + 0.5) / nSeg;
    let segEnergy = clamp(fftAt(0.55 * (exp2(6.0 * sx) - 1.0) / 63.0) * (1.0 + 2.0 * sx), 0.0, 1.0);
    sampled = vec4<f32>(sampled.rgb * (1.0 + (segEnergy - 0.5) * 0.16), sampled.a);

    // Meaningful alpha: encodes radial position + fold angle closeness + bass energy
    let foldCloseness = 1.0 - clamp(crease / max(hs * 0.5, 0.001), 0.0, 1.0);
    let radialFactor  = clamp(1.0 - r * 0.8, 0.0, 1.0);
    let alpha = clamp(radialFactor * 0.5 + foldCloseness * 0.3 + bass * 0.2, 0.0, 1.0);

    // Treble seam glow: the mirror fold lines light up with the highs,
    // tracing the kaleidoscope's skeleton as the music brightens.
    let seamGlow = pow(1.0 - clamp(crease / max(hs, 0.001), 0.0, 1.0), 6.0) * treble * 0.45;
    let glowColor = vec3<f32>(0.9, 0.95, 1.0) * seamGlow;

    // ── Idea 7: eyepiece aperture ─────────────────────────────────
    // A kaleidoscope is seen through a round eyepiece: the image falls off past its rim. The rim
    // follows the symmetry centre (r) and is sized to the short side, so the corners dim, not vanish.
    let eyepiece = mix(1.0, 0.55, smoothstep(0.5, 0.86, r));

    var display = aces(sampled.rgb + glowColor) * eyepiece;

    // ── Idea 6: seam persistence ──────────────────────────────────
    // The mirror lines turn with the tube; the eye keeps each dark seam a moment, so a turning (or
    // click-whirled) tube drags a fading shadow behind its seams. A holds the seam shade (bevel), not
    // colour: only the deficit (held - now) darkens, in display space, so a still tube adds nothing.
    let prevA = textureLoad(dataTextureC, coord, 0);
    let clockNow = time - floor(time / 8.0) * 8.0;
    let dtHold = fract((clockNow - prevA.g) / 8.0) * 8.0;
    let holdOk = prevA.a <= -111.0 && prevA.a > -112.0 && dtHold <= 0.5;
    let heldPrev = select(0.0, clamp(prevA.r, 0.0, 1.0) * exp(-dtHold / 0.15), holdOk);
    let seamHeld = max(bevel, heldPrev);
    let seamEcho = seamHeld - bevel;
    display = display * (1.0 - seamEcho * 0.5);

    let finalColor = vec4<f32>(display, alpha);

    textureStore(writeTexture, coord, finalColor);

    // Depth pass-through
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coord, vec4<f32>(seamHeld, clockNow, 0.0, -111.5));
}
