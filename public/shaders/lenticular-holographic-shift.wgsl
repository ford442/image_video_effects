// ═══════════════════════════════════════════════════════════════════
//  Lenticular Holographic Shift
//  Category: image
//  Features: lenticular, holographic, moire, perspective-shift, audio-beat, mouse-view, semantic-alpha
//  Complexity: Medium-High
//  Chunks From: _hash_library.wgsl (hash21)
//  Created: 2026-06-01
//  By: Grok (new image/video effect — holographic lenticular print that shifts color and perspective with mouse and audio rhythm)
//  Upgraded: 2026-07-31 — Visualist: A-slot role fix (display color → A, mask quad → B),
//            critically-damped view spring, click holo flashes, vertical view tilt, print grain.
//  Upgraded: 2026-11-10 — Ideas: (1) depth parallax per lens — each strip samples
//            the image shifted by depth x view angle, so near layers slide past far
//            ones like a real 3D lenticular; (2) cylindrical lens ridge specular —
//            a highlight line rides across every lenticule as the view rocks;
//            (3) ACES on display RGB.
//  Upgraded: 2026-11-22 — Rescue: the view spring lived in extraBuffer[133..134], which the
//            host zeroes every frame, so mouse.x never steered the print (viewPos read 0);
//            now stateless (viewPos = mouse.x).
//  Ideas: depth parallax per lens; cylindrical lens ridge specular; click holo flashes; vertical view tilt; print grain; cylinder-lens magnification (each lenticule magnifies its own slice); adjacent-view crosstalk ghost (neighbour view bleeds in at the lenticule seam); ridge glint afterglow; diffraction trail hue drift
//  Upgraded: 2026-12-07
//  A packing: rgb = display colour (ACES, trace-free); a = state tag in band (-124,-123]: -123 - 0.999*held glint
//             (texel (0,0): -123 - 0.999*fract(time/8) frame clock). writeTexture keeps semantic alpha.
//             C = previous A (ridge glint afterglow). B = (strip, moire, viewAngle, semantic alpha)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Shift, y=Frequency, z=Color, w=Beat

