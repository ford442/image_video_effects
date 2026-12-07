// ═══════════════════════════════════════════════════════════════════
//  Fractal Neuro-Mycelium Lattice
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-10, 2026-10-25, 2026-11-29, 2026-12-07
//  Ideas: synaptic bouton halo — soft inverse-square scatter integrated along the march from the node distance map() already returns (§12.2F); helical nerve-bundle twist of the lattice along the flight axis (§12.2E additive domain twist); myelin beading (sheath segments with dark node-of-Ranvier gaps banded along the lattice); refractory tail (teal after-glow trailing each runner, then a dim hyperpolarised gap); kept: action-potential runners along Voronoi edges; synapse flash at nodes; saltatory conduction (the spike regenerates node of Ranvier to node, a whole internode sharing one phase, and flashes in each gap); anastomosis knots (fibres swell where Voronoi edges fuse and discharge amber on their own beat); looming spike afterglow (C read at the flight-advected coord, emissive hues held with per-channel lag, §12.9I); volley field-potential haze (extracellular glow swept along the bundle by the conduction clock)
//  A packing: ACES display RGBA (C read back as display colour for the looming afterglow)
//  HEAD fixes: camera flew along an integer-lattice line through the node spheres (inside a sphere ~30% of the time -> flat frame)
//  Rescue 2026-11-29: Voronoi walls (a closed foam, flat cyan wash) -> fibres on the true Voronoi edges; runner/bead
//  phase used wall distance (constant on a surface) -> coordinate along the edge; generative present shows storage row 0
//  at the screen bottom, so the earlier uv.y negation mirrored pointer and picture -> removed
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: .x = Branch Density, .y = Flow Speed, .z = Glow Intensity, .w = Audio Reactivity

const MAX_STEPS = 64;
const MAX_DIST = 30.0;
const PI = 3.14159265359;

