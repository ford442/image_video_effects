# Coordinator review — opus/cload-sweep-10 (LIST rows 197–216, files 181–200 of 267)

HEAD is origin/main 51cabea (main has not moved since the branch was cut, so there was nothing to merge). Triage: none of the 20 reads C (literal or helper), none is in multipassRegistry or a nextShader chain.

**Method.** Same as chunks 2–9: every file rendered at HEAD and NEW (SwiftShader, 256²) at the saved defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 — frames 40 vs 39 at a 0.1 s step; frame 1 with zero C; a magenta foreign seed at frame 3; T0 = 600 with loud audio and mouse down (no NaN in any of the 40 renders). Eight files showed a seeded frame 3 above zero-C frame 1; NEW frame 3 with vs without the seed is 0.0% in all eight. Files static frame-to-frame on HEAD (poly-art, mouse-chromatic-explosion, pixel-focus, parallax-glow-compositor) stay 0.0% on NEW. Pointer-, click-, beat- and moving-source reads were measured by the forks with harness copies (NOFB isolation at 60 and 10 fps steps); see NOTES-f1…f10.

**Timing.** All 20 re-timed on a quiet box after the forks finished: interleaved, 10 rounds × 4 frames, paired median vs HEAD, byte-identical HEAD-copy control. The three highest (kaleido-scope, pixel-focus, mouse-chromatic-explosion) were re-timed with 16 rounds; those values are shown. mouse-chromatic-explosion sits at the budget (1.30 / 1.32): HEAD is a very cheap pass, so one extra texel load is ~25% of it; the fork already trimmed it from 1.4–1.5 and there is nothing left to cut without dropping the read. Accepted at budget, flagged.

| file | 256² | 384² |
|---|---|---|
| foil-impression | 1.08 (ctl 1.00) | 1.02 (ctl 0.99) |
| engraving-stipple-blue-noise | 1.22 (ctl 0.99) | 1.24 (ctl 1.00) |
| chromatic-shockwave | 1.24 (ctl 0.98) | 1.26 (ctl 1.10) |
| chroma-lens | 1.14 (ctl 1.01) | 1.14 (ctl 1.03) |
| neon-topology | 1.12 (ctl 1.02) | 1.17 (ctl 0.96) |
| quantum-tunnel-interactive | 1.13 (ctl 0.99) | 1.16 (ctl 1.00) |
| poly-art | 1.17 (ctl 1.00) | 1.11 (ctl 0.99) |
| mouse-chromatic-explosion | 1.32 (ctl 1.04) | 1.30 (ctl 0.96) |
| kaleido-scope | 1.24 (ctl 1.02) | 1.24 (ctl 1.03) |
| cursor-aura | 1.16 (ctl 0.98) | 1.19 (ctl 1.03) |
| virtual-lens | 1.04 (ctl 1.05) | 1.05 (ctl 1.00) |
| signal-modulation | 1.19 (ctl 1.06) | 1.12 (ctl 1.03) |
| kimi_spotlight | 1.16 (ctl 0.99) | 1.12 (ctl 1.04) |
| iso-hills | 1.18 (ctl 1.01) | 1.18 (ctl 1.04) |
| gen-liquid-metal-chrono-flora | 1.08 (ctl 1.03) | 1.11 (ctl 1.03) |
| pixel-focus | 1.18 (ctl 1.01) | 1.17 (ctl 0.97) |
| parallax-glow-compositor | 1.12 (ctl 1.03) | 1.22 (ctl 1.10) |
| kintsugi-repair | 1.09 (ctl 0.99) | 1.11 (ctl 1.02) |
| focal-pixelate | 1.08 (ctl 1.01) | 1.05 (ctl 1.00) |
| black-hole | 1.11 (ctl 0.99) | 1.06 (ctl 0.95) |

## Verdicts

