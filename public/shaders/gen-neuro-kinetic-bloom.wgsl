// ═══════════════════════════════════════════════════════════════════
//  Neuro-Kinetic Bloom
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-09-14, 2026-11-19, 2026-11-29, 2026-12-07
//  Ideas: dendritic bifurcation (tertiary spine forks off every side-branch tip); saltatory action potentials hopping node-to-node along the axon; myelin pearling instability that swells/relaxes the trunk radius in bead trains; synaptic bouton crowns at branch terminals; vesicle release burst (boutons flash and shed a vesicle shell when the saltatory spike arrives); astrocyte haze (glial glow accumulated along the ray near the axons); myelin sheath with bare nodes of Ranvier (pale insulating sleeves pinched at the saltatory spacing, the spike flashes in the gaps); synaptic flash light (a releasing bouton lights nearby tissue with soft inverse-square falloff, §12.2F); afterdepolarisation glow (C read: a node that just fired keeps a fading teal depolarising afterpotential, real-time 0.3 s); Schwann cell nuclei (one lavender nucleus bulging mid-sleeve on every myelin internode)
//  A packing: A = (held spike excitation E 0..2, hit distance t, frame clock = time mod 64, tag -43.5) = afterdepolarisation state (Idea 9); C reads it back.
//             writeTexture = ACES display RGBA (alpha = bloom presence), unchanged plus the Idea 9 glow; depth unchanged
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Bloom Extension, y=Repulsion Radius, z=Vein Glow, w=Camera Zoom

