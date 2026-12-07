# COMMON — opus/cload-sweep-3 (dataTextureC sweep, chunk 3 of 14: LIST.md rows 51–70, files 41–60 of 267)

Checkout: `/home/user/image_video_effects` (branch `opus/cload-sweep-3`, from origin/main acb0cb2). Shared by all forks: touch ONLY
your two files + their JSONs. Law: batch-42 template (agents/swarm-outputs/claude-2026-12-06-opus-batch-42/COMMON.md — this file
supersedes it where they differ) + `docs/SHADER_UPGRADE_BATCH.md` §0, §2, §3b, §8, §12.8, §12.9 I. Notes dir:
`agents/swarm-outputs/cload-sweep/chunk-3/` (gitignored; coordinator commits with `git add -f`).

THE TASK: every file here never reads the previous frame. Each gets:
 (a) THE READ: an exact `textureLoad(dataTextureC, coord, 0)` (coord clamped in-bounds; an advected/offset coord is allowed, still
     textureLoad) driving ONE NAMED, subject-native idea: afterglow / phosphor persistence of emissive parts, wake along the subject's
     own motion, cooling of hot material, light echo, per-channel lag, motion-masked history, neighbourhood-clamped history (§12.9 I).
     NEVER a generic full-frame `mix(cur, prev, k)` blur. Must NOT: smear a static frame (image effects: a still photo must stay
     sharp — gate history with a motion mask or restrict it to the effect's own moving/emissive layer), strobe, run away (bounded
     gain < 1, clamp; stable at T0=600 and under sustained loud audio 1,1,1), or fade in from black for longer than ~0.5 s when C is
     all zeros (first frame / slot switch / resize — C may hold ANOTHER effect for one frame: the read must converge in a few frames
     and never latch onto it; prefer max()/held-glow forms that cannot darken the current frame, or weight history by a
     validity test).
 (b) PACKING: read each header's `A packing:`. ACES display RGBA in A → C is DISPLAY colour: mix history in display space
     (after ACES), never feed C into HDR before ACES. If A holds raw state/fields, the C read reads THOSE fields (e.g. temporal
     smoothing of a stats field) — never reinterpret them as colour; never corrupt a field another pass reads. Keep HEAD's alpha
     and depth semantics.
 (c) 1–2 MORE subject-native ideas (C-read idea counts as one; max 3 new in total). KEEP VERBATIM everything in the header
     `Ideas:` line (do not re-tune/rename). Saved `params` byte-exact. JSON diff = one appended description sentence +
     `"temporal"` in `features` when the read is visible (+ `x-meta.upgrade.params` additive only if needed). Nothing else.
 (d) COST ≤ ~1.3x HEAD frame time (paired median, interleaved).
