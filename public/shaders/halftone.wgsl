// ═══════════════════════════════════════════════════════════════════
//  Retro Halftone
//  Category: retro-glitch
//  Features: mouse-focus, screen-rotation, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-09-09, 2026-11-02, 2026-12-07
//  Ideas: highlight skip (newsprint shine); overprint gain on plate overlap; Murray-Davies midtone gain; black trap under the K plate; wet-ink ghosting; plate hickeys
//  A packing: state — r = held ink coverage (1 - luminance of the inked sheet, before grain), g = b = 0,
//             a = -189 - 0.99*fract(t/8) (band (-190,-189] tag + clock). C (previous A) is read at the same texel.
//             writeTexture = ACES display RGBA (alpha = coverage mix, as before).
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI:  f32 = 3.14159265358979323846;
const PHI: f32 = 1.61803398874989484820;

fn luminance(c: vec3<f32>) -> f32 { return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722)); }

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// ═══ UNIQUE VISUAL IDEA helpers: paper fiber grain ═══
fn paperHash(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}
fn paperGrain(uv: vec2<f32>) -> f32 {
    // Anisotropic fibre noise — paper has a directional grain from the pulp rollers.
    let p = uv * vec2<f32>(520.0, 180.0);
    let i = floor(p); let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    let n = mix(mix(paperHash(i), paperHash(i + vec2<f32>(1.0, 0.0)), u.x),
                mix(paperHash(i + vec2<f32>(0.0, 1.0)), paperHash(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
    return n;
}

fn ellipDot(uv: vec2<f32>, center: vec2<f32>, radius: f32, axis: vec2<f32>, stretch: f32) -> f32 {
    let d = uv - center;
    let along = dot(d, axis);
    let perp  = vec2<f32>(d.x - along * axis.x, d.y - along * axis.y);
    let dStretched = sqrt((along * along) / max(stretch * stretch, 1e-3) + dot(perp, perp));
    let valid = step(1e-4, radius);
    return valid * smoothstep(radius, max(radius - 0.02, 0.0), dStretched);
}

fn screen_dot(uv: vec2<f32>, scale: f32, angle: f32, sample: vec3<f32>, channelMask: vec3<f32>,
              axis: vec2<f32>, stretch: f32, contrast: f32) -> f32 {
    let c = cos(angle);
    let s = sin(angle);
    let rot = mat2x2<f32>(c, -s, s, c);
    let rUV = rot * uv * scale;
    let grid = floor(rUV);
    let cellUv = rUV - grid;
    let density = clamp(dot((1.0 - sample) * channelMask, vec3<f32>(1.0)) * contrast, 0.0, 1.0);
    // ── Idea 1: Murray-Davies midtone gain — newsprint prints the midtone dot larger than the film
    let gained = clamp(density + 0.22 * density * (1.0 - density), 0.0, 1.0);
    let radius = gained * 0.5;
    return ellipDot(cellUv, vec2<f32>(0.5), radius, axis, stretch);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    if (global_id.x >= u32(u.config.z) || global_id.y >= u32(u.config.w)) { return; }

    let resolution = u.config.zw;
    let coords = vec2<i32>(global_id.xy);
    let uv = vec2<f32>(global_id.xy) / resolution;
    let aspect = resolution.x / max(resolution.y, 1.0);
    let time = u.config.x;

    let bass   = plasmaBuffer[0].x;
    let mids   = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    let mouse = u.zoom_config.yz;
    let mouseDown = u.zoom_config.w;

    let dM = length((uv - mouse) * vec2<f32>(aspect, 1.0));
    let focus = exp(-dM * dM * 8.0);
    let baseScale = max(mix(6.0, 64.0, clamp(u.zoom_params.x, 0.0, 1.0)), 1.0)
                  * (1.0 + focus * 2.0 + bass * 0.2);

    let velAngle = time * 0.5 + bass * 2.0;
    let velAxis = vec2<f32>(cos(velAngle), sin(velAngle));
    let stretch = mix(1.0, 1.0 + bass * 0.5 + treble * 0.3, focus * 0.7);
    let baseAngle = u.zoom_params.w * PI + bass * 0.4;
    let contrast = mix(0.5, 1.5, clamp(u.zoom_params.y, 0.0, 1.0));

    let sampleColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;

    // Idea 1: highlight skip — specular luma punches a hole in the screen.
    let hiSkip = 1.0 - smoothstep(0.72, 0.94, luminance(sampleColor));
    let skipContrast = contrast * mix(0.35, 1.0, hiSkip);

    let monoDot = screen_dot(uv, baseScale, baseAngle, sampleColor, vec3<f32>(0.299, 0.587, 0.114),
                             velAxis, stretch, skipContrast);
    let monoPalIdx = u32(clamp(luminance(sampleColor) * 255.0, 0.0, 255.0));
    let bufLen = arrayLength(&plasmaBuffer);
    let monoTint = plasmaBuffer[monoPalIdx % max(1u, bufLen)].rgb;
    let inkTint = mix(vec3<f32>(0.0), monoTint, mouseDown);
    let monoColor = mix(vec3<f32>(1.0), mix(vec3<f32>(0.0), inkTint, mouseDown), monoDot);

    // ═══ UNIQUE VISUAL IDEA: offset-press plate misregistration ═══
    // On a real press each CMYK plate prints in a separate pass; a loose press
    // leaves the plates slightly out of register. We offset each plate's *sampled
    // image* by a tiny, slowly-drifting vector so colours fringe apart like cheap
    // newsprint / risograph. Mouse press tightens registration (a "calibrated" press).
    let regAmt = mix(0.004, 0.0006, mouseDown) * (1.0 + bass * 0.5);
    let regC = vec2<f32>( cos(time * 0.7),        sin(time * 0.7)) * regAmt;
    let regM = vec2<f32>( cos(time * 0.5 + 2.1),  sin(time * 0.5 + 2.1)) * regAmt;
    let regY = vec2<f32>( cos(time * 0.9 + 4.2),  sin(time * 0.9 + 4.2)) * regAmt;
    let sampC = textureSampleLevel(readTexture, u_sampler, clamp(uv + regC, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    let sampM = textureSampleLevel(readTexture, u_sampler, clamp(uv + regM, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    let sampY = textureSampleLevel(readTexture, u_sampler, clamp(uv + regY, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;

    let cDot = screen_dot(uv, baseScale, baseAngle + 15.0 * PI / 180.0, sampC, vec3<f32>(1.0, 0.0, 0.0), velAxis, stretch, skipContrast);
    let mDot = screen_dot(uv, baseScale, baseAngle + 75.0 * PI / 180.0, sampM, vec3<f32>(0.0, 1.0, 0.0), velAxis, stretch, skipContrast);
    let yDot = screen_dot(uv, baseScale, baseAngle +  0.0 * PI / 180.0, sampY, vec3<f32>(0.0, 0.0, 1.0), velAxis, stretch, skipContrast);
    // ── Idea 2: black trap — the K plate spreads, and CMY chokes under it so a loose press does not flash paper
    let kDot = screen_dot(uv, baseScale * 1.05, baseAngle + 45.0 * PI / 180.0, sampleColor, vec3<f32>(0.299, 0.587, 0.114), velAxis, stretch, skipContrast * 1.12);
    let choke = kDot * 0.28;
    let cInk = cDot * (1.0 - choke);
    let mInk = mDot * (1.0 - choke);
    let yInk = yDot * (1.0 - choke);
    let cyan    = vec3<f32>(0.0, 0.7, 0.9);
    let magenta = vec3<f32>(0.9, 0.0, 0.6);
    let yellow  = vec3<f32>(0.95, 0.85, 0.0);
    let black   = vec3<f32>(0.05, 0.05, 0.08);
    var cmykColor = vec3<f32>(1.0);
    cmykColor *= mix(vec3<f32>(1.0), cyan,    cInk);
    cmykColor *= mix(vec3<f32>(1.0), magenta, mInk);
    cmykColor *= mix(vec3<f32>(1.0), yellow,  yInk);
    cmykColor *= mix(vec3<f32>(1.0), black,   kDot);

    // Overprint gain (kept) — dots swell where plates overlap.
    let overprint = cInk * mInk + mInk * yInk + yInk * kDot + cInk * kDot;
    cmykColor *= 1.0 - clamp(overprint * 0.12, 0.0, 0.35);

    let isMono = select(0.0, 1.0, u.zoom_params.z < 0.5);
    var outColor = mix(cmykColor, monoColor, isMono);

    // ── Idea 6: plate hickeys — dust on the plate prints a solid ink speck inside a clean white doughnut, fixed on the
    // plate (screen space), sparse.
    let hp = uv * vec2<f32>(aspect, 1.0) * 22.0;
    let hCell = floor(hp);
    if (paperHash(hCell + vec2<f32>(7.3, 1.9)) > 0.975) {
        let hCtr = hCell + 0.5 + (vec2<f32>(paperHash(hCell + 3.1), paperHash(hCell + 5.7)) - 0.5) * 0.5;
        let hr = length(hp - hCtr);
        let speck = 1.0 - smoothstep(0.05, 0.07, hr);
        let ring = smoothstep(0.06, 0.08, hr) * (1.0 - smoothstep(0.17, 0.21, hr));
        outColor = mix(outColor, vec3<f32>(1.0), ring);
        outColor = mix(outColor, vec3<f32>(0.06, 0.06, 0.08), speck);
    }

    // ── Idea 5: wet-ink ghosting — the blanket still carries wet ink from the last impression, so when the screen
    // re-lays (focus lens rescales the dots, bass turns the screen) the old dots print a faint fading phantom. C holds
    // only the held ink coverage (state); only the deficit (held - now) is drawn, after ACES, on writeTexture.
    let inkNow = clamp(1.0 - luminance(outColor), 0.0, 1.0);
    let prevS = textureLoad(dataTextureC, coords, 0);
    let clock = fract(time / 8.0) * 8.0;
    let inBand = prevS.a <= -189.0 && prevS.a > -190.0;
    let prevClock = clamp(-189.0 - prevS.a, 0.0, 0.99) / 0.99 * 8.0;
    let dtS = fract((clock - prevClock) / 8.0) * 8.0;
    let heldPrev = select(0.0, clamp(prevS.r, 0.0, 1.0) * exp(-dtS / 0.15), inBand && dtS <= 0.5);
    let heldInk = max(inkNow, heldPrev);
    let ghost = clamp(heldInk - inkNow, 0.0, 1.0) * 0.22;

    // Paper fibre grain — multiplies the ink so the white paper shows its texture
    // and ink density varies slightly across the sheet (cheap-stock authenticity).
    let grain = paperGrain(uv);
    outColor *= 0.92 + grain * 0.12;

    let coverage = 1.0 - luminance(outColor);
    let srcA = textureSampleLevel(readTexture, u_sampler, uv, 0.0).a;
    let alpha = clamp(coverage * 0.85 + focus * 0.15 + srcA * 0.08 + 0.05, 0.0, 1.0);
    let finalColor = vec4<f32>(acesToneMap(outColor) * (1.0 - ghost), alpha);

    textureStore(writeTexture, coords, finalColor);
    textureStore(dataTextureA, global_id.xy, vec4<f32>(heldInk, 0.0, 0.0, -189.0 - 0.99 * (clock / 8.0)));

    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
