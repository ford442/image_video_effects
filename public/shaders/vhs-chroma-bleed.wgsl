// ═══════════════════════════════════════════════════════════════════
//  VHS Chroma Bleed — Authentic Tape Degradation Edition
//  Category: image
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-19, 2026-11-28, 2026-12-07
//  Ideas: colour-under bandwidth (7-tap Y/C split, delayed chroma plane); cross-colour rainbow crawl; chroma loss in dropout rows;
//         head-switching band (bottom-of-frame shear + line noise); luma peaking (VCR sharpness halo on Y only);
//         top-of-field flagging (§12.2B sync-pulse timing); rolling mistracking bar with sync tear and FM snow (§12.2B
//         sync-pulse timing); oxide dropout comets patched by a 1H dropout compensator (§12.2B dropout bursts);
//         recursive chroma noise reducer (field DNR on CbCr, motion-gated, C read; §12.9 I motion mask);
//         luma streaking after highlights (FM low-frequency tilt)
//  Rescue (2026-11-28): the per-row "micro" jitter was a ±10% of screen height vertical offset at the default Noise
//          setting (picture destroyed); it is scaled back to micro size.
//  A packing: ACES display RGB + source alpha (C read back as display colour by the chroma DNR)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const TAU: f32 = 6.28318530718;

fn hash21(p: vec2<f32>) -> f32 {
  let h = dot(p, vec2<f32>(127.1, 311.7));
  return fract(sin(h) * 43758.5453123);
}

fn hash22(p: vec2<f32>) -> vec2<f32> {
  let h1 = hash21(p);
  let h2 = hash21(p + vec2<f32>(1.0, 0.0));
  return vec2<f32>(h1, h2);
}

fn bass_env(bass: f32, mids: f32) -> f32 {
  return 1.0 + bass * 0.5 + mids * 0.2;
}

// Temporal grain with VHS-specific noise patterns
fn vhsGrain(gid: vec2<f32>, time: f32, treble: f32) -> f32 {
    let t1 = hash21(gid + fract(time * 0.5) * 100.0);
    let t2 = hash21(gid * 1.7 + fract(time * 0.3) * 100.0);
    let grain = mix(t1, t2, 0.5) - 0.5;
    return grain * (1.0 + treble * 0.5);
}

// Tape tracking error: horizontal wobble with jitter
fn tapeTracking(uv: vec2<f32>, time: f32, jitterAmt: f32, bass: f32) -> f32 {
    let linePhase = floor(uv.y * 480.0);
    let lineHash = hash21(vec2<f32>(linePhase, floor(time * 30.0)));
    let trackingError = sin(time * 8.0 + linePhase * 0.1) * 0.003 * jitterAmt;
    let dropout = step(1.0 - bass * 0.08, lineHash) * 0.01 * bass;
    return trackingError + dropout;
}

// Time-varying VHS chromatic aberration (channel delay)
fn vhsChromatic(uv: vec2<f32>, time: f32, strength: f32) -> vec3<f32> {
    let rShift = sin(time * 3.7 + uv.y * 50.0) * strength * 0.003;
    let gShift = sin(time * 5.3 + uv.y * 40.0) * strength * 0.0015;
    let bShift = sin(time * 2.1 + uv.y * 60.0) * strength * 0.003;
    return vec3<f32>(rShift, gShift, bShift);
}

// Scanlines with VHS-specific intensity variation
fn vhsScanlines(y: f32, time: f32, intensity: f32) -> f32 {
    let freq = 525.0;
    let scan = sin(y * freq) * 0.5 + 0.5;
    let fade = sin(y * freq * 0.5 + time * 1.5) * 0.2 + 0.8;
    return 1.0 - scan * intensity * fade;
}

// CRT barrel distortion
fn crtDistort(uv: vec2<f32>, k: f32) -> vec2<f32> {
    let center = uv - vec2<f32>(0.5);
    let r2 = dot(center, center);
    let distort = 1.0 + k * r2 + k * k * r2 * r2;
    return center * distort + vec2<f32>(0.5);
}