Header: append `, 2026-12-07` to `Upgraded:` (add the line if missing), append new idea names to `Ideas:`, update `A packing:`
if it says "C not read"/"C unused" (now it is read). `// ── Idea n: …` comment at each new idea (continue the file's numbering).

If the subject truly has NO meaningful native temporal idea (rare — think hard first: even a still-image filter has motion-masked
persistence of its own animated layer), STOP on that file, do not edit it, and report "excluded — no native read" with why.

## Forks (2 files each)
| fork | files | scratch dir |
|---|---|---|
| f1 | tesseract-fold, gen-neon-plasma-chrono-bloom | `<S>/c3f1/` |
| f2 | infinite-zoom, gen-acoustic-obsidian-resonator | `<S>/c3f2/` |
| f3 | hybrid-spectral-decomposed, gen-prismatic-quantum-glass-chrysalis-engine | `<S>/c3f3/` |
| f4 | neural-raymarcher, gen-raptor-mini-flow | `<S>/c3f4/` |
| f5 | chromatic-focus, gen-luminescent-singularity-loom | `<S>/c3f5/` |
| f6 | audio-voronoi-gabor, magnetic-chroma | `<S>/c3f6/` |
| f7 | audio-reactive-rgb-dispersion, voronoi-dynamics | `<S>/c3f7/` |
| f8 | spatio-temporal-3d-conv, hyperbolic-dreamweaver-julia | `<S>/c3f8/` |
| f9 | gen-bismuth-quantum-reef, audio-reactive-pyramid | `<S>/c3f9/` |
| f10 | particle_dreams_alpha, pixel-explode | `<S>/c3f10/` |

`<S>` = `/tmp/claude-0/s/348013241724/scratchpad`. HEAD copies (with `_*.wgsl` prelude next to them): `<S>/headsrc3/<file>.wgsl`
and an identical `<S>/headsrc3/copy-<file>.wgsl` for the HEAD-vs-HEAD timing control. JSONs: `shader_definitions/<category>/<id>.json`.

## FRAME GRAPH FIRST
Before editing, write in your BRIEFS: what A stores per texel, ACES or not, alpha meaning, depth meaning, and that no other shader
chains into/out of it (`grep -rn <id> shader_definitions src/renderer/multipassRegistry.ts`; the coordinator triaged these 20 at acb0cb2;
if you find one IS a pass of a chain, stop on it and report). C = previous frame's A in the same slot.

## Tools (SwiftShader; harness copies are gitignored, do not edit them — copy to `agents/mr_*_f<N>.mjs` if you must)
- Render: `node agents/mr_render.mjs <wgsl> <out.png> <size> <frames> <tEnd> <p1,p2,p3,p4> <mx,my,down> <bass,mid,treb>` (same switches
  as `scripts/shader-minirender.mjs`, documented in its header: `SRC=img` for image effects, `T0`, `MPATH`, `RIPPLES`, `SEEDC`,
  `NOFB`, `RAW=<file>`). Size must be a multiple of 16 (256/384 ok). Use the JSON DEFAULT params (ranges are not all 0..1).
- Frame N vs N-1 (temporal proof): frames 40 tEnd 4.0 vs frames 39 tEnd 3.9 give identical per-frame times; dump RAW of both and
  `python3 agents/mr_cdiff.py a.raw b.raw`. Also HEAD vs NEW at the same inputs. Zero-C start: render frames=1 and frames=2 (and
  `SEEDC=1,0,1,1` frames=3 for "C holds another effect": the magenta must be gone/near-gone by frame 3–4 and never latch).
- Timing: `node agents/mr_ab_sweep.mjs <size> <rounds> <framesPerRound> <params> <mouse> <audio> <HEAD> <HEADcopy> <NEW>` (`SRC=img`
  for image effects). Use 256 8 4 at least; report paired-median NEW/HEAD and the copy control. The box has 4 cores shared by 10
  forks: numbers are noisy; the coordinator re-times. Trim if clearly over 1.3x.
- Gates per file: `python3 scripts/wgsl_precommit_gate.py --files public/shaders/<id>.wgsl`;
  `node scripts/verify-naga-wasm.mjs --files public/shaders/<id>.wgsl`; `python3 scripts/audit_dead_sliders.py --files <id>`;
  `npm run -s audit:extrabuffer`. These rewrite `reports/*`: leave them, the coordinator handles reports.

## Lessons from chunk 1 (PR #1786) — read these
- The harness steps 0.1 s per frame by default; the app runs ~60 fps. Judge trail visibility and artefacts ALSO at a 60 fps step
  (e.g. 40 frames, tEnd 0.66): at 0.1 s steps afterglows look like hard shards / stepped copies that do not exist in the app, and
  some reads look stronger than they are.
- Measure the read ALONE: same NEW file with `NOFB=1` (C stays zero → the read adds nothing) vs normal, at the 60 fps step.
  Report that %. Under ~0.3 % at defaults is "weak": try once to make it visible natively; if it stays weak, say so honestly.
- Foreign C safety needs more than a magenta seed: also try a seed in YOUR read's own accepted colour range (e.g. a warm
  `SEEDC=0.8,0.4,0.1,1` for an ember gate). A same-hue foreign C latched at 46 % px for 20 frames in chunk 1. Cheap fixes that
  worked: a lead gate (drop history far brighter than this frame), an alpha validity test (only accept C.a values this shader
  writes), a ×k<1 decay with max().
- Whole-row/texel-step advection (`gy-2`) combs into interlace stripes; average two taps. Hard gate boxes give cut-out edges; feather.
- Cheap shaders: every extra texture fetch counts toward the 1.3x cap; time at 384² too.

