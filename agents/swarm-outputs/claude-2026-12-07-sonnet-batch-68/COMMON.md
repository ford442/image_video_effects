# sonnet/batch-68 — COMMON (read before editing; the law is docs/SHADER_UPGRADE_BATCH.md)

Worktree: `/dev/shm/iv-sonnet-batch-68` (tmpfs; branch `sonnet/batch-68` from origin/main acb0cb29).
`/root/image_video_effects` is the main checkout and MUST stay clean: never edit there, always use the
absolute worktree path. `/` is 100 % full: write every render / scratch file under `/dev/shm/r68/<id>/`,
never under `/tmp`, the repo or the home directory. Do not run npm install, a build, `npm run gen`,
`upgrades:record`, git add / commit / stash. The coordinator does all of that.

User request (2026-12-07): "another batch of shaders for upgrade: plasma: interactive-pixel-wind-structure,
quantized-ripples, gen-harmonic-ferrofluid-kinetics, chronos-brush-explosion, cursor-aura-explosion,
perspective-tilt, impasto-swirl, chroma-threads-gabor; rd-on-video-pass2, which still writes somewhere other
than dataTextureA, so it should check the pass graph first."

## rd-on-video-pass2 (verified by the coordinator, NO CHANGE)
Already has plasma (bass, treble) since sonnet/batch-67 (#1784, merged). Pass graph from
`src/renderer/webgpu/framePlan.ts` + `slotDispatch.ts`: a Tier B `nextShader` chain is ONE slot; every step
is a compute op over the same textures with no copy between steps; the slot's writesDataA / writesDataB are
the OR over the steps; the feedback copy runs once after the chain, B -> C first then A -> C, so A wins.
Pass 1 writes A, pass 2 writes B + writeTexture, pass 3 writes writeTexture last. So pass 2's B write is
overwritten in C by pass 1's A and its writeTexture by pass 3: it is dead in the app. An A write in pass 2
would overwrite pass 1's chemistry (last writer wins, pass 2 runs after pass 1). Left exactly as it is.

## The seven/eight edits
Every one of the eight has 0 `plasmaBuffer[` reads at HEAD (headline need = audio), and every one was already
upgraded on 2026-12-06 (or earlier): the ideas in its `Ideas:` line are KEEP VERBATIM, the A packing is
whatever the header says. Precedent (sonnet/batch-67): the named fix + 2 NEW native ideas per file.
Plumbing is the floor, not the upgrade (SHADER_UPGRADE_BATCH.md §0, §3).

### Audio rules (this is where a batch turns into a generic overlay; do not let it)
- `plasmaBuffer[0].x/.y/.z` = bass / mid / treble, clamp 0..1. Nothing else is audio (`config.y`, `zoom_config.x` are not).
- Each file's audio role must be written in the card in THAT effect's own nouns (what does bass / mid / treble
  do to a wind field, a ripple tank, a brush freeze, an aura, a Gabor thread ...). Not "intensity * (1 + bass)".
  No two files in the batch get the same audio mapping. §12.9K rows are candidates; at most two files may name the same row.
- Silence invariant: with audio (0,0,0) the picture must be the HEAD picture plus your two new ideas only.
  Audio adds to it; it never changes the default look. Report % of pixels that move between audio 0,0,0 and 0.8,0.6,0.6.
- Never `time * (rate + audio)` or `time * slider`: keep `time * rate + k * audio` (bounded offset).
- No state in `extraBuffer` (the engine zeroes all 256 floats every frame). State only in A -> C, only in free channels.
- A full-frame luma swing above ~3 Hz from audio is a photosensitivity problem: bound it, smooth it, scale it down.
- Add `"audio-reactive"` to the JSON `features` and the header `Features:` only because audio really modulates something.

### Ideas rules
- 2 new native ideas per file (a third only if it is free). Domain-native from the effect's own subject is preferred;
  §12 rows are the fallback. SATURATED (30+ files, do not pick): cauchy, beer-lambert, flare-ghosts, fresnel,
  ripple-front, inverse-square, spring, sdf-curvature, domain-twist, step-ao, thin-film, orbit-trap.
- Do not re-tune, rename or replace an idea already in the header. A broken earlier idea is a rescue (§3b), listed apart.
- Saved `params` byte-exact (ids, names, defaults, min / max / step, mapping). All four sliders must stay live.
- No pasted bindings (CI fails); `#include "_prelude.wgsl"` only. A packing stays truthful; do not ACES stored state.
- Header: append `, 2026-12-07` to `Upgraded:` and extend (never rewrite) the `Ideas:` line and the `A packing:` line if it changed.
- Twins are different on purpose (two files in one fork): different ideas, different audio roles.
- The pointer parks at (-1,-1) when it leaves the canvas: treat off-canvas as "no pointer". Held = `zoom_config.w > 0.5`;
  pointer = `zoom_config.yz` (image-input files: no flip; `gen-*` files: acts at `1 - mouse.y`).

## Proof you owe per shader (the contract §3b, not optional)
1. HEAD render BEFORE editing; write down what you see (not what the header claims) + run the §3b defect checklist.
   `node scripts/shader-minirender.mjs public/shaders/<id>.wgsl /dev/shm/r68/<id>/head.png 384 40 4.0 <JSON defaults p1,p2,p3,p4> 0.5,0.5,0 0 0 0`
   (`SRC=img` for image effects; `MPATH='[[x,y,1],[x,y,1]]'` to drive the pointer; `T0=600` for drift; run **300+ frames** on any file that reads C as colour, a 40-frame render hides compounding).
2. Idea Card + mechanism interrogation (§12.1) in `BRIEFS-<fork>.md` BEFORE any WGSL edit.
3. Edit, then the same render with the same inputs; open both PNGs and LOOK; numbers only say where to look.
4. Sweep each of the four sliders min -> max, report % of pixels that move (a slider < 1 % is dead/lying).
5. Audio sweep: (0,0,0) vs (0.8,0.6,0.6) and bass-only / mid-only / treble-only so each band is shown to do its own thing.
6. Cost: frame time HEAD vs edit by the interleaved-min method in memory (project_swiftshader_shader_cost_timing); cap 1.3x, say so if over.
7. Gates per file: `python3 scripts/wgsl_precommit_gate.py --files public/shaders/<id>.wgsl`, `npm run audit:extrabuffer`,
   `npm run audit:dead-sliders -- --files <id>`. Naga clean. JSON still parses; `x-meta.upgrade.params` aligned additively.

## Deliverables of a fork
- `BRIEFS-<fork>.md` (cards + interrogation, written first), `NOTES-<fork>.md` (per shader: kept verbatim, A packing,
  where each idea is in the diff, numbers above, open calls) in this directory.
- Your edited `public/shaders/<id>.wgsl` and `shader_definitions/**/<id>.json` ONLY (no other file).
- Final message to the coordinator, under 350 words: per shader, ideas + audio role in one line each, the key numbers
  (px moved by audio; px moved vs HEAD at defaults; meanL/stdL; nan; frame-time ratio), gate result, open calls and anything you dropped and why.