fn hash21(p: vec2<f32>) -> f32 {
    let h = dot(p, vec2<f32>(127.1, 311.7));
    return fract(sin(h) * 43758.5453123);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let res = u.config.zw;
    if (global_id.x >= u32(res.x) || global_id.y >= u32(res.y)) { return; }

    let uv = vec2<f32>(global_id.xy) / res;
    let time = u.config.x;

    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // Slider wiring (saved-preset contract — ids/defaults/ranges unchanged):
    //   x = View Shift (0.0–1.6)     → strip + chromatic shift amount
    //   y = Lenticular Frequency     → strip density (6–28 strips across)
    //   z = Holo Color Shift         → holographic hue offset
    //   w = Audio Beat Pulse         → beat-driven interference gain
    let shiftAmt = u.zoom_params.x * (0.8 + bass * 0.5);
    let freq = u.zoom_params.y * 22.0 + 6.0;
    let colorShift = u.zoom_params.z;
    let beat = u.zoom_params.w * (0.7 + treble * 0.9);

    let mouse = u.zoom_config.yz;

    // ── View angle = raw mouse.x ─────────────────────────────────────
    // The old critically-damped spring kept its position in extraBuffer[133..134],
    // but the host re-uploads (zeroes) extraBuffer[133..255] every frame, so every
    // invocation read viewPos = 0 and the pointer never rocked the print. Without
    // persistent state there is nothing to smooth, so the pointer drives the view
    // directly (same fix as knitted-fabric, 2026-10-27).
    let viewPos = mouse.x;

    // Slow sin(time * 0.3) drift stays additive.
    let viewAngle = (viewPos - 0.5) * 1.6 + sin(time * 0.3) * 0.1;

    // Vertical view tilt — the previously-unused mouse.y rocks strip phase.
    let tiltPhase = (mouse.y - 0.5) * 0.3;

    let input = textureSampleLevel(readTexture, u_sampler, uv, 0.0);

    // Lenticular slicing — vertical strips that shift with view (+ tilt)
    let strip = fract(uv.x * freq + viewAngle * shiftAmt * 1.8 + tiltPhase);
    let band = smoothstep(0.0, 0.18, strip) - smoothstep(0.82, 1.0, strip);
    let lensX = strip * 2.0 - 1.0;   // -1..1 across this lenticule

    // ── Idea 4: cylinder-lens magnification ──────────────────────────
    // Each lenticule is a cylinder lens that magnifies the interlaced slice behind
    // it: the sample is pulled toward the lenticule centre by a fraction of the
    // pixel's offset from that centre (0 at the centre, largest at the seam), and
    // snaps back at the next lenticule, so the print reads as vertical slivers, each
    // locally magnified. Strength rides the Shift role (0 at Shift 0).
    let lensDisp = vec2<f32>(-lensX * 0.22 * clamp(shiftAmt, 0.0, 1.0) / freq, 0.0);

    // Three color channels offset by view angle (holographic)
    let rUV = uv + lensDisp + vec2<f32>(viewAngle * shiftAmt * 0.012, 0.0);
    let gUV = uv + lensDisp + vec2<f32>(viewAngle * shiftAmt * 0.003, 0.0);
    let bUV = uv + lensDisp + vec2<f32>(viewAngle * shiftAmt * -0.009, 0.0);

    let r = textureSampleLevel(readTexture, u_sampler, clamp(rUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
    let g = textureSampleLevel(readTexture, u_sampler, clamp(gUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).g;
    let b = textureSampleLevel(readTexture, u_sampler, clamp(bUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;

    var col = vec3<f32>(r, g, b);

    // Idea 1: depth parallax — the lenticule selects a view whose offset
    // scales with scene depth (near = larger shift), quantised per strip.
    let stripId = floor(uv.x * freq + viewAngle * shiftAmt * 1.8 + tiltPhase);
    let stripCenterUV = vec2<f32>((stripId + 0.5 - viewAngle * shiftAmt * 1.8 - tiltPhase) / freq, uv.y);
    let sceneDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, clamp(stripCenterUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
    let parallaxUV = clamp(uv + lensDisp + vec2<f32>(viewAngle * shiftAmt * (sceneDepth - 0.5) * 0.04, 0.0), vec2<f32>(0.0), vec2<f32>(1.0));
    let parallaxCol = textureSampleLevel(readTexture, u_sampler, parallaxUV, 0.0).rgb;
    col = mix(col, parallaxCol, 0.55 * band);

    // ── Idea 5: adjacent-view crosstalk ghost ────────────────────────
    // Interlaced columns spill past the lens focal width, so near a lenticule seam
    // the neighbouring view bleeds in: a ghost of the picture displaced toward the
    // neighbour (which side = the seam this pixel is closest to), further for near
    // scene depth. Weighted by seam proximity and the Shift role.
    let seamSide = select(-1.0, 1.0, lensX > 0.0);
    let seam = smoothstep(0.45, 1.0, abs(lensX));
    let ghostUV = clamp(uv + lensDisp + vec2<f32>(seamSide * (0.15 + 0.45 * sceneDepth) / freq, 0.0), vec2<f32>(0.0), vec2<f32>(1.0));
    let ghostCol = textureSampleLevel(readTexture, u_sampler, ghostUV, 0.0).rgb;
    col = mix(col, ghostCol, 0.5 * seam * clamp(shiftAmt, 0.0, 1.0));

    // Strong moiré interference when view + audio align
    let moire = sin(strip * 38.0 + viewAngle * 14.0 + time * beat * 4.0) * 0.5 + 0.5;
    let moireMask = pow(moire * band, 1.6) * (0.4 + mids * 0.5);

    // Holographic color cycling
    let hue = fract(uv.y * 0.6 + viewAngle * 0.4 + time * 0.08 + colorShift);
    let holo = vec3<f32>(
        0.5 + 0.5 * sin(hue * 6.28318),
        0.5 + 0.5 * sin(hue * 6.28318 + 2.094),
        0.5 + 0.5 * sin(hue * 6.28318 + 4.188)
    );

    col = mix(col, col * holo, moireMask * 0.85);

    // Audio beat pulses the interference
    col += holo * moireMask * beat * 0.35;

    // ── Click holo flashes ───────────────────────────────────────────
    // Each live ripple adds a decaying moiré flash ring at its click point:
    // an expanding band with a ~1.2s fade, so clicks flare the foil.
    var clickFlash = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let rp = u.ripples[i];               // xy = click uv, z = start time
        let age = time - rp.z;
        if (rp.z > 0.0 && age > 0.0 && age < 1.2) {
            let dist = length(uv - rp.xy);
            let ring = exp(-abs(dist - age * 0.45) * 16.0);  // expanding band
            let fade = 1.0 - age / 1.2;                      // ~1.2s fade
            clickFlash += ring * fade * fade;
        }
    }
    clickFlash = min(clickFlash, 1.0);

    // Flash rides the strip bands so the foil itself appears to ignite;
    // local image luminance keeps image detail visible inside the flare.
    let luma = dot(input.rgb, vec3<f32>(0.299, 0.587, 0.114));
    let flashMask = clickFlash * band * (0.5 + beat * 0.5);
    col = mix(col, holo, flashMask * 0.6);
    col += holo * flashMask * 0.5 * (0.4 + 0.6 * luma);

    // Idea 2: cylindrical lens ridge — normal across the strip, specular
    // peak slides with view angle.
    let lensN = normalize(vec3<f32>(lensX, 0.0, sqrt(max(1.0 - lensX * lensX, 0.0)) + 0.2));
    let viewDir = normalize(vec3<f32>(viewAngle * 0.8, tiltPhase, 1.0));
    let lensSpec = pow(max(dot(reflect(-viewDir, lensN), vec3<f32>(0.0, 0.0, 1.0)), 0.0), 48.0);
    col += holo * lensSpec * (0.12 + beat * 0.15);
    // Broad glint lobe: the raw quantity the afterglow holds (Idea 6).
    let glintLobe = pow(max(dot(reflect(-viewDir, lensN), vec3<f32>(0.0, 0.0, 1.0)), 0.0), 12.0);

    // Subtle vignette for print feel
    let vign = smoothstep(0.72, 0.38, length(uv - 0.5));
    col *= 0.7 + vign * 0.3;

    // Fine print grain — hash21 dither keeps the foil from banding.
    let grain = hash21(uv * res + vec2<f32>(time, time * 0.7)) - 0.5;
    col += grain * 0.015 * (0.5 + moireMask);

    // Idea 3: ACES on display RGB.
    col = max(col, vec3<f32>(0.0));
    col = clamp((col * (2.51 * col + 0.03)) / (col * (2.43 * col + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));

    // Semantic alpha — higher on strong holographic bands
    let semantic_alpha = clamp(0.68 + moireMask * 0.55, 0.55, 1.0);

    // ── Idea 6: ridge glint afterglow ────────────────────────────────
    // When the print is rocked, the lens ridge glint sweeps across each
    // lenticule and leaves a brief bright streak, as a foil flash does on the
    // eye. A.a holds the glint lobe (tagged in band (-124,-123]); texel (0,0)
    // holds a frame clock, so the streak fades in real time (tau 0.18 s).
    // Only the deficit (held - now) is drawn, so a still view adds nothing.
    let gid = vec2<i32>(global_id.xy);
    let prevA = textureLoad(dataTextureC, gid, 0).a;
    let clockA = textureLoad(dataTextureC, vec2<i32>(0, 0), 0).a;
    let prevClock = (-123.0 - clockA) / 0.999 * 8.0;
    let dtGlint = fract((time - prevClock) / 8.0) * 8.0;
    let glintValid = prevA > -124.0 && prevA <= -123.0 && clockA > -124.0 && clockA <= -123.0 && dtGlint <= 0.5;
    let heldPrev = select(0.0, clamp((-123.0 - prevA) / 0.999, 0.0, 1.0) * exp(-dtGlint / 0.18), glintValid);
    let heldGlint = max(glintLobe, heldPrev);
    let trail = max(heldGlint - glintLobe, 0.0);
    // ── Idea 7: diffraction trail hue drift ──────────────────────────
    // An older streak has walked further through the foil's rainbow: the trail
    // takes the holo palette shifted by its age (1 - trail / held).
    var shown = col;
    if (trail > 0.002) {
        let trailAge = 1.0 - trail / max(heldGlint, 1e-4);
        let tHue = hue + 0.08 + 0.3 * trailAge;
        let trailTint = vec3<f32>(
            0.5 + 0.5 * sin(tHue * 6.28318),
            0.5 + 0.5 * sin(tHue * 6.28318 + 2.094),
            0.5 + 0.5 * sin(tHue * 6.28318 + 4.188)
        );
        shown = clamp(col + trailTint * trail * (0.45 + beat * 0.25), vec3<f32>(0.0), vec3<f32>(1.0));
    }

    textureStore(writeTexture, global_id.xy, vec4<f32>(shown, semantic_alpha));

    // Depth from holographic energy (click flashes lift the foil too)
    let d = clamp(0.28 + moireMask * 0.5 + clickFlash * 0.15, 0.0, 0.94);
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(d, 0.0, 0.0, 0.0));

    // A-slot rgb = DISPLAY color (trace-free) — masks must NOT live here;
    // A.a is the glint-afterglow state (see Idea 6).
    // rgb stays the trace-free display colour; a carries the glint state.
    let stateA = select(-123.0 - 0.999 * heldGlint, -123.0 - 0.999 * fract(time / 8.0), all(gid == vec2<i32>(0, 0)));
    textureStore(dataTextureA, global_id.xy, vec4<f32>(col, stateA));

    // B-slot = debug/mask quad — write-only storage, fine for masks.
    textureStore(dataTextureB, global_id.xy, vec4<f32>(strip, moire, viewAngle, semantic_alpha));
}
