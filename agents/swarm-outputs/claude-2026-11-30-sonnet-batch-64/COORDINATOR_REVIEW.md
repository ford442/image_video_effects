# Coordinator review — sonnet/batch-64 (2026-11-30)

Five forks upgraded two files each. The coordinator reviewed HEAD-versus-new SwiftShader renders at the app's gamma
(t=4, t=17, and held pointer with loud audio at t=9; 384x224, 40 frames), flipped for generative-present files.
**No real GPU and no in-app run.** PASS means the checklist holds and no artefact was seen in those renders.

## Per file

| File | Review rounds | Cost vs HEAD | Verdict |
|---|---|---|---|
| gen-relay-psychedelia | 2 | **~1.33x** | PASS, cost slightly over the ~1.3x cap (open call) |
| iridescent-oil-slick | 2 | ~1.0x | PASS |
| gen-cosmic-web-filament | 2 | ~1.05x | PASS |
| volumetric-cloud-nebula | 2 | ~1.03x | PASS |
| gen-luminescent-silica-diatom-swarm | 2 | ~1.0–1.1x | PASS |
| gen-celestial-quantum-glass-dragonfly | 1 | ~0.95x | PASS |
| ferrofluid-spikes | 1 | ~1.1x | PASS |
| liquid-warp | 1 | ~1.0x (HEAD side runs on a diverged state) | PASS, look needs the owner's eye |
| liquid_crystal_birefringence | 1 | ~1.1–1.2x | PASS |
| gen-topological-phase-weave | 2 | ~1.27x | PASS |

Cost: coordinator re-timing, 256, HEAD / new / HEAD-copy interleaved on one device. Relay is the median of nine rounds of
min ratios (range 1.21–1.48; p25 median also 1.33; HEAD-copy control about 1.0). Phase weave is three rounds. The other
eight are one 20-cycle spot round each (ranges also take in the forks' multi-round figures). No real-GPU timing.

## Sent back and fixed

These passed the numeric gates but looked wrong in the renders.

| File | First-round problem | Outcome |
|---|---|---|
| iridescent-oil-slick | dewetted windows read as black stickers and worm shapes; wave trains made a dot lattice | round holes into dim water |
| gen-relay-psychedelia | beads were jagged confetti | rebuilt on a screen-space lattice, round |
| gen-luminescent-silica-diatom-swarm | centre seam reported fixed but still visible | re-diagnosed; camera change reverted; marcher misses shaded |
| gen-cosmic-web-filament | voids not dark; speckle in the held vortex | tighter ridge/wall ranges; footprint fade |
| volumetric-cloud-nebula | comb stripes at the edges; dotted star copies | offset eased at edges; stars left out of history |
| gen-topological-phase-weave | melt droplets looked pasted on, with white halos | small periphery droplets with a life cycle |

## §9 checklist (all ten)

- [x] Idea Cards written before the WGSL (`BRIEFS.md`). liquid-warp swapped one idea during implementation, and several
      ideas were reworked after review; amendments are in the briefs and notes.
- [x] Every new idea has a pointable `Idea n` comment.
- [x] KEEP VERBATIM holds: modes, kernel family and param roles. Some existing constants were retuned as part of rescues
      and are recorded in the notes (notably liquid-warp forcing, velocity clamp, display gains and the Idea 1 thread
      gate; nebula density floor and gain; cosmic-web ridge and wall ranges).
- [x] Diff is ideas plus proven rescues, not header/ACES boilerplate (10 WGSL files, +1100 / -322).
- [x] No overlay shared between files.
- [x] A packing documented and matches how C is read (see the table in `NOTES.md`).
- [x] Saved `params` identical to HEAD for all ten (parsed JSON compared).
- [x] No spring added. One native spring (dragonfly) moved to C alpha because extraBuffer is zeroed every frame; two dead
      ones removed (ferrofluid, liquid crystal), with their false feature tags.
- [x] No added extraBuffer write, `fwidth` or `dpdx`.

## §12.7 formula rows (limit two files per row)

| §12.2 row | Files | Count |
|---|---|---|
| F Fresnel / HG / Beer–Lambert | volumetric-cloud-nebula, gen-celestial-quantum-glass-dragonfly | 2 |
| F soft inverse-square | gen-cosmic-web-filament, volumetric-cloud-nebula | 2 |
| none (domain-native) | the other seven | — |

## Gates (final tree, uncommitted)

- `verify:shaders:fix`: 11/11 pass
- naga-wasm on the ten files: 10/10; extraBuffer audit: pass; dead sliders on the ten: 0 new
- `npm run gen`, `npm run build`: pass
- `verify:toolchain-foundation`: 13/13 (24 expired thumbnail deferrals warned, owned by the scheduled job)
- `test:ci`: 233 files, 2125 passed, 1 skipped
- Ledger recorded for exactly the ten ids; regenerated `reports/*` other than the ledger restored
- `verify:clean-tree`: not run (needs a commit)

## Open calls for the owner

**Default look changes loudly**
- volumetric-cloud-nebula: HEAD was pure white; now muted clouds with dark lanes. Alpha now follows coverage, which
  changes slot chaining.
- liquid-warp: HEAD's velocity diverged to NaN and a black frame; the picture is different after the first second.
- gen-cosmic-web-filament: HEAD's strand density was zero everywhere (inverted void mask); now bright strands and nodes.
- liquid_crystal_birefringence: grey wash gone, the photo shows again (mean luma .54 to .35).
- iridescent-oil-slick: the magenta/yellow cast from the transposed hue matrix is gone, so it reads paler, with windows.
  Loud bass closes most windows. Window cores and rims ignore Film Scale and Turbulence.

**Look judgement**
- liquid-warp: the surface gloss reads like cling film, and half strength looks much the same.
- gen-relay-psychedelia: cost ~1.33x. Beads are small (3–5 px at 384 wide), regular, and swell rather than drift.
- gen-luminescent-silica-diatom-swarm: the seam fix turns the deep blue distance into a paler haze; a dark channel
  remains at density .25; fission bands are loud and add an amber accent.
- gen-cosmic-web-filament: the held vortex is a soft glowing disc with little structure.
- gen-topological-phase-weave: droplets can read as dark bubbles.
- liquid_crystal_birefringence: the Cano disclination line reads as a bold dark S-shaped cord at defaults (t=17);
  electroconvection rolls look like worm texture at high voltage.
- iridescent-oil-slick: the dewetted windows can read as flat grey blobs.
- gen-celestial-quantum-glass-dragonfly: the Fresnel membrane is subtle.

**Left as at HEAD**
- ferrofluid-spikes: output is premultiplied, so about half as bright; spikes write depth as far; they flatten at high
  resolution.
- Dragonfly: centre-pointer vortex inflates the head; abdomen taper looks inverted. Its spring restarts if another slot
  overwrites C (multi-slot untested).
- Diatom: depth is written near = 1, opposite the app convention.
- gen-cosmic-web-filament: the void SDF mask stays effectively inert.
- Relay and cosmic web feed some display colour back before ACES.

## Not done

- Real-GPU and in-app visual QA.
- Thumbnail refresh (`npm run thumbs:generate -- --stale`).
- Commit, push and pull request (not requested).
