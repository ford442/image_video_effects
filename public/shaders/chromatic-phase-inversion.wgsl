// ═══════════════════════════════════════════════════════════════════
//  Chromatic Phase Inversion
//  Category: artistic
//  Features: mouse-driven, audio-reactive, depth-aware, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-11-08, 2026-11-28
//  Ideas: Mackie lines (Sabattier); pointer phase-lock; depth parallax ghosts; solarization fold; depth-sweep inversion front; phase-front isolines; latent image (exact C of last frame's phase); print-out silver warmth
//  A packing: (phR, phG, phB, pointer lock weight) phase state, read back as the latent image. writeTexture is ACES display RGBA.
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
// zoom_params: x=PhaseSpeed, y=GhostOff, z=InvDepth, w=Coherence

const PI:  f32 = 3.14159265358979323846;
const TAU: f32 = 6.28318530717958647692;

// ─────────────────────────────────────────────────────────────────────────────
//  RGB → HSV
// ─────────────────────────────────────────────────────────────────────────────
fn rgb2hsv(c: vec3<f32>) -> vec3<f32> {
    let K = vec4<f32>(0.0, -1.0/3.0, 2.0/3.0, -1.0);
    let p = mix(vec4<f32>(c.b, c.g, K.w, K.z), vec4<f32>(c.g, c.b, K.x, K.y), step(c.b, c.g));
    let q = mix(vec4<f32>(p.x, p.y, p.w, c.r), vec4<f32>(c.r, p.y, p.z, p.x), step(p.x, c.r));
    let d = q.x - min(q.w, q.y);
    return vec3<f32>(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);
}

// ─────────────────────────────────────────────────────────────────────────────
//  Smooth noise for spatial phase field
// ─────────────────────────────────────────────────────────────────────────────
fn h2(p: vec2<f32>) -> f32 {
    var q = fract(p * vec2<f32>(143.3, 311.7));
    q += dot(q, q + 37.1);
    return fract(q.x * q.y);
}
fn snoise(p: vec2<f32>) -> f32 {
    let i = floor(p); let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(mix(h2(i), h2(i + vec2<f32>(1.0, 0.0)), u.x),
               mix(h2(i + vec2<f32>(0.0, 1.0)), h2(i + vec2<f32>(1.0, 1.0)), u.x), u.y) * 2.0 - 1.0;
}

// ─────────────────────────────────────────────────────────────────────────────
//  Phase function
// ─────────────────────────────────────────────────────────────────────────────
fn invPhase(t: f32, freq: f32, depthPhase: f32, spatialPhase: f32) -> f32 {
    return sin(t * freq + depthPhase + spatialPhase) * 0.5 + 0.5;
}

// ─────────────────────────────────────────────────────────────────────────────
//  Ripple accumulation
// ─────────────────────────────────────────────────────────────────────────────
fn rippleDisp(uv: vec2<f32>, t: f32, cnt_in: u32) -> vec2<f32> {
    var d = vec2<f32>(0.0);
    let cnt = min(cnt_in, 50u);
    for (var i: u32 = 0u; i < cnt; i++) {
        let r   = u.ripples[i];
        let age = t - r.z;
        if (age < 0.0 || age > 4.0) { continue; }
        let dist = distance(uv, r.xy);
        let wave = sin(dist * 30.0 - age * 5.0) * exp(-dist * 5.5) * exp(-age * 1.2);
        if (dist > 0.001) {
            d += normalize(uv - r.xy) * wave * (1.0 - age / 4.0) * 0.013;
        }
    }
    return d;
}

// ─────────────────────────────────────────────────────────────────────────────
//  FBM noise (3 octaves)
// ─────────────────────────────────────────────────────────────────────────────
fn fbm_cpi(p: vec2<f32>) -> f32 {
    var v = 0.0; var a = 0.5; var pp = p;
    for (var i = 0; i < 3; i++) {
        v += a * snoise(pp);
        pp = pp * 2.0 + vec2<f32>(5.2, 1.3);
        a *= 0.5;
    }
    return v;
}

// ─────────────────────────────────────────────────────────────────────────────
//  Optical aberration: barrel/pincushion lens distortion
// ─────────────────────────────────────────────────────────────────────────────
fn lensDistort(uv: vec2<f32>, k1: f32) -> vec2<f32> {
    let centered = uv - 0.5;
    let r2 = dot(centered, centered);
    return 0.5 + centered * (1.0 + k1 * r2);
}