fn rot(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn sdCapsule(p: vec3<f32>, a: vec3<f32>, b: vec3<f32>, r: f32) -> f32 {
    let pa = p - a;
    let ba = b - a;
    let h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

fn hash31(c: vec3<f32>) -> f32 {
    return fract(sin(dot(c, vec3<f32>(12.9898, 78.233, 37.719))) * 43758.5453);
}

struct Tissue {
    d: f32,       // step distance
    vein: f32,    // vein material
    ap: f32,      // saltatory action-potential intensity
    myelin: f32,  // myelin sleeve coverage on the trunk
    node: f32,    // bare node-of-Ranvier coverage on the trunk
    flash: f32,   // light received from the nearest releasing bouton
}

fn map(p: vec3<f32>, sprung_mouse: vec2<f32>, held: f32) -> Tissue {
    var pos = p;
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    let mouse_rot = (sprung_mouse * 2.0 - 1.0) * 3.14;

    let rot_xz = pos.xz * rot(u.config.x * 0.1 + mouse_rot.x);
    pos.x = rot_xz.x;
    pos.z = rot_xz.y;

    let rot_yz = pos.yz * rot(u.config.x * 0.05 + mouse_rot.y);
    pos.y = rot_yz.x;
    pos.z = rot_yz.y;

    // Flora Repetition
    let spacing = 6.0;
    // RESCUE 2026-11-29: the id used floor() while the repetition uses round(), so every
    // per-cell phase changed half way through each flora (seam across trunk and boutons).
    let cell = round(pos / spacing);
    pos = pos - spacing * cell;

    // Audio-reactive Twist (bass drives the writhing motion)
    let twist_amount = 0.5 + sin(u.config.x * 0.5 + bass * 6.28) * 0.2 + bass * 0.15;
    let twisted_xy = pos.xy * rot(pos.z * twist_amount);
    pos.x = twisted_xy.x;
    pos.y = twisted_xy.y;

    // Mouse Repulsion (holding the pointer shoves the flora harder)
    // RESCUE 2026-11-29: the push centre now sits under the cursor on the z = 0 plane.
    // HEAD's (mouse * 2 - 1) * 10 was vertically mirrored in Generative present and left
    // the visible area for most pointer heights.
    let planeDepth = 12.0 - u.zoom_params.w;
    let mouse_pos = vec3<f32>((sprung_mouse.x - 0.5) * u.config.z / u.config.w * planeDepth,
                              (0.5 - sprung_mouse.y) * planeDepth, 0.0);
    let dist_to_mouse = length(p - mouse_pos);
    if (dist_to_mouse < u.zoom_params.y) {
        let push = (p - mouse_pos) / max(dist_to_mouse, 0.001) * (u.zoom_params.y - dist_to_mouse) * (0.5 + held * 0.4);
        pos = pos + push;
    }

    let branch_length = 3.0 + sin(u.config.x * 0.7 + mids * 4.0) * u.zoom_params.x * (1.0 + mids * 0.4);
    // IDEA 3: myelin pearling instability along the trunk.
    // (RESCUE 2026-11-29: HEAD multiplied TIME by 2 + 1.5 * bass, so every bass change jumped
    // the phase; the rate is constant now and bass deepens the pearls instead.)
    let pearling = pow(0.5 + 0.5 * cos(pos.z * 8.0 - u.config.x * 2.0), 3.0);
    // ── Idea 7: myelin sheath and nodes of Ranvier ─────────────────────────
    // A myelinated axon is a chain of lipid sleeves separated by short bare gaps. The
    // gaps sit on multiples of the saltatory nodeSpacing, so the spike lands in them.
    let nodeSpacing = 0.9;
    let toNode = abs(pos.z - nodeSpacing * round(pos.z / nodeSpacing));
    let sheath = smoothstep(0.06, 0.24, toNode);
    let trunkRadius = mix(0.17, 0.3 + pearling * (0.06 + bass * 0.03), sheath);
    let d_branch = sdCapsule(pos, vec3<f32>(0.0, 0.0, -branch_length), vec3<f32>(0.0, 0.0, branch_length), trunkRadius);
    let sideA = sdCapsule(pos, vec3<f32>(0.0), vec3<f32>(branch_length * 0.65, branch_length * 0.25, 0.0), 0.18);
    let sideB = sdCapsule(pos, vec3<f32>(0.0), vec3<f32>(-branch_length * 0.65, -branch_length * 0.2, 0.0), 0.18);

    // Native idea 1: dendritic bifurcation — each side branch forks again at its
    // tip into two thinner spines (second-generation dendrites).
    let tipA = vec3<f32>(branch_length * 0.65, branch_length * 0.25, 0.0);
    let tipB = vec3<f32>(-branch_length * 0.65, -branch_length * 0.2, 0.0);
    let forkLen = branch_length * 0.28;
    let spineA1 = sdCapsule(pos, tipA, tipA + vec3<f32>(forkLen * 0.8, forkLen * 0.55, forkLen * 0.6), 0.1);
    let spineA2 = sdCapsule(pos, tipA, tipA + vec3<f32>(forkLen * 0.8, forkLen * 0.35, -forkLen * 0.6), 0.1);
    let spineB1 = sdCapsule(pos, tipB, tipB + vec3<f32>(-forkLen * 0.8, -forkLen * 0.5, forkLen * 0.6), 0.1);
    let spineB2 = sdCapsule(pos, tipB, tipB + vec3<f32>(-forkLen * 0.8, -forkLen * 0.3, -forkLen * 0.6), 0.1);
    let spines = min(min(spineA1, spineA2), min(spineB1, spineB2));
    // IDEA 4: synaptic boutons — bulbous neurotransmitter terminals at branch tips.
    let boutonA = length(pos - tipA) - 0.15;
    let boutonB = length(pos - tipB) - 0.15;
    let boutons = min(boutonA, boutonB);
    // IDEA 5: vesicle release — when the conduction front reaches the terminal,
    // a thin shell of neurotransmitter vesicles expands off each bouton.
    // (RESCUE 2026-11-29: constant rate; HEAD's time * (0.35 + 0.25 * bass) jumped with bass.)
    let releasePhaseRaw = fract(u.config.x * 0.35 + hash31(cell));
    let release = smoothstep(0.8, 1.0, releasePhaseRaw);
    let shellR = 0.18 + release * 0.45;
    let shell = abs(min(length(pos - tipA), length(pos - tipB)) - shellR);
    let vesicleGlow = exp(-shell * 18.0) * release * (1.0 - release * 0.6) * (1.0 + bass * 0.5);
    let bloomBranch = min(min(min(d_branch, min(sideA, sideB)), spines), boutons);

    // Native idea 2: saltatory conduction — a spike front sweeps the axon but only
    // lights up at discrete nodes of Ranvier, so the glow hops node to node.
    let conductionPhase = releasePhaseRaw;
    let zFront = -branch_length + conductionPhase * 2.0 * branch_length;
    let nodeFront = floor(zFront / nodeSpacing) * nodeSpacing;
    let onAxon = exp(-max(d_branch - 0.05, 0.0) * 12.0);
    // The bare membrane at a node fires harder than the insulated sleeve around it.
    let actionPotential = exp(-abs(pos.z - nodeFront) * 5.0) * onAxon * (1.4 - 0.6 * sheath)
        + vesicleGlow + exp(-max(boutons, 0.0) * 10.0) * release * 1.5;

    // ── Idea 8: synaptic flash light (soft inverse-square) ─────────────────
    // Transmitter release lights the surrounding tissue: I * r0^2 / (d^2 + r0^2) from the
    // nearest bouton, rising with the release and decaying after it (phase wraps cleanly).
    // main() uses it on surfaces and on the glial haze each ray passes through.
    let tail = max(1.0 - releasePhaseRaw * 1.8, 0.0);
    let flashI = max(release, tail * tail);
    let bd = boutons + 0.15;                      // distance to the nearest bouton centre
    let flash = flashI * 0.35 / (bd * bd + 0.35);

    // Vein displacement
    let vein = sin(pos.z * 10.0 - u.config.x * 5.0) * sin(atan2(pos.y, pos.x) * 6.0);
    let final_d = bloomBranch - vein * 0.05 * u.zoom_params.z;

    // sleeve coverage only where the trunk is the nearest part of the cell
    let onTrunk = 1.0 - smoothstep(0.0, 0.07, d_branch - bloomBranch);
    return Tissue(final_d * 0.5, vein, actionPotential, sheath * onTrunk, (1.0 - sheath) * onTrunk, flash);
}

// ── Idea 10 helper: the hit point in its flora's local tissue frame ───────────────
// The same camera-orbit, repetition, twist and repulsion transforms as map(), evaluated
// once after the march (the march itself is untouched). xyz = local position, w = cell hash.
fn tissueFrame(p: vec3<f32>, sprung_mouse: vec2<f32>, held: f32) -> vec4<f32> {
    var pos = p;
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mouse_rot = (sprung_mouse * 2.0 - 1.0) * 3.14;
    let rot_xz = pos.xz * rot(u.config.x * 0.1 + mouse_rot.x);
    pos.x = rot_xz.x;
    pos.z = rot_xz.y;
    let rot_yz = pos.yz * rot(u.config.x * 0.05 + mouse_rot.y);
    pos.y = rot_yz.x;
    pos.z = rot_yz.y;
    let cell = round(pos / 6.0);
    pos = pos - 6.0 * cell;
    let twist_amount = 0.5 + sin(u.config.x * 0.5 + bass * 6.28) * 0.2 + bass * 0.15;
    let twisted_xy = pos.xy * rot(pos.z * twist_amount);
    pos.x = twisted_xy.x;
    pos.y = twisted_xy.y;
    let planeDepth = 12.0 - u.zoom_params.w;
    let mouse_pos = vec3<f32>((sprung_mouse.x - 0.5) * u.config.z / u.config.w * planeDepth,
                              (0.5 - sprung_mouse.y) * planeDepth, 0.0);
    let dist_to_mouse = length(p - mouse_pos);
    if (dist_to_mouse < u.zoom_params.y) {
        pos = pos + (p - mouse_pos) / max(dist_to_mouse, 0.001) * (u.zoom_params.y - dist_to_mouse) * (0.5 + held * 0.4);
    }
    return vec4<f32>(pos, hash31(cell + vec3<f32>(17.0, 3.0, 11.0)));
}

fn calcNormal(p: vec3<f32>, m: vec2<f32>, held: f32) -> vec3<f32> {
    let e = vec2<f32>(1.0, -1.0) * 0.5773 * 0.001;
    return normalize( e.xyy*map( p + e.xyy, m, held ).d +
                      e.yyx*map( p + e.yyx, m, held ).d +
                      e.yxy*map( p + e.yxy, m, held ).d +
                      e.xxx*map( p + e.xxx, m, held ).d );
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
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let coords = vec2<i32>(global_id.xy);
    let dims = textureDimensions(writeTexture);
    if (coords.x >= i32(dims.x) || coords.y >= i32(dims.y)) { return; }

    // Audio reactivity: bass = bloom pulse, mids = vein growth, treble = glow sparkle
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
    let held = select(0.0, 1.0, u.zoom_config.w > 0.5);

    // HEAD sprung the cursor through extraBuffer[133..138], which is re-uploaded
    // (zeroed) every frame, so the spring never held state — use the cursor directly.
    let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));

    let uv01 = (vec2<f32>(coords) + vec2<f32>(0.5)) / vec2<f32>(dims);
    let uv = (vec2<f32>(coords) - 0.5 * vec2<f32>(dims)) / f32(dims.y);
    let ro = vec3<f32>(0.0, 0.0, -12.0 + u.zoom_params.w);
    let rd = normalize(vec3<f32>(uv, 1.0));

    var t = 0.0;
    var mat_id = 0.0;
    var actionPotential = 0.0;
    var myelin = 0.0;
    var node = 0.0;
    var flash = 0.0;
    var astro = 0.0; // IDEA 6: astrocyte haze accumulated near the tissue
    var synGlow = 0.0; // Idea 8: transmitter light scattered by that haze
    for(var i = 0; i < 80; i++) {
        let p = ro + rd * t;
        let res = map(p, mouse, held);
        if(res.d < 0.001 || t > 50.0) {
            mat_id = res.vein;
            actionPotential = res.ap;
            myelin = res.myelin;
            node = res.node;
            flash = res.flash;
            break;
        }
        astro += exp(-max(res.d, 0.0) * 6.0) * 0.012;
        synGlow += res.flash * res.flash * exp(-max(res.d, 0.0) * 2.5 - 0.02 * t * t) * 0.03;
        t += max(res.d, 0.002);
    }

    // The orbiting camera sometimes starts inside the tissue (t = 0, e.g. the very first
    // frame). The new sleeve / node / flash light fades out there so that case stays dark.
    let nearFade = smoothstep(0.0, 0.6, t);
    myelin *= nearFade;
    node *= nearFade;
    flash *= nearFade;

    let synColor = vec3<f32>(0.35, 0.7, 1.0) * (0.55 + bass * 0.3) * (0.5 + u.zoom_params.z * 0.5);

    var col = vec3<f32>(0.02, 0.05, 0.1); // Deep sea void
    let hit = t < 50.0;
    var glowMass = 0.0;
    var presence = 0.0;
    if (hit) {
        let p = ro + rd * t;
        let n = calcNormal(p, mouse, held);
        let lig = normalize(vec3<f32>(0.8, 0.7, -0.6));
        let dif = clamp(dot(n, lig), 0.0, 1.0);

        let baseColor = vec3<f32>(0.05, 0.1, 0.15);
        let veinColor = vec3<f32>(0.0, 1.0, 0.5) * max(0.0, mat_id) * (2.0 + mids * 3.0 + treble * 1.5);

        // Idea 7: myelin insulates — it dims the vein glow under the sleeve (the veins still
        // show through) and reads as pale pearly lipid with a grazing-angle sheen.
        col = baseColor * dif + veinColor * u.zoom_params.z * (1.0 + bass * 0.5) * (1.0 - 0.45 * myelin);
        let sheen = pow(1.0 - clamp(abs(dot(n, rd)), 0.0, 1.0), 3.0);
        col += myelin * (vec3<f32>(0.15, 0.13, 0.24) * (0.3 + 0.7 * dif) + vec3<f32>(0.16, 0.3, 0.45) * sheen);
        col += node * vec3<f32>(0.05, 0.42, 0.5);       // resting membrane shows in the gap
        // ── Idea 10: Schwann cell nuclei ──────────────────────────────────────
        // Each internode sleeve is ONE Schwann cell wrapped round the axon; its nucleus bulges
        // half way between two nodes of Ranvier, on one side (hashed per sleeve). A soft
        // lavender oval on the sleeve surface, lit like the lipid around it.
        if (myelin > 0.01) {
            let tf = tissueFrame(p, mouse, held);
            let sleeveK = floor(tf.z / 0.9);
            let dz = tf.z - (sleeveK + 0.5) * 0.9;
            let nucAng = hash31(vec3<f32>(sleeveK, tf.w * 97.0, 5.0)) * 6.2831853;
            var da = atan2(tf.y, tf.x) - nucAng;
            da = da - 6.2831853 * round(da / 6.2831853);
            let nucleus = exp(-(dz * dz) / (0.13 * 0.13) - (da * da) / (0.5 * 0.5));
            col += vec3<f32>(0.42, 0.3, 0.62) * nucleus * myelin * (0.35 + 0.65 * dif + 0.4 * sheen);
        }
        // Saltatory spike: cool white-cyan flash at the firing node of Ranvier
        col += vec3<f32>(0.55, 0.95, 1.0) * actionPotential * (1.1 + bass * 0.5) * (0.5 + u.zoom_params.z * 0.5);
        // Idea 8: the released transmitter's light soaks the neighbouring surfaces
        // screen-style add: surfaces that already glow keep their colour and detail
        col += synColor * flash * (0.2 + 0.8 * dif) * 0.75 * clamp(vec3<f32>(1.0) - col, vec3<f32>(0.0), vec3<f32>(1.0));
        let fogT = 1.0 - exp(-0.02 * t * t);
        col = mix(col, vec3<f32>(0.01, 0.02, 0.05), fogT);
        glowMass = clamp(max(0.0, mat_id) * u.zoom_params.z + dif * 0.3 + actionPotential * 0.4 + flash * 0.3, 0.0, 1.0);
        // RESCUE 2026-11-29: coverage now fades out with the fog; HEAD gave fully fogged
        // (invisible) tissue 0.25..1.0 alpha, which composited as noise. Visible tissue keeps
        // HEAD's alpha.
        presence = smoothstep(0.02, 0.3, 1.0 - fogT);
    }

    var clickBloom = 0.0;
    let aspect = f32(dims.x) / f32(dims.y);
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = u.config.x - ripple.z;
        if (age >= 0.0 && age < 2.0) {
            // RESCUE 2026-11-29: Generative present shows storage row 0 at the bottom, so the
            // ring is centred at row 1 - click.y (HEAD drew it mirrored).
            let radius = length((uv01 - vec2<f32>(ripple.x, 1.0 - ripple.y)) * vec2<f32>(aspect, 1.0));
            clickBloom = max(clickBloom, exp(-abs(radius - age * 0.18) * 65.0) * exp(-age * 1.5));
        }
    }
    // astrocyte haze: soft violet glial glow, mids swell it
    col += vec3<f32>(0.25, 0.12, 0.45) * astro * (0.6 + mids * 0.8) * (0.5 + u.zoom_params.z * 0.5);
    col += vec3<f32>(0.08, 1.1, 0.55) * clickBloom * (0.5 + mids * 0.35);
    synGlow = min(synGlow, 0.35);
    col += synColor * synGlow;                    // Idea 8: flash halo in the haze

    // Alpha encodes bloom presence: lit vein mass over the void, never flat 1.0
    let alpha = clamp((select(0.0, 0.25, hit) + glowMass) * presence + astro * 0.15 + synGlow * 0.4 + treble * 0.1 + clickBloom * 0.35, 0.0, 0.97);
    var out = vec4<f32>(acesToneMap(col * 1.1), alpha);

    // ── Idea 9: afterdepolarisation glow (THE READ) ─────────────────────────
    // After the saltatory spike hops on, the node it left stays partly depolarised for a
    // moment (the depolarising afterpotential), so a just-fired node keeps a fading teal glow.
    // A holds the spike excitation E seen at this pixel's surface, the hit distance and a
    // frame clock; C gives last frame's. E_held = max(E_now, E_prev * exp(-dt / 0.3 s)) in real
    // time (frame-rate independent); only the deficit E_held - E_now is drawn, in display
    // space after ACES, on writeTexture only (A stays trace-free). History is accepted only
    // with this shader's tag, a clock 0..1 s old and the same surface (hit distance within
    // 0.25), so zero / foreign C and moving tissue add nothing.
    let clockNow = u.config.x - 64.0 * floor(u.config.x / 64.0);
    let eNow = select(0.0, clamp(actionPotential, 0.0, 2.0) * nearFade, hit);
    var eHeld = eNow;
    if (hit) {
        let prevE = textureLoad(dataTextureC, coords, 0);
        var eDt = clockNow - prevE.z;
        if (eDt < 0.0) { eDt = eDt + 64.0; }
        let eValid = prevE.w > -44.0 && prevE.w <= -43.0 && eDt <= 1.0 && abs(prevE.y - t) < 0.25;
        if (eValid) {
            eHeld = max(eNow, clamp(prevE.x, 0.0, 2.0) * exp(-eDt / 0.3));
        }
        let afterPot = (eHeld - eNow) * presence;
        let adpCol = vec3<f32>(0.2, 0.85, 0.78) * afterPot * 0.45 * (0.5 + u.zoom_params.z * 0.5);
        out = vec4<f32>(out.rgb + adpCol * (vec3<f32>(1.0) - out.rgb), out.a);
    }

    // Depth: ray-march hit distance mapped to [0,1] (near = closer to camera)
    let depth = select(0.0, clamp(1.0 - t / 50.0, 0.0, 1.0), hit);
    textureStore(writeTexture, coords, out);
    textureStore(writeDepthTexture, coords, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coords, vec4<f32>(eHeld, t, clockNow, -43.5));
}