| # | file | C-read idea | other idea | rescue / fork fix | verdict |
|---|---|---|---|---|---|
| 197 | foil-impression | die impression memory: held die press (τ 0.45 s) feeds relief / reveal / highlight as state | foil pinholing | none | PASS. Pointer-driven; pinholes 0.3% px |
| 198 | engraving-stipple-blue-noise | plate-tone retention: held ink (τ 0.3 s), wiped-plate warm grey after ACES, only where no ink now | platemark bevel | fork: bevel 2.5% → 1.2% inset (18.6% px) | PASS. Faint tone on a still photo (HEAD dots drift every frame; meanAbs 0.006); bevel 4.3% px |
| 199 | chromatic-shockwave | post-shock heated wake: held crest compression (τ 0.18 s), warm deficit | knife-edge schlieren | none | PASS. Wake on each moving ring; Speed 0 = no wake |
| 200 | chroma-lens | burning-glass ember: held focal-spot heat (τ 0.25 s), ember deficit | dust on the glass | none | PASS. Pointer-driven |
| 201 | neon-topology | vector-scope contour persistence: held contour emission (τ 0.18 s) | tide line (bass sea level) | none | PASS. Pointer-driven |
| 202 | quantum-tunnel-interactive | tunnel-mouth afterglow: held mouth + click-ring glow (τ 0.18 s) | approach Doppler tint | none | PASS. Doppler sub-4/255 at default Pulse Speed |
| 203 | poly-art | re-cut facet glint: held glint + cell id; re-cut facets flash (τ 0.15 s), pointer-weighted | facet tumble (driven by held state) | fork: pointer weight added (fisheye re-cut flooded 60–80%) | PASS. Pointer-driven; still pointer = HEAD |
| 204 | mouse-chromatic-explosion | spectral comet trail: held prism light + wavelength (τ 0.25 s), deficit in its own wavelength | second-order spectrum ring | fork: branchless spectrum, gated maths, reused depth fetch (1.4–1.5 → 1.3) | PASS at budget (1.30–1.32, ctl 0.96–1.04). Ring 7.9% px |
| 205 | kaleido-scope | mirror-edge glint wake: held seam glint (τ 0.15 s), warm white | dust specks in the object cell | fork: speck hash 3 sin → 1 | PASS. Specks 0.3% px |
| 206 | cursor-aura | aura wake: held mask·glow (τ 0.25 s), comet behind the pointer | outer halo ring | none | PASS. Ring 8.5% px |
| 207 | virtual-lens | hand-held loupe drag: lens centre at texel (0,0), τ 0.1 s | focus hunting (focal depth τ 0.3 s) | none | PASS. Pointer-driven; still pointer = HEAD |
| 208 | signal-modulation | phosphor persistence: held trace (τ 0.15 s), green deficit | beam writing-rate intensity | none | PASS. Read carries 3.4% px at defaults (carrier scrolls) |
| 209 | kimi_spotlight | retinal persistence of the swept beam: held coverage (τ 0.3 s) as extra reveal | Purkinje shift in the dark surround | **RESCUE** (see below) | PASS after rescue. Purkinje 36.7% px, meanAbs 0.007 |
| 210 | iso-hills | snowpack hysteresis: held snow cover (τ 1.5 s) | draining floodwater (A.g, τ 0.8 s) | none | PASS. Snow read weak without bass (0.8% px) |
| 211 | gen-liquid-metal-chrono-flora | chrono-crease afterglow | drifting pollen | none | PASS |
| 212 | pixel-focus | re-binning lag: re-binned cells fade from the held focus | screen-door cell gaps | none | PASS. Pointer-driven; default cells ~1 px so defaults = HEAD |
| 213 | parallax-glow-compositor | bloom afterglow: held display-space glow (τ 0.2 s), never fed back | radial zoom-streak bloom (no new fetches) | fork: aperture ghosts dropped (flare-ghosts SATURATED) | PASS. Needs moving content / bass release; streak 0.5% px |
| 214 | kintsugi-repair | cooling molten-gold runner trail (τ 0.12 s), seam-masked | shard settle lag (τ 0.25 s) | none | PASS |
| 215 | focal-pixelate | autofocus servo lag: held focus disc | focus hunt narrowing | none | PASS. Pointer-driven; defaults = HEAD |
| 216 | black-hole | frozen-star afterimage | relativistic Doppler beaming | **coordinator fix** (see below) | PASS after fix. Beaming 25.9% px, meanL 0.440→0.437 |

**One rescue changes behaviour while the pointer moves: kimi_spotlight.** HEAD kept its beam spring in `extraBuffer[133..138]`, which the engine zeroes every frame, while thread (0,0) rewrote it mid-dispatch; two identical HEAD runs with a moving pointer differ on 28.0% px (torn vertical bands), and with a still off-centre pointer the spot never reaches the cursor. The spring position and velocity now live in C texels (0,0)/(1,0) and every thread integrates the same state: NEW runs are bit-identical and the spot sits on the cursor (HEAD vs NEW 83.7% px at pointer 0.25,0.3; 0% change with the pointer at the centre). Other files keep dead but deterministic extraBuffer spring state; listed as open calls.

**One coordinator fix: black-hole Doppler beaming.** The coordinator rewrote the fork's beaming term as `beam = (1+d)³/1.06`, d = 0.2·cos(angle) (the angle-average of (1+a·cos)³ is 1+1.5a² = 1.06), tinted (1−0.5d, 1, 1+d), so beaming redistributes brightness around the disc instead of adding it. Net brightness holds (meanL 0.440→0.437).

## Open calls (listed, not fixed)
- Dead (deterministic) extraBuffer[133..] spring state: quantum-tunnel-interactive, chromatic-shockwave, signal-modulation.
- Pointer-, press- or beat-only reads (0% with a still pointer at defaults): foil-impression, chroma-lens, neon-topology, quantum-tunnel-interactive (click-ring trail untestable in the harness), poly-art, mouse-chromatic-explosion (weak at a 10 fps step on a slow drag), cursor-aura, virtual-lens, pixel-focus, focal-pixelate, kimi_spotlight; iso-hills snow is weak without bass and the floodwater needs a pressed drag; parallax-glow-compositor needs moving content or a bass release.
- Broad gentle changes and other ideas above 3% px >4/255 at defaults: kimi_spotlight Purkinje shift 36.7% (meanAbs 0.007), black-hole beaming 25.9%, cursor-aura halo ring 8.5%, mouse-chromatic-explosion second-order ring 7.9%, engraving-stipple-blue-noise platemark bevel 4.3% (replaces the border strip with paper) and faint plate tone on a still photo (~10% px, meanAbs 0.006, because HEAD's dots drift every frame), signal-modulation read 3.4%.
- kintsugi-repair: own-format stale state lines up with the clock about once in 16 re-entries; accepted, fades within ~0.3 s.
- pixel-focus alpha now follows the held focus (re-binned cells keep the pool alpha while they fade); gen-liquid-metal-chrono-flora keeps HEAD's alpha 0.04 background and depth = t/20.
- neon-topology applies ACES twice on HEAD (double tone map). chromatic-shockwave: `time*speed` phase jumps when the Speed slider moves. mouse-chromatic-explosion: whole-frame breathing pulse on HEAD. poly-art: the fisheye rescales the whole grid within radius 0.5. iso-hills: ripple carve scales with smoothness (default 0), so it is inert at defaults.
- Fork timings were taken at load 3–22; superseded by the table above.