// Vignette (base guarded: pow of a negative base is NaN, so square by hand)
fn vignette(uv: vec2<f32>, strength: f32) -> f32 {
    let center = uv - vec2<f32>(0.5);
    let r = length(center) * 1.4142;
    let x = max(1.0 - r * strength, 0.0);
    return x * x;
}

// Analog warmth: color temperature shift toward orange/yellow
fn analogWarmth(color: vec3<f32>, amount: f32) -> vec3<f32> {
    let warmth = vec3<f32>(1.08, 1.02, 0.92);
    return mix(color, color * warmth, amount);
}

// Saturation roll-off: colors desaturate toward white in highlights
fn saturationRolloff(color: vec3<f32>, amount: f32) -> vec3<f32> {
    let luma = dot(color, vec3<f32>(0.299, 0.587, 0.114));
    let highlight = smoothstep(0.5, 1.0, luma);
    let desat = mix(color, vec3<f32>(luma), highlight * amount);
    return desat;
}

// Compression artifacts: subtle blockiness simulation
fn compressionArtifacts(uv: vec2<f32>, time: f32, strength: f32) -> f32 {
    let blockUV = floor(uv * vec2<f32>(64.0, 32.0)) / vec2<f32>(64.0, 32.0);
    let blockHash = hash21(blockUV + time * 0.1);
    return (blockHash - 0.5) * strength * 0.02;
}

// Noise bands: horizontal bands of noise
fn noiseBands(uv: vec2<f32>, time: f32, strength: f32) -> f32 {
    let bandY = floor(uv.y * 8.0);
    let bandHash = hash21(vec2<f32>(bandY, floor(time * 4.0)));
    let bandIntensity = smoothstep(0.85, 1.0, bandHash) * strength;
    return bandIntensity * (hash21(uv * 100.0 + time) - 0.5) * 0.1;
}

// Y / CbCr split used by the colour-under path (BT.601 weights).
fn rgbToYcc(c: vec3<f32>) -> vec3<f32> {
    let y = dot(c, vec3<f32>(0.299, 0.587, 0.114));
    return vec3<f32>(y, (c.b - y) * 0.564, (c.r - y) * 0.713);
}

