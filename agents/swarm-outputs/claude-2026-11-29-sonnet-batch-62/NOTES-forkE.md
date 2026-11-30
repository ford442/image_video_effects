# NOTES — fork E (gen-acoustic-obsidian-resonator, gen-phyllotaxis-galaxy-spiral)

SwiftShader only. No real-GPU visual QA. Scratch: `<S>/e/`. Briefs: `BRIEFS-forkE.md`.
"px" = % pixels differing > 2/255. Both shaders are stateless; one frame per time. Measurements are in the block at the end.

## gen-acoustic-obsidian-resonator
Kept verbatim: box-minus-octahedron SDF, domain repetition + rotation, camera dolly, step-count shading and gold emissive,
tetrahedron normal / curvature taps, soft-box reflection, ideas 1-2 (conchoidal scars, schiller + edge wear), pull formula,
four param roles, ACES, depth, saved params. A packing: ACES display RGBA, C unread (unchanged).
Added
- Idea 3, molten golden core (§12.2F blackbody): a Planckian bead at every cell centre, found analytically per z slab (4
  slabs ahead, no extra map() calls), occluded by the march hit distance, spilling onto the inner cavity walls. Bass swells
  and heats it. The catalog description already promised "molten golden cores" and none was drawn.
- Idea 4, Chladni resonance figures (domain-native): square-plate nodal lines on the flat monolith faces, mode pair climbs
  with time and mids, treble brightens the dust, lines widen with distance instead of aliasing.
- Coverage alpha is raised where a core shows (max with HEAD alpha).
Rescue
- R1: held-pointer pull was mirrored vertically in Generative present. Proof on HEAD: pointer displayed (.8,.15), shock 10,
  changed pixels centred at displayed (.69,.71). Now y = 1 - mouse.y. Idle picture unaffected by this item.
JSON: description sentence. `params`, features, x-meta untouched.
Open (not fixed)
- HEAD boxes are taller than the repetition cell (4 > spacing/2 = 3.75): 4-10 % of rays end inside geometry (flat cut faces),
  0.6-7.6 % miss. Fixing it changes the whole picture.
- The soft-box "sky" lights from below in Generative present.
- Shockwave Force only does anything while the pointer is held (same as HEAD).
- Cores are only drawn within 4 cell layers ahead (about 30 units at default spacing, 10 at the minimum).
- Cost is near the cap and was measured on a box at load 20-42 (see below). Re-time on a quiet machine.

## gen-phyllotaxis-galaxy-spiral
Kept verbatim: 350-floret loop (formula moved into `floretPos`, same maths), shear, density wave, colours, bracts, rim,
Sersic bulge / disk, dust lane, parastichy sheen shape, shock rings, four param roles, twinkle / hover glow, tint, ACES,
base alpha terms, depth, saved params. A packing: ACES display RGBA, C unread (unchanged).
Added
- Idea 7, golden-angle globular-cluster halo (§12.2E golden-angle layout): 34 old clusters on a Fibonacci sphere at the
  disk's inclination, turning with Disk Rotation, far side dimmed behind the disk, near / far parallax under a held pointer.
- Idea 8, supernova light echo (§12.2F Airy disc): two staggered 7 s cycles pick a floret; flash with Airy rings and four
  camera-fixed spikes, then an expanding ring that only returns light where the lanes and arm crests are, blue to amber.
- Alpha adds echo and halo coverage.
Rescues (R1 and R2 change the default picture)
- R1 atan2 seam: HEAD parastichy ran 2.618 / 4.236 turns per turn and HII cells 9 per radian: hard horizontal break on HEAD
  (debug render of the parastichy term). Now 3 and 5 arms, 56 knot cells; no break in the same render.
- R2: HII knot cells reached the frame corners as dashed red rings outside the galaxy. Faded past 1.15-1.8 disk radii.
- R3: click shock fronts were mirrored vertically (click displayed y .15 changed pixels centred at y .65; now y .36, pulled
  toward the galaxy because the ring only shows on content).
- R4: held-pointer pan rotated with time and was vertically inconsistent (pointer right: galaxy centroid (.24,.45) at t=2,
  (.55,.24) at t=22). Now applied in screen space before rotation: (.23,.49) and (.24,.50). Both axes move the galaxy
  opposite to the pointer, HEAD's horizontal sense at t = 0.
JSON: description sentence. `params`, features, x-meta untouched.
Open (not fixed)
- The "chromatic aberration" term is a constant warm tint (exp of about 0).
- Globular clusters and supernova flashes are new bright points around a mostly black frame; their size is a taste call.

## Measurements
Defaults: obsidian .5,2,1,1.5; phyllotaxis .5,.5,.3,.5; mouse (.5,.5) up; audio .3/.2/.1; 384x224.

gen-acoustic-obsidian-resonator
- HEAD -> new: t=4 95.1 % px, meanL .343 -> .365; t=17 65.6 %, .337 -> .369; t=30 72.6 %, .277 -> .305.
- Idea 3 alone 80.1 % (t=4, mostly cavity-wall spill) / 6.3 % (t=17). Idea 4 alone 15.2 % / 59.9 %.
- Held pointer, displayed (.8,.15), shock 10: 27.1 % px, centroid (.72,.39); HEAD centroid (.69,.71).
- Sliders min -> max, t=6, HEAD in brackets: Rotation 97.6 (96.6), Fracture 89.0 (88.2), Spacing 100 (98.5), Shockwave held 38.1
  (34.9). (Measured before the last dust-brightness tweak.)
- NaN 0, no validation errors: all-min, all-max (t=300), loud (meanL HEAD .429 -> .458), defaults at t=300. Spacing 5 is near
  black on HEAD too (meanL .008).
- Cost, mr_ab 192², 150 cycles, final code (before a constant-only colour tweak): p25 1.23x, paired median 1.17x; HEAD-copy
  control .86 / .97. Earlier runs of the trimmed loop: p25 1.23-1.48, paired 1.13-1.30. First version was about 1.9x.

gen-phyllotaxis-galaxy-spiral
- HEAD -> new: t=4 15.7 % px, meanL .036 -> .041; t=17 18.1 %, .039 -> .045; t=30 16.8 %, .037 -> .042 (frame is mostly black).
- Idea 7 alone 6.0 % / 6.3 % (t=4 / 17). Idea 8 alone 2.6 % / 2.5 %.
- Sliders min -> max, HEAD in brackets: Star Spread 21.1 (15.3), Star Size 17.5 (12.0), Disk Rotation 31.4 (32.8), Wave Density
  31.1 (32.9).
- NaN 0, no validation errors across all probes including all-min and all-max with held pointer.
- Cost, two runs (256² and 192²): paired median .77 and .92, p25 .81 and .82; HEAD-copy control 1.02 and .93. Not above HEAD;
  the apparent speed-up was not investigated.

Gates (both files): wgsl_precommit_gate 2/2, naga-wasm 2/2, dead sliders 2/2 pass, extrabuffer audit pass.