## Lessons from chunk 2 (PR #1787) — read these too
- ALWAYS measure the NOFB-isolated read at BOTH steps: 60 fps (40 frames, tEnd 0.66) AND the harness's 10 fps (40 frames, tEnd 4.0).
  Reads that reproject for one 60 fps step, or hold ≥0.98/frame, smeared stars/strands into dashes and blocky tan smears at
  10 fps (phyllotaxis, neuro-lace) — slow devices run there. Keep holds ≤ ~0.95/frame (per-channel lag e.g. 0.95/0.91/0.84).
- If a brightness/same-surface gate compares C with the current frame, store the TRACE-FREE colour in A and add the trace to
  writeTexture only (A.rgb = clean display colour). Otherwise a wrong tap validates itself through its own glow.
- Cheap shaders (HEAD reads no textures): the first texture fetch alone can cost +0.15–0.2x under SwiftShader. Budget for it:
  keep the rest of the new work very light; gate the fetch to where the idea can show (`if (...) { textureLoad }`).
- A.a negative-key registry (pick a FREE band if you tag history in A.a; say which in NOTES): used (-1,0) [several], (-3,-2],
  (-5,-4], -7-E (E 0..~2), -12-E (E 0..2), positive alpha+2 (≥1.5). Free bands for chunk 3: f1 (-21,-20], f2 (-23,-22],
  f3 (-25,-24], f4 (-27,-26], f5 (-29,-28], f6 (-31,-30], f7 (-33,-32], f8 (-35,-34], f9 (-37,-36], f10 (-39,-38].

## Engine facts / failure checklist
Exactly as batch-42 COMMON "Engine facts" + "Failure checklist" + §3b (plasmaBuffer only [0]; extraBuffer [133..255] zeroed every
frame; ripples .w = 0; zoom_config = (time, mx, my, down); generative mode flips y (storage row 0 at screen bottom); present blit
adds pow(1/2.2) and ignores alpha; depth 0 = near; time*slider jumps). Defect fixes are RESCUES (prove on HEAD, list apart, say
if default picture moves). Do NOT fix the batch-42 "open calls" (in-shader double gamma, inverted depth, time*slider jumps,
frame-rate-dependent decay) unless the file cannot pass without it — list them as open calls instead. Note: any per-frame decay
you add is frame-rate dependent by construction; keep k moderate and say so.

## Per fork, in order
1. Read each file + JSON in full. Render HEAD (defaults; also exercised sliders/mouse/audio; T0=600). Checklist.
2. Write `agents/swarm-outputs/cload-sweep/chunk-3/BRIEFS-f<N>.md`: frame graph + Idea Card per file (§2 format) + §12.1 answers +
   formula admission (run `npm run -s upgrades:idea-usage`; no SATURATED rows unless justified; domain-native preferred) — BEFORE WGSL.
3. Implement. Each new idea visible at defaults (report % px it moves alone, by disabling it).
4. Header + JSON as above.
5. Verify: HEAD vs NEW renders (look at the PNGs, 3–4x crops), frame N vs N-1, zero-C / SEEDC start, T0=600 + audio 1,1,1 runaway
   check, NaN, slider sweep (each of 4 params min→max, % px moved, dead-slider gate), timing, gates.
6. Write `agents/swarm-outputs/cload-sweep/chunk-3/NOTES-f<N>.md`.

## Do NOT
Commit, push, stash, checkout, reset, or touch other files (src/**, storage_manager/**, wasm_renderer/**, .github/**, package.json,
lockfile, shared generated files: shader lists, search index, reports/, src/contracts/*, ledger). No new params/ids. No subagents.
`pkill` only with a `"[p]attern"` naming your own scratch files.

## Report back (≤ 25 lines)
Per file: C-read idea (+ coord form, packing space), other idea(s), rescues (with HEAD proof), A packing, diff-vs-HEAD px %, meanL
before→after, frame N vs N-1 behaviour, zero-C/SEEDC result, T0=600+loud result, timing ratio (+control), gates 4/4, open calls.
Or: "excluded — no native read: <why>".