fn yccToRgb(ycc: vec3<f32>) -> vec3<f32> {
    let y = ycc.x;
    let cb = ycc.y;
    let cr = ycc.z;
    return vec3<f32>(y + 1.403 * cr, y - 0.344 * cb - 0.714 * cr, y + 1.773 * cb);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }

    let bass   = plasmaBuffer[0].x;
    let mids   = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    let uv = vec2<f32>(global_id.xy) / resolution;
    let time = u.config.x;
    let mousePos = u.zoom_config.yz;
    let texel = 1.0 / resolution;

    // ── Cinematic params ──
    let crtK = -0.06;
    let vignetteStrength = 0.5 + bass * 0.2;
    let scanlineIntensity = 0.06 + treble * 0.04;
    let warmthAmount = 0.15 + mids * 0.1;
    let saturationRoll = 0.3 + treble * 0.2;
    let compressionStr = 0.5 + bass * 0.3;
    let noiseBandStr = 0.4 + treble * 0.3;

    // Apply CRT barrel distortion
    let distortedUV = crtDistort(uv, crtK);
    let validUV = clamp(distortedUV, vec2<f32>(0.0), vec2<f32>(1.0));

    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, validUV, 0.0).r;
    let depthScatter = mix(0.7, 1.3, depth);

    let bleedStrength = u.zoom_params.x * bass_env(bass, mids);
    let jitterAmt = u.zoom_params.y;
    let driftSpeed = u.zoom_params.z;
    let rgbShift = u.zoom_params.w * depthScatter;
    let bleedWidth = u.zoom_params.w;   // raw slider: colour-under bandwidth scale

    // Audio-reactive jitter: bass drives line dropout, treble adds micro-jitter.
    // The row hash is re-rolled ~24x/s so dropout rows flicker instead of sitting still.
    let lineHash = hash21(vec2<f32>(floor(time * 24.0), uv.y * resolution.y));
    let dropOut = step(1.0 - bass * 0.15, lineHash);
    // ×0.02: unscaled, this per-row vertical offset reached ±10% of the frame height.
    let microJitter = (hash21(vec2<f32>(time * 100.0, uv.y * 500.0)) - 0.5) * jitterAmt * (1.0 + treble) * 0.02;

    let dToMouse = uv - mousePos;
    let lenD = length(dToMouse);
    let safeDir = select(vec2<f32>(0.0), dToMouse / max(lenD, 0.0001), lenD > 0.001);
    let mouseDist = length(dToMouse);
    let mouseForce = smoothstep(0.3, 0.0, mouseDist) * 0.05;

    let jitter = microJitter + safeDir.y * mouseForce;
    let drift = sin(uv.y * 20.0 + time * driftSpeed * 5.0) * 0.005 * depthScatter;
    let bleed = (dropOut * 0.02) + bleedStrength * (0.02 + drift) * depthScatter;

    // ── IDEA 4: head-switching band ──
    // Where the drum hands over from one video head to the other, the last lines of every
    // field lose horizontal sync: the bottom ~2.5% of the frame shears sideways, more toward
    // the very bottom, re-jittered every field (~30/s). Scales with jitterAmt (the Noise
    // slider, zoom_params.y).
    let headZone = smoothstep(0.975, 1.0, uv.y);
    let headRow = floor(uv.y * resolution.y);
    let headJit = 0.6 + 0.4 * hash21(vec2<f32>(floor(time * 30.0), headRow * 0.13));
    let headSkew = headZone * headZone * (0.012 + jitterAmt * 0.04) * headJit;

    // The tape is written as ~240 lines per field; every timing fault below is per tape line.
    let tapeLine = floor(uv.y * 240.0);
    let fieldNo = floor(time * 30.0) % 512.0;

    // ── Idea 1: top-of-field flagging (§12.2B sync-pulse timing) ──
    // Right after the head switch the TV's horizontal PLL is still re-locking, so the first
    // lines of the field are displaced and settle exponentially: the picture's top "flag-waves".
    let flagWave = sin(time * 2.3) * 0.7 + sin(time * 5.9 + 1.7) * 0.3;
    let flagSkew = min(0.008 + jitterAmt * 0.12, 0.06) * (0.4 + 0.6 * flagWave) * exp(-tapeLine / 17.0);

    // ── Idea 2: rolling mistracking bar (§12.2B sync-pulse timing) ──
    // A head that strays off its track reads a band of weak RF. Tape-speed error makes the
    // band roll up the picture (Jitter Amount = how fast); inside it each line starts late by
    // a saw-tooth measured from the sync edge.
    let barPos = fract(0.62 - time * (0.04 + driftSpeed * 0.13)) * 1.3 - 0.15;
    let barDy = (uv.y - barPos) / 0.055;
    let barEnv = exp(-barDy * barDy * barDy * barDy) * clamp(jitterAmt * 3.6, 0.0, 1.0);
    let barSaw = fract(tapeLine * 0.137 + hash21(vec2<f32>(fieldNo, 3.0)));
    let barTear = barEnv * (barSaw - 0.3) * (0.018 + jitterAmt * 0.03);

    // ── Idea 3: oxide dropout comets + 1H dropout compensator (§12.2B dropout bursts) ──
    // Flaked oxide kills the RF for a stretch of one tape line. The envelope has a hard onset
    // and an exponential tail; while it is deep the VCR's delay line repeats the line above.
    let burstField = floor(time * 20.0) % 512.0;
    let burstKey = vec2<f32>(tapeLine, burstField);
    let burstOn = step(1.0 - min(0.006 + jitterAmt * 0.17, 0.08) - bass * 0.05, hash21(burstKey + vec2<f32>(31.0, 17.0)));
    let burstX = uv.x - hash21(burstKey + vec2<f32>(5.0, 91.0)) * 0.9;
    let burst = burstOn * step(0.0, burstX) * exp(-max(burstX, 0.0) * (6.0 + 18.0 * hash21(burstKey + vec2<f32>(67.0, 2.0))));
    let compensate = smoothstep(0.12, 0.3, burst) / 240.0;

    // Tape tracking error
    let trackingOffset = tapeTracking(uv, time, jitterAmt, bass) + headSkew;
    // Ideas 1+2 are time-base errors: the whole line (Y and C) arrives late together.
    let timeBase = flagSkew + barTear;

    // Time-varying VHS chromatic aberration
    let vhsCA = vhsChromatic(uv, time, 1.0 + bass * 0.5);

    // Chromatic bleed: R and B shift in opposite directions with VHS-specific offsets
    // Idea 3: `compensate` lifts all three channels to the previous tape line.
    let rOff = clamp(validUV + vec2<f32>(-bleed * (1.0 + rgbShift) + vhsCA.r + trackingOffset + timeBase, jitter - compensate), vec2<f32>(0.0), vec2<f32>(1.0));
    let bOff = clamp(validUV + vec2<f32>(bleed * (1.0 + rgbShift) + vhsCA.b + trackingOffset + timeBase, -jitter - compensate), vec2<f32>(0.0), vec2<f32>(1.0));
    let gOff = clamp(validUV + vec2<f32>(vhsCA.g + trackingOffset * 0.5 + timeBase, jitter * 0.5 - compensate), vec2<f32>(0.0), vec2<f32>(1.0));

    let r = textureSampleLevel(readTexture, u_sampler, rOff, 0.0).r;
    let gSample = textureSampleLevel(readTexture, u_sampler, gOff, 0.0);
    let g = gSample.g;
    let b = textureSampleLevel(readTexture, u_sampler, bOff, 0.0).b;
    let srcAlpha = gSample.a;

    // Mids add color flash during chroma shifts
    let flash = mids * 0.08 * bleed * 10.0;
    var rgb = vec3<f32>(r, g, b) + vec3<f32>(flash, flash * 0.5, flash * 0.2);

    // ── IDEA 1: colour-under bandwidth ──
    // A colour-under recording keeps luma at full bandwidth but squeezes chroma through a
    // ~0.6 MHz channel and demodulates it a few pixels late. Split the R/B-bled picture into
    // Y and CbCr, replace the chroma with a 7-tap horizontal box of the source taken to the
    // RIGHT of the luma position (delay + tap spacing both scale with Bleed Width), and keep
    // the sharp Y. Colour then spills past every vertical edge like a real Y/C tape.
    var ownYcc = rgbToYcc(rgb);

    // ── IDEA 5: luma peaking ──
    // A VCR's playback "sharpness" is a peaking filter on Y alone: Y + k·(Y − mean of the
    // neighbours 1.5 px either side), which rings a bright/dark halo on edges while the
    // colour-under chroma below stays soft.
    let peakStep = vec2<f32>(1.5 * texel.x, 0.0);
    let yLeft = rgbToYcc(textureSampleLevel(readTexture, u_sampler, clamp(gOff - peakStep, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb).x;
    let yRight = rgbToYcc(textureSampleLevel(readTexture, u_sampler, clamp(gOff + peakStep, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb).x;
    ownYcc.x = ownYcc.x + 0.7 * (ownYcc.x - 0.5 * (yLeft + yRight));

    // ── Idea 10: luma streaking after highlights ──
    // FM luma on tape has a weak low-frequency response (the DC-restore clamp has a time
    // constant), so after a bright object the rest of the line sags dark, and after a dark
    // one it floats light. Exponentially weighted luma 5..15 px to the LEFT is the line's
    // recent mean; the tail is the difference from the local source luma. Chroma Shift
    // (RF loading, with bass) deepens it.
    let yHere = rgbToYcc(gSample.rgb).x;
    var lfSum = 0.0;
    var lfW = 0.0;
    // two taps (5 and 15 px back) carry the same exponential line mean as a denser kernel at half the fetches
    for (var k = 0; k < 2; k = k + 1) {
        let back = 5.0 * (1.0 + 2.0 * f32(k)) * texel.x;
        let w = exp(-f32(k) * 0.9);
        let tapY = rgbToYcc(textureSampleLevel(readTexture, u_sampler, clamp(gOff - vec2<f32>(back, 0.0), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb).x;
        lfSum += tapY * w;
        lfW += w;
    }
    let streakK = 0.08 + 0.12 * clamp(bleedStrength, 0.0, 2.0);
    ownYcc.x = ownYcc.x - streakK * (lfSum / lfW - yHere);
    let chromaDelay = (2.5 + bleedStrength * 1.5) * bleedWidth * texel.x;
    let tapStep = (1.4 + bleedWidth * 1.2) * texel.x;
    var chromaSum = vec2<f32>(0.0);
    var tapLuma = vec3<f32>(0.0);   // x = tap 2, y = tap 3 (centre), z = tap 4 — for the cross-colour gradient
    for (var i = 0; i < 7; i = i + 1) {
        let tapUV = clamp(gOff + vec2<f32>(chromaDelay + f32(i - 3) * tapStep, 0.0), vec2<f32>(0.0), vec2<f32>(1.0));
        let tapYcc = rgbToYcc(textureSampleLevel(readTexture, u_sampler, tapUV, 0.0).rgb);
        chromaSum += tapYcc.yz;
        if (i == 2) { tapLuma.x = tapYcc.x; }
        if (i == 3) { tapLuma.y = tapYcc.x; }
        if (i == 4) { tapLuma.z = tapYcc.x; }
    }
    let softChroma = chromaSum / 7.0;
    let colourUnderMix = clamp(0.45 + bleedWidth * 0.2, 0.0, 0.9);
    var ycc = vec3<f32>(ownYcc.x, mix(ownYcc.yz, softChroma, colourUnderMix));

    // ── IDEA 2: cross-colour rainbow crawl ──
    // Fine horizontal luma detail sits in the chroma sub-carrier band on tape, so the decoder
    // reads it as a false colour whose hue rotates slowly with time and row. |dY/dx| from the
    // neighbouring chroma taps gates the leak; the hue wheel drifts at ~0.7 rad/s.
    let lumaGrad = abs(tapLuma.z - tapLuma.x) / max(2.0 * tapStep * resolution.x, 1.0) * 6.0;
    let crossColour = smoothstep(0.10, 0.45, lumaGrad) * (0.10 + bleedStrength * 0.05) * bleedWidth;
    let hueAng = time * 0.7 + uv.y * 28.0 + uv.x * 6.0;
    ycc.y += cos(hueAng) * crossColour;
    ycc.z += sin(hueAng) * crossColour;

    // ── IDEA 3: chroma loss in dropout rows ──
    // A tracking dropout kills the colour-under carrier before it kills luma: the row goes
    // grey, starting from a ragged left edge (each row has its own hashed start column with
    // a little per-frame jitter) and then staying grey to the right edge. A few rows drop
    // even at rest; bass pushes the rate up alongside the existing luma dropout.
    let rowKey = floor(uv.y * resolution.y);
    let chromaDropRow = step(1.0 - 0.025 - bass * 0.15, lineHash);
    let edgeStart = hash21(vec2<f32>(rowKey, 7.0)) * 0.35;
    let edgeRag = (hash21(vec2<f32>(rowKey, floor(time * 24.0))) - 0.5) * 0.06;
    let chromaDrop = chromaDropRow * smoothstep(edgeStart + edgeRag - 0.01, edgeStart + edgeRag + 0.01, uv.x);
    // Idea 2: the weak signal in the mistracking bar loses the colour-under carrier first.
    ycc = vec3<f32>(ycc.x, ycc.yz * (1.0 - chromaDrop) * (1.0 - barEnv * 0.65));

    rgb = yccToRgb(ycc);

    // ── Temporal film grain (Noise slider scales it: default 0.2 → HEAD's 0.08) ──
    let grain = vhsGrain(vec2<f32>(global_id.xy), time, treble);
    rgb = rgb + grain * jitterAmt * 0.4;
    // Idea 4: the switching lines also carry line noise.
    rgb = rgb + vec3<f32>((hash21(vec2<f32>(f32(global_id.x) * 0.37, headRow + floor(time * 30.0))) - 0.5) * headZone * 0.35);

    // Idea 2: FM snow — short white dashes where the bar's RF falls below the limiter.
    if (barEnv > 0.01) {
        let lineRnd = hash21(vec2<f32>(tapeLine, fieldNo));
        let dashCell = floor(uv.x * (35.0 + 130.0 * lineRnd * lineRnd) + lineRnd * 9.0);
        let snow = hash21(vec2<f32>(dashCell, tapeLine * 7.0 + fieldNo * 13.0));
        rgb += vec3<f32>((snow - 0.5) * barEnv * 0.16);
        rgb = mix(rgb, vec3<f32>(0.25 + snow * 0.75), barEnv * smoothstep(0.7, 0.95, snow));
    }
    // Idea 3: the comet's head is bright, grainy RF noise that dies away along the line.
    if (burst > 0.01) {
        let spark = hash21(vec2<f32>(floor(uv.x * 260.0), tapeLine + burstField * 3.0));
        rgb = mix(rgb, vec3<f32>(0.55 + spark * 0.65), clamp(burst * (0.35 + spark), 0.0, 0.95));
    }

    // ── Scanlines ──
    let scan = vhsScanlines(uv.y, time, scanlineIntensity);
    rgb = rgb * scan;

    // ── Vignette ──
    let vig = vignette(validUV, vignetteStrength * 0.7);
    rgb = rgb * mix(0.5, 1.0, vig);

    // ── Analog warmth ──
    rgb = analogWarmth(rgb, warmthAmount);

    // ── Saturation roll-off in highlights ──
    rgb = saturationRolloff(rgb, saturationRoll);

    // ── Compression artifacts ──
    let artifact = compressionArtifacts(uv, time, compressionStr);
    rgb = rgb + vec3<f32>(artifact);

    // ── Noise bands ──
    let nBand = noiseBands(uv, time, noiseBandStr);
    rgb = rgb + vec3<f32>(nBand);

    // Semantic alpha: the tape carries the source's transparency.
    let alpha = clamp(srcAlpha, 0.0, 1.0);

    let fresh = acesToneMap(max(rgb, vec3<f32>(0.0)));

    // ── Idea 9: recursive chroma noise reducer (THE READ) ──
    // Late VCRs ran a field-recursive DNR on the colour-under chroma: where the picture is still,
    // CbCr is averaged with the previous field, so dropout-row colour loss and chroma flicker settle
    // and colour seeps back into a dropped row; a motion detector on Y and CbCr cuts the recursion,
    // but slow motion under its threshold leaves the familiar lagging colour ghost. Luma (grain,
    // edges, streaks) is never recursed, so a still photo stays sharp. C is last frame's display
    // colour (same space as `fresh`); zero C or another effect's picture reads as motion → pass-through.
    let prevC = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0);
    let curYcc = rgbToYcc(fresh);
    let prvYcc = rgbToYcc(prevC.rgb);
    let dnrMotion = max(smoothstep(0.05, 0.14, abs(curYcc.x - prvYcc.x)),
                        smoothstep(0.10, 0.22, length(curYcc.yz - prvYcc.yz)));
    let dnrK = 0.55 * (1.0 - dnrMotion);
    let display = clamp(yccToRgb(vec3<f32>(curYcc.x, mix(curYcc.yz, prvYcc.yz, dnrK))), vec3<f32>(0.0), vec3<f32>(1.0));
    textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(display, alpha));
    textureStore(dataTextureA, global_id.xy, vec4<f32>(display, alpha));
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