fn rot(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn hash33(p3_in: vec3<f32>) -> vec3<f32> {
    var p3 = fract(p3_in * vec3<f32>(0.1031, 0.1030, 0.0973));
    p3 = p3 + dot(p3, p3.yxz + 33.33);
    return fract((p3.xxy + p3.yxx) * p3.zyx);
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / max(k, 0.001), 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Animated Voronoi site inside lattice cell c.
fn site(c: vec3<f32>, flow: f32) -> vec3<f32> {
    let h = hash33(c);
    // parabolic sine: 27 sites per sample, so the drift avoids transcendentals
    let x = fract((flow + h * 10.0) * 0.15915494) * 2.0 - 1.0;
    // sites stay close to their own cell so the 27-cell search never loses one
    return vec3<f32>(0.5) + (h - 0.5) * 0.8 - x * (vec3<f32>(1.0) - abs(x)) * 0.4;
}

// returns (distance bound to the nearest Voronoi edge, junction coordinate,
// coordinate along that edge)
// An edge is where the three nearest sites are equally far. The spread of
// F1..F3 vanishes exactly there, never exceeds F3 - F1 (so half of it is a safe
// SDF), and being symmetric in the three it gives round, crease-free fibres.
fn voronoi_edges(x: vec3<f32>, flow: f32) -> vec3<f32> {
    let p = floor(x);
    let f = fract(x);

    // three nearest sites (an edge is shared by exactly these three cells)
    var first = vec3<f32>(0.0);
    var second = vec3<f32>(0.0);
    var third = vec3<f32>(0.0);
    // four smallest squared site distances
    var F = vec4<f32>(8.0);
    for (var i = -1; i <= 1; i++) {
        for (var j = -1; j <= 1; j++) {
            for (var k = -1; k <= 1; k++) {
                let b = vec3<f32>(f32(i), f32(j), f32(k));
                let r = b - f + site(p + b, flow);
                let d = dot(r, r);
                if (d < F.x) {
                    F = vec4<f32>(d, F.x, F.y, F.z);
                    third = second;
                    second = first;
                    first = r;
                } else if (d < F.y) {
                    F = vec4<f32>(F.x, d, F.y, F.z);
                    third = second;
                    second = r;
                } else if (d < F.z) {
                    F = vec4<f32>(F.x, F.y, d, F.z);
                    third = r;
                } else if (d < F.w) {
                    F.w = d;
                }
            }
        }
    }

    let D = sqrt(F);
    let a = D.y - D.x;
    let c = D.z - D.x;
    let edge = sqrt((a * a + c * c + (c - a) * (c - a)) * 0.5) * 0.5;
    // Junctions are where four cells meet, so the fourth-nearest site is as
    // close as the nearest. F4 - F1 is continuous and grows along each fibre.
    let junction = D.w - D.x;
    // The edge runs normal to the triangle of its three sites, so the height
    // above that triangle measures along the fibre (and not around it).
    let axis = cross(second - first, third - first);
    let axial = abs(dot(first + second + third, axis)) * 0.33333 * inverseSqrt(max(dot(axis, axis), 1e-6));

    return vec3<f32>(edge, junction, axial);
}

struct Lat {
    d: f32,        // sdf, world units
    edge: f32,     // distance to the filament axis, lattice units
    node: f32,     // distance to the integer-lattice node, lattice units
    junction: f32, // distance to the nearest filament junction, lattice units
    knot: f32,     // 1 inside a fused junction
    axial: f32,    // coordinate along the filament, lattice units
    soma: f32,     // 1 on a node sphere, 0 on a fibre
    seed: f32,     // per-node random phase
}

// lens: 0 at the camera, 1 from about half a cell away
fn map(p: vec3<f32>, audio: f32, lens: f32) -> Lat {
    let density = max(u.zoom_params.x, 0.1);
    let flow_speed = u.zoom_params.y;
    let t = u.config.x * flow_speed;

    var pos = p;

    // world y is up on screen, mouse y runs down
    let mouse_pos = vec2<f32>(u.zoom_config.y - 0.5, 0.5 - u.zoom_config.z) * 2.0;
    let m_dist = length(pos.xy - mouse_pos * 5.0);
    let pull = smoothstep(3.0, 0.0, m_dist);
    pos.x -= mouse_pos.x * pull * 2.0;
    pos.y -= mouse_pos.y * pull * 2.0;

    // ── Idea (2026-10-25): helical nerve-bundle twist (§12.2E additive domain twist).
    // The lattice spirals about the flight axis before the existing map, so the
    // fibres corkscrew toward the viewer instead of running dead straight.
    let twistA = p.z * 0.11;
    let twistC = cos(twistA);
    let twistS = sin(twistA);
    pos = vec3<f32>(twistC * pos.x - twistS * pos.y, twistS * pos.x + twistC * pos.y, pos.z);

    pos *= density;

    let v = voronoi_edges(pos, t);

    // lattice units, so the calibre keeps its proportion at either end of the slider
    let base_radius = clamp(0.012 / density, 0.008, 0.028);
    let pulse = sin(p.z * 5.0 - t * 10.0) * 0.5 + 0.5;
    // fibres thin to nothing right at the lens instead of slicing across it
    let radius = (base_radius + min(pulse * 0.012 * audio * u.zoom_params.w, 0.02)) * lens;

    // ── Idea 2: anastomosis knots. Hyphae fuse where edges meet, so the fibre
    // swells into a knot toward each junction.
    let knot = 1.0 - smoothstep(0.03, 0.34, v.y);
    let lattice = v.x - radius * (1.0 + 1.6 * knot * knot);
    let node_field = length(fract(pos + 0.5) - 0.5);
    let nodes = node_field - radius * 7.0 + (1.0 - lens) * 0.1;

    let d = smin(lattice / density, nodes / density, 0.2 / density);

    let soma = smoothstep(-0.03, 0.03, lattice - nodes);
    let seed = fract(dot(floor(pos + 0.5), vec3<f32>(0.1731, 0.4137, 0.2699)));
    return Lat(d, v.x, node_field, v.y, knot, v.z, soma, seed);
}

fn get_normal(p: vec3<f32>, audio: f32, lens: f32, eps: f32) -> vec3<f32> {
    let e = vec2<f32>(eps, 0.0);
    let n = vec3<f32>(
        map(p + e.xyy, audio, lens).d - map(p - e.xyy, audio, lens).d,
        map(p + e.yxy, audio, lens).d - map(p - e.yxy, audio, lens).d,
        map(p + e.yyx, audio, lens).d - map(p - e.yyx, audio, lens).d
    );
    return n * inverseSqrt(max(dot(n, n), 1e-12));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let resolution = u.config.zw;
    if (f32(id.x) >= resolution.x || f32(id.y) >= resolution.y) {
        return;
    }

    let fragCoord = vec2<f32>(f32(id.x) + 0.5, f32(id.y) + 0.5);
    // Generative present shows storage row 0 at the screen bottom, so +uv.y is
    // already screen-up: no flip (flipping mirrored the pointer and the light).
    let uv = (fragCoord - 0.5 * resolution) / resolution.y;

    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    let audioReact = u.zoom_params.w;
    let audio = (bass * 0.55 + mids * 0.35 + treble * 0.10) * audioReact;

    let time = u.config.x * u.zoom_params.y;
    // Nodes sit on the integer lattice of p*density, so a camera on x=y=0 flies
    // straight through their centres. Offset off every lattice line.
    let lat = max(u.zoom_params.x, 0.1);
    var ro = vec3<f32>(0.37 / lat, 0.29 / lat, -time * 2.0);
    var ta = vec3<f32>(0.0, 0.0, ro.z - 1.0);

    let mouse = (u.zoom_config.yz - 0.5) * 2.0;
    ro.x += mouse.x * 2.0;
    ro.y -= mouse.y * 2.0;

    let ww = normalize(ta - ro);
    let uu = normalize(cross(ww, vec3<f32>(0.0, 1.0, 0.0)));
    let vv = normalize(cross(uu, ww));
    let rd = normalize(uv.x * uu + uv.y * vv + 1.5 * ww);

    var dO = 0.0;
    var dS = 0.0;
    var accum = 0.0;
    var halo = 0.0;
    var volley = 0.0;
    // Idea (2026-12-07) volley clock: same constant-rate conduction clock as the runners
    let volleyClock = u.config.x * (0.45 + u.zoom_params.y * 0.9) + bass * 0.4;
    var p = ro;

    // Past about a dozen cells the lattice is sub-pixel grain; fog it out there.
    let maxDist = min(MAX_DIST, 7.0 / lat);
    var att = 1.0;
    var hitEps = 0.0;
    var lens = 0.0;
    for (var i = 0; i < MAX_STEPS; i++) {
        p = ro + rd * dO;
        lens = smoothstep(0.35, 1.5, dO * lat);
        let map_res = map(p, audio, lens);
        dS = map_res.d;
        att = exp(-dO * lat * 0.4);
        accum += smoothstep(0.12, 0.0, map_res.edge) * 0.025 * att * lens;
        // ── Idea (2026-12-07): volley field-potential haze. A compound action potential
        // sweeping along the bundle shows as a faint extracellular glow round the fibres:
        // proximity to a fibre × a broad volley front travelling down the flight axis.
        let vPh = fract(p.z * lat * 0.11 + volleyClock * 0.5);
        let vq = clamp(1.0 - (vPh - 0.5) * (vPh - 0.5) * 18.0, 0.0, 1.0);
        let vFront = vq * vq;   // polynomial bump: no transcendental per march step
        volley += smoothstep(0.25, 0.04, map_res.edge) * vFront * 0.012 * att * lens;
        // ── Idea (2026-10-25): synaptic bouton halo (§12.2F soft inverse-square).
        // map_res.node is the distance to the nearest node in lattice units;
        // integrate r0²/(z²+r0²) weighted by the step so the halo is step-size
        // independent.
        let nodeZ = map_res.node / lat;
        let boutonR = 0.2 / lat;
        halo += min(max(dS, 0.0), 0.5) * lat * att * lens
            * (boutonR * boutonR / (nodeZ * nodeZ + boutonR * boutonR));

        hitEps = max(0.0025 / lat, dO * 0.0016);
        if (dS < hitEps) {
            break;
        }
        if (dO > maxDist) {
            break;
        }
        // the edge bound is loose (about 0.7 of the true distance): relax it
        dO += max(dS * 1.15, hitEps * 0.7);
    }

    var col = vec3<f32>(0.0);
    var runner = 0.0;
    var synapse = 0.0;
    var flash = 0.0;
    let hit = dO < maxDist && dS < hitEps * 1.5; // step-exhausted rays are misses, not hits

    if (hit) {
        let n = get_normal(p, audio, lens, max(0.001, hitEps * 0.5));
        let light = normalize(vec3<f32>(1.0, 2.0, 1.0));
        let dif = max(dot(n, light), 0.0);
        let rim = pow(1.0 - clamp(abs(dot(n, rd)), 0.0, 1.0), 2.0);

        let sss_dist = 0.1 / lat;
        let sss_sample = map(p - n * sss_dist, audio, lens).d;
        let sss = smoothstep(-sss_dist, 0.0, sss_sample);

        let hitMap = map(p, audio, lens);
        let flow_speed = u.zoom_params.y;

        // Myelin sheath beads along each fibre, counted out from its junction;
        // the narrow gap that opens every internode is a node of Ranvier.
        let beadU = hitMap.axial * 9.0;
        let internode = floor(beadU);
        let seg = fract(beadU);
        // junction knots and node somas are bare: only the fibre runs are sheathed
        let nodeProx = 1.0 - smoothstep(0.0, 0.22, hitMap.node);
        let soma = hitMap.soma;
        let knotW = smoothstep(0.35, 0.85, hitMap.knot);
        let sheathed = (1.0 - knotW) * (1.0 - soma);
        let ranvier = (1.0 - smoothstep(0.1, 0.22, seg)) * smoothstep(0.0, 0.05, seg) * sheathed;
        let bead = 1.0 - ranvier;

        // ── Idea 1: saltatory conduction. The action potential does not slide:
        // it regenerates at one node of Ranvier and leaps the sheath to the next,
        // so a whole internode shares one phase.
        let clock = u.config.x * (0.45 + flow_speed * 0.9) + bass * 0.4;
        let apPhase = fract(internode * 0.21 - clock);
        // Bare knots join fibres whose internode counts disagree, so a knot beats
        // on a phase that is continuous in space (no seam where fibres meet).
        let knotPhase = fract(dot(p, vec3<f32>(0.23, 0.31, 0.27)) * lat - clock);
        let knotBeat = exp(-pow((knotPhase - 0.5) * 5.0, 2.0));
        // a soma fires as one body, each node on its own beat
        let somaBeat = exp(-pow((fract(hitMap.seed - clock) - 0.5) * 5.0, 2.0));
        runner = mix(mix(exp(-pow((apPhase - 0.5) * 8.0, 2.0)), knotBeat, knotW), somaBeat, hitMap.soma);
        flash = runner * ranvier;

        // Synapse flash at nodes when the runner arrives
        synapse = nodeProx * smoothstep(0.35, 0.72, runner);

        // Refractory tail: afterglow just behind the spike, dim gap further behind
        let behind = clamp(0.5 - apPhase, -0.5, 0.5);
        let fibreW = 1.0 - knotW;
        let tail = select(0.0, exp(-behind * 7.0) * smoothstep(0.0, 0.08, behind), behind > 0.0) * 0.55 * fibreW;
        let refractory = select(0.0, smoothstep(0.2, 0.32, behind) * (1.0 - smoothstep(0.38, 0.5, behind)), behind > 0.0) * fibreW;

        let pulse = sin(p.z * 5.0 - u.config.x * 10.0) * 0.5 + 0.5;
        let emit = pulse * audio * u.zoom_params.w * u.zoom_params.z;

        let base_col = vec3<f32>(0.1, 0.3, 0.8) * sss * (0.05 + 0.4 * dif * dif)
            + vec3<f32>(0.8, 0.9, 1.0) * pow(dif, 8.0) * 0.18
            + vec3<f32>(0.15, 0.45, 0.95) * rim * 0.38;
        // saturate: at full Audio Reactivity the raw term washed the frame cyan
        let glow_col = vec3<f32>(0.0, 1.0, 0.8) * emit * 0.5 / (1.0 + emit * 0.6);
        col = (base_col + glow_col) * mix(0.5, 1.12, bead) * (1.0 - refractory * 0.35);
        col += vec3<f32>(0.05, 0.7, 0.75) * tail * u.zoom_params.z * 0.2 * bead;
        col += vec3<f32>(0.2, 0.8, 0.45) * runner * bead * u.zoom_params.z * 0.09;
        col += vec3<f32>(0.55, 1.0, 0.75) * flash * u.zoom_params.z * 1.1;
        let facing = clamp(abs(dot(n, rd)), 0.0, 1.0);
        col += vec3<f32>(1.0, 0.95, 0.55) * synapse * (0.45 + treble) * (0.35 + 0.65 * facing);
        col += vec3<f32>(0.9, 0.62, 0.3) * nodeProx * u.zoom_params.z * 0.06;
        // soma: a warm nucleus seen through a violet membrane
        col = mix(col, col * 0.4
            + (vec3<f32>(1.0, 0.55, 0.28) * pow(facing, 3.0) * (0.22 + 0.4 * runner)
               + vec3<f32>(0.45, 0.2, 0.8) * rim * 0.5) * u.zoom_params.z * 0.6, soma);
        // Idea 2: each fused knot discharges warm on its beat.
        let core = hitMap.knot * hitMap.knot * hitMap.knot * hitMap.knot;
        // knots right in front of the lens burn lower so one never glares over the frame
        let warm = vec3<f32>(1.0, 0.42, 0.1) * u.zoom_params.z * (0.22 + 0.4 * dif + treble * 0.4)
            * mix(0.55, 1.0, smoothstep(0.7, 2.2, dO * lat));
        let discharge = core * smoothstep(0.3, 0.8, runner);
        col = mix(col, col * 0.15 + warm * 0.8, discharge * min(u.zoom_params.z, 1.0)) + warm * core * 0.06;

        col = mix(col, vec3<f32>(0.004, 0.01, 0.03), smoothstep(0.0, maxDist * 0.85, dO));
    }

    col += vec3<f32>(0.1, 0.4, 0.9) * accum * u.zoom_params.z * 0.5;
    col += vec3<f32>(1.0, 0.8, 0.45) * halo * u.zoom_params.z * 0.06 * (1.0 + bass * audioReact * 0.5);
    col += vec3<f32>(0.1, 0.75, 0.5) * volley * u.zoom_params.z * (0.6 + mids * audioReact * 0.4);

    var display = acesToneMap(col);
    // ── Idea (2026-12-07): looming spike afterglow (THE READ, §12.9I per-channel lag).
    // Flying forward, the lattice looms out of the vanishing point (screen centre): what is at
    // this pixel now sat nearer the centre last frame. Read C there and hold only its bright
    // emissive part (green flashes, amber knots, yellow synapses; blue fibres and foreign
    // colours are rejected), so each firing leaves a short streak outward along the flight.
    // Display space, gain < 1 per channel, max() never darkens; FlowSpeed 0 → no streak.
    let loom = clamp(u.zoom_params.y * 0.024, 0.0, 0.05);
    let ctr = resolution * 0.5;
    let srcPx = clamp(ctr + (fragCoord - ctr) * (1.0 - loom), vec2<f32>(0.0), resolution - 1.0);
    let prev = textureLoad(dataTextureC, vec2<i32>(srcPx), 0).rgb;
    let emissive = smoothstep(0.04, 0.16, max(prev.g, prev.r) - prev.b)
        * smoothstep(0.3, 0.55, max(prev.r, prev.g));
    display = max(display, prev * vec3<f32>(0.86, 0.9, 0.7) * emissive);
    let alpha = clamp(
        select(0.04, 0.55 * (1.0 - smoothstep(0.35 * maxDist, maxDist, dO)) + 0.1, hit)
            + (runner * 0.2 + flash * 0.3) + synapse * 0.4 + accum * 0.5,
        0.04,
        1.0
    );
    let depth = select(0.0, clamp(1.0 - dO / maxDist, 0.0, 1.0), hit);
    let coord = vec2<i32>(id.xy);
    let outColor = vec4<f32>(display, alpha);
    textureStore(writeTexture, coord, outColor);
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coord, outColor);
}