// ─────────────────────────────────────────────────────────────────────────────
//  Temporal echo
// ─────────────────────────────────────────────────────────────────────────────
fn temporalEcho(uv: vec2<f32>, off: vec2<f32>, t: f32, echoDelay: f32) -> vec2<f32> {
    let prevOff = off * cos(t * 0.5 - echoDelay);
    return mix(uv + off, uv + prevOff, 0.4);
}

// Sabattier solarization fold: w=0 → v, w=1 → 1−v, w=0.5 → |2v−1| (never flat grey).
fn solarFold(v: f32, w: f32) -> f32 {
    return clamp(abs(v - w) / max(max(w, 1.0 - w), 1e-3), 0.0, 1.0);
}

// ─────────────────────────────────────────────────────────────────────────────
//  RGB → Luminance
// ─────────────────────────────────────────────────────────────────────────────
fn luma_cpi(c: vec3<f32>) -> f32 {
    return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

// ─────────────────────────────────────────────────────────────────────────────
//  Scanline CRT overlay (subtle)
// ─────────────────────────────────────────────────────────────────────────────
fn scanlineOverlay(uv: vec2<f32>, resY: f32, strength: f32) -> f32 {
    let line = sin(uv.y * resY * 3.14159) * 0.5 + 0.5;
    return 1.0 - strength * (1.0 - line * line);
}

// ─────────────────────────────────────────────────────────────────────────────
//  Hue shift
// ─────────────────────────────────────────────────────────────────────────────
fn hueShift(c: vec3<f32>, shift: f32) -> vec3<f32> {
    let hsv = rgb2hsv(c);
    let h6     = fract(hsv.x + shift) * 6.0;
    let chroma = hsv.y * hsv.z;
    let x      = chroma * (1.0 - abs(fract(h6 * 0.5) * 2.0 - 1.0));
    let m      = hsv.z - chroma;
    var rgb = vec3<f32>(0.0);
    if      (h6 < 1.0) { rgb = vec3<f32>(chroma, x, 0.0); }
    else if (h6 < 2.0) { rgb = vec3<f32>(x, chroma, 0.0); }
    else if (h6 < 3.0) { rgb = vec3<f32>(0.0, chroma, x); }
    else if (h6 < 4.0) { rgb = vec3<f32>(0.0, x, chroma); }
    else if (h6 < 5.0) { rgb = vec3<f32>(x, 0.0, chroma); }
    else               { rgb = vec3<f32>(chroma, 0.0, x); }
    return rgb + m;
}

// ─────────────────────────────────────────────────────────────────────────────
//  Main
// ─────────────────────────────────────────────────────────────────────────────
// ─────────────────────────────────────────────────────────────────────────────
// ACES Tone Mapping
// ─────────────────────────────────────────────────────────────────────────────
fn aces_tonemap(color: vec3<f32>) -> vec3<f32> {
    let m1 = mat3x3<f32>(
        0.59719, 0.07600, 0.02840,
        0.35458, 0.90834, 0.13383,
        0.04823, 0.01566, 0.83777
    );
    let m2 = mat3x3<f32>(
        1.60475, -0.10208, -0.00327,
        -0.53108,  1.10813, -0.07276,
        -0.07367, -0.00605,  1.07602
    );
    let v = m1 * color;
    let a = v * (v + 0.0245786) - 0.000090537;
    let b = v * (0.983729 * v + 0.4329510) + 0.238081;
    return clamp(m2 * (a / b), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res    = u.config.zw;
    if (gid.x >= u32(res.x) || gid.y >= u32(res.y)) { return; }
    let uv     = vec2<f32>(gid.xy) / res;
    let t      = u.config.x;

    // ═══ AUDIO INPUT — bass from plasma buffer (canonical) ═══
    let audioBass = plasmaBuffer[0].x;
    let audioOverall = audioBass * 0.85;
    let audioPulse = 1.0 + audioBass * 0.5;

    // Parameters - audio modulated
    let phaseSpeed  = (u.zoom_params.x * 1.5 + 0.2) * audioPulse;
    let ghostOff    = (u.zoom_params.y * 0.025) * (1.0 + audioOverall * 0.3);
    let invDepth    = u.zoom_params.z * TAU;
    let coherence   = u.zoom_params.w * 0.8 + 0.1;

    // ── Depth at this pixel ───────────────────────────────────────────────
    let depth     = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    // Idea 3: Depth parallax ghosts — foreground (depth→0 = near) ghosts drift further
    // than background ones; mid depth reproduces HEAD's offset.
    let parallax  = mix(0.7, 1.3, clamp(1.0 - depth, 0.0, 1.0));
    let baseColor2 = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let depthPhase = depth * invDepth;

    // ── Spatial phase field ───────────────────────────────────────────────
    let noiseScale = 2.5;
    let spatialPh  = snoise(uv * noiseScale + vec2<f32>(t * 0.05, t * 0.04)) * 2.0;

    // ── Per-channel phase frequencies (detuned) ───────────────────────────
    let freqR = phaseSpeed * 0.71;
    let freqG = phaseSpeed * 1.00;
    let freqB = phaseSpeed * 1.41;

    // Idea 2: Pointer phase-lock — near the cursor the three detuned oscillators are
    // pulled to one common phase and the ghosts collapse: holding the mouse locks a spot
    // at full inversion (a true negative). Hold-only: the renderer parks an idle pointer
    // at (0.5, 0.5), so a hover lock would sit permanently in the default look.
    let aspect   = res.x / res.y;
    let dm       = (uv - u.zoom_config.yz) * vec2<f32>(aspect, 1.0);
    let held     = u.zoom_config.w > 0.5;
    let lockFall = exp(-dot(dm, dm) / (0.14 * 0.14));
    let lockW    = select(0.0, lockFall, held);
    let lockPh   = select(0.0, 1.0, held);
    let heldW    = select(0.0, lockFall, held);

    let phR0 = invPhase(t, freqR, depthPhase, spatialPh * coherence);
    let phG0 = invPhase(t, freqG, depthPhase, spatialPh * coherence);
    let phB0 = invPhase(t, freqB, depthPhase, spatialPh * coherence);

    // Idea 5: Depth-sweep inversion front — a thin shell sweeps through the depth
    // buffer from near to far (~8 s per pass, bass speeds it up). Inside the shell
    // every channel's phase is flipped (ph → 1 − ph), so a negative "slice"
    // travels through the scene's depth like a scanning plane.
    let frontPos  = fract(t * 0.12 * (1.0 + audioBass * 0.6));
    let frontDist = (1.0 - depth) - frontPos;
    let frontW    = exp(-frontDist * frontDist / 0.0025) * (1.0 - lockW);
    let phRsnap = mix(mix(phR0, 1.0 - phR0, frontW), lockPh, lockW);
    let phGsnap = mix(mix(phG0, 1.0 - phG0, frontW), lockPh, lockW);
    let phBsnap = mix(mix(phB0, 1.0 - phB0, frontW), lockPh, lockW);
    // ── Idea: latent image. A stores (phR, phG, phB, lock) and the next frame
    // reads it as C. The oscillators chase last frame's phase the way an
    // emulsion develops. A held lock stays a contact print: no lag.
    let latent = textureLoad(dataTextureC, vec2<i32>(gid.xy), 0);
    let lag = 0.34 * (1.0 - lockW);
    let phR = mix(phRsnap, latent.x, lag);
    let phG = mix(phGsnap, latent.y, lag);
    let phB = mix(phBsnap, latent.z, lag);
    let ghostAmt = ghostOff * parallax * (1.0 - lockW);

    // ── Per-channel spatial offsets (ghost displacement) ─────────────────
    let angleR = t * freqR * 0.4 + depthPhase;
    let angleG = t * freqG * 0.4 + depthPhase + 2.094;
    let angleB = t * freqB * 0.4 + depthPhase + 4.189;

    let offR = vec2<f32>(cos(angleR), sin(angleR)) * ghostAmt * phR;
    let offG = vec2<f32>(cos(angleG), sin(angleG)) * ghostAmt * phG;
    let offB = vec2<f32>(cos(angleB), sin(angleB)) * ghostAmt * phB;

    // ── Ripple ────────────────────────────────────────────────────────────
    let rDisp = rippleDisp(uv, t, u32(u.config.y));

    // ── Sample each channel from its offset UV ────────────────────────────
    let uvR = clamp(uv + offR + rDisp, vec2<f32>(0.0), vec2<f32>(1.0));
    let uvG = clamp(uv + offG + rDisp, vec2<f32>(0.0), vec2<f32>(1.0));
    let uvB = clamp(uv + offB + rDisp, vec2<f32>(0.0), vec2<f32>(1.0));

    let sampR = textureSampleLevel(readTexture, u_sampler, uvR, 0.0);
    let sampG = textureSampleLevel(readTexture, u_sampler, uvG, 0.0);
    let sampB = textureSampleLevel(readTexture, u_sampler, uvB, 0.0);

    // ── Phase inversion ───────────────────────────────────────────────────
    // (Idea 2: a held lock drives every channel to a full negative.)
    // Idea 4 (HEAD rescue): Solarization fold. HEAD cross-faded v → 1 − v linearly,
    // which flattens a channel to flat 0.5 grey whenever its weight passes 0.5 (green
    // was capped at exactly 0.5, so at its phase peak it was pure grey and the whole
    // frame washed out). The Sabattier fold |v − w| / max(w, 1 − w) reaches the same
    // endpoints (w=0 positive, w=1 negative) but passes through a V-shaped solarized
    // curve instead of grey, so tone reversal keeps its contrast mid-cycle.
    let r = solarFold(sampR.r, phR * mix(0.7, 1.0, heldW));
    let g = solarFold(sampG.g, phG * mix(0.5, 1.0, heldW));
    let b = solarFold(sampB.b, phB * mix(0.9, 1.0, heldW));

    // ── Idea 1: Mackie lines (Sabattier) ──────────────────────────────────
    // Where tone reversal is half done, photographic phase inversion leaves bright
    // border lines along edges. Per channel: edge magnitude of that channel's own ghost
    // × (1 − |2·ph − 1|), so coloured outlines flare while a channel passes mid-cycle.
    let mstep = 1.5 / res;
    let edR = vec2<f32>(
        textureSampleLevel(readTexture, u_sampler, clamp(uvR + vec2<f32>(mstep.x, 0.0), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r - sampR.r,
        textureSampleLevel(readTexture, u_sampler, clamp(uvR + vec2<f32>(0.0, mstep.y), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r - sampR.r);
    let edG = vec2<f32>(
        textureSampleLevel(readTexture, u_sampler, clamp(uvG + vec2<f32>(mstep.x, 0.0), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).g - sampG.g,
        textureSampleLevel(readTexture, u_sampler, clamp(uvG + vec2<f32>(0.0, mstep.y), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).g - sampG.g);
    let edB = vec2<f32>(
        textureSampleLevel(readTexture, u_sampler, clamp(uvB + vec2<f32>(mstep.x, 0.0), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b - sampB.b,
        textureSampleLevel(readTexture, u_sampler, clamp(uvB + vec2<f32>(0.0, mstep.y), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b - sampB.b);
    let mackie = vec3<f32>(
        smoothstep(0.03, 0.22, length(edR)) * (1.0 - abs(2.0 * phR - 1.0)),
        smoothstep(0.03, 0.22, length(edG)) * (1.0 - abs(2.0 * phG - 1.0)),
        smoothstep(0.03, 0.22, length(edB)) * (1.0 - abs(2.0 * phB - 1.0)));

    // ── HSV-space saturation boost ────────────────────────────────────────
    let hsv  = rgb2hsv(vec3<f32>(r, g, b));
    let satBoost = clamp(hsv.y * 1.3, 0.0, 1.0);
    let gray = (r + g + b) / 3.0;
    let finalR = clamp(mix(gray, r, satBoost / max(hsv.y, 0.001)), 0.0, 1.0);
    let finalG = clamp(mix(gray, g, satBoost / max(hsv.y, 0.001)), 0.0, 1.0);
    let finalB = clamp(mix(gray, b, satBoost / max(hsv.y, 0.001)), 0.0, 1.0);

    // ── Lens distortion ───────────────────────────────────────────────────
    let k1R = phR * 0.06 - 0.03;
    let k1B = phB * 0.06 - 0.03;
    let lensUVR = lensDistort(uvR, k1R);
    let lensUVB = lensDistort(uvB, k1B);
    let lensR = textureSampleLevel(readTexture, u_sampler,
        clamp(lensUVR, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
    let lensB = textureSampleLevel(readTexture, u_sampler,
        clamp(lensUVB, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;

    // ── FBM-modulated halo ─────────────────────────────────────────────────
    let fbmHalo = fbm_cpi(uv * 4.0 + vec2<f32>(t * 0.03, -t * 0.02));
    let haloR = mix(finalR, 1.0 - finalR, fbmHalo * phR * 0.3);
    let haloG = finalG;
    let haloB = mix(finalB, 1.0 - finalB, fbmHalo * phB * 0.3);

    // ── Scanline overlay ──────────────────────────────────────────────────
    let scanline = scanlineOverlay(uv, res.y, 0.06);

    // ── Hue-shifted ghost layer - audio reactive hue shift ─────────────────
    let baseColor = vec3<f32>(haloR, haloG, haloB);
    let ghostHue  = hueShift(baseColor, phG * 0.25 + audioOverall * 0.1);
    let ghostBlend = (phR + phB) * 0.12;

    // ── Temporal echo on R and B ───────────────────────────────────────────
    let echoUVR = temporalEcho(uv, offR, t, 0.5);
    let echoUVB = temporalEcho(uv, offB, t, 0.7);
    let echoR   = textureSampleLevel(readTexture, u_sampler,
        clamp(echoUVR, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
    let echoB   = textureSampleLevel(readTexture, u_sampler,
        clamp(echoUVB, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;

    var outR = clamp(mix(haloR, lensR, 0.3) + echoR * 0.08 + ghostBlend * ghostHue.r, 0.0, 1.0) * scanline;
    var outG = clamp(haloG + ghostBlend * ghostHue.g, 0.0, 1.0) * scanline;
    var outB = clamp(mix(haloB, lensB, 0.3) + echoB * 0.08 + ghostBlend * ghostHue.b, 0.0, 1.0) * scanline;

    // Idea 1: Mackie lines ride on top of the print (HDR; ACES rolls them off).
    outR += mackie.r * 0.55 * scanline;
    outG += mackie.g * 0.55 * scanline;
    outB += mackie.b * 0.55 * scanline;

    // Idea 6: Phase-front isolines — hairline contours where each channel's phase
    // crosses its half-way point (the moment that channel is mid-reversal). The
    // spatial noise field makes them drift across the frame as coloured wavefronts;
    // coherence (zoom_params.w) folds more of the field in, so more fronts appear.
    let iso = vec3<f32>(
        smoothstep(0.03, 0.0, abs(phR - 0.5)),
        smoothstep(0.03, 0.0, abs(phG - 0.5)),
        smoothstep(0.03, 0.0, abs(phB - 0.5))) * (1.0 - lockW);
    outR += iso.r * 0.35 * scanline;
    outG += iso.g * 0.35 * scanline;
    outB += iso.b * 0.35 * scanline;

    // ── Idea: print-out silver. Fully reversed emulsion prints warm.
    // Amount is the mean channel phase (0 positive, 1 negative).
    let reversal = clamp((phR + phG + phB) / 3.0, 0.0, 1.0);
    let warmLuma = dot(vec3<f32>(outR, outG, outB), vec3<f32>(0.299, 0.587, 0.114));
    let warm = vec3<f32>(0.95, 0.62, 0.28);
    outR = mix(outR, outR * 0.55 + warm.r * warmLuma, reversal * 0.32);
    outG = mix(outG, outG * 0.55 + warm.g * warmLuma, reversal * 0.32);
    outB = mix(outB, outB * 0.55 + warm.b * warmLuma, reversal * 0.32);

    // Beat flash on strong beats
    let isBeat = step(0.7, audioBass);
    outR += isBeat * 0.08;
    outG += isBeat * 0.05;
    outB += isBeat * 0.03;

    // Alpha: preserve input transparency, blend to opaque based on effect intensity
    let lumaOut = dot(vec3<f32>(outR, outG, outB), vec3<f32>(0.299, 0.587, 0.114));
    let phaseVar = abs(phR - phB);
    let effectIntensity = clamp(phaseVar * 0.5 + ghostBlend * 2.0, 0.0, 1.0);
    let finalAlpha = mix(baseColor2.a, 1.0, effectIntensity);
    textureStore(writeTexture, gid.xy, vec4<f32>(aces_tonemap(max(vec3<f32>(outR, outG, outB), vec3<f32>(0.0))), finalAlpha));
    textureStore(dataTextureA, vec2<i32>(gid.xy), vec4<f32>(phR, phG, phB, lockW));
    textureStore(writeDepthTexture, gid.xy, vec4<f32>(depth, 0.0, 0.0, 1.0));
}
