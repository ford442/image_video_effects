# COMMON — opus/cload-sweep-14 (dataTextureC sweep, chunk 14 of 14: LIST.md rows 278–285 — 7 files)

Checkout: `/home/user/image_video_effects` (branch `opus/cload-sweep-14`, from origin/main 51cabea). Shared by all forks: touch ONLY
your two files + their JSONs. Law: batch-42 template (agents/swarm-outputs/claude-2026-12-06-opus-batch-42/COMMON.md — this file
supersedes it where they differ) + `docs/SHADER_UPGRADE_BATCH.md` §0, §2, §3b, §8, §12.8, §12.9 I. Notes dir:
`agents/swarm-outputs/cload-sweep/chunk-14/` (gitignored; coordinator commits with `git add -f`).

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

## Forks (2 files each; ONE A.a band per file if you tag history in A.a)
| fork | files | bands | scratch dir |
|---|---|---|---|
| f1 | chromatographic-separation, neon-flashlight | (-245,-244] / (-246,-245] | `<S>/c14f1/` |
| f2 | pp-tone-map, rainbow-vector-field | (-247,-246] / (-248,-247] | `<S>/c14f2/` |
| f3 | color-blindness, light-leaks | (-249,-248] / (-250,-249] | `<S>/c14f3/` |
| f4 | venetian-blinds | (-251,-250] | `<S>/c14f4/` |

`<S>` = `/tmp/claude-0/s/348013241724/scratchpad`. HEAD copies (with `_*.wgsl` prelude next to them): `<S>/headsrc14/<file>.wgsl`
and an identical `<S>/headsrc14/copy-<file>.wgsl` for the HEAD-vs-HEAD timing control. JSONs: `shader_definitions/<category>/<id>.json`.
Defaults + JSON paths: `<S>/chunk14-defs.txt` (id, params, img/gen, json).

## FRAME GRAPH FIRST
Before editing, write in your BRIEFS: what A stores per texel, ACES or not, alpha meaning, depth meaning, and that no other shader
chains into/out of it (`grep -rn <id> shader_definitions src/renderer/multipassRegistry.ts`; the coordinator triaged these 7 at 51cabea: none reads C, none is in multipassRegistry or a nextShader chain;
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
  (-5,-4], -7-E (E 0..~2), -12-E (E 0..2), positive alpha+2 (≥1.5). Chunk 3 used (-41,-20]; chunk 4 (-63,-42]; chunk 5 (-84,-64].
  Earlier chunks used down to (-104,-103]. Chunk 7 bands are in the fork table (first band for your first file, second for your second; never share a band).

## Lessons from chunk 3 (PR #1788)
- A whole-surface `mix(cur, C, k)` (even restricted to a body/mask) is NOT an idea — the coordinator rewrote one. Hold a
  SUBJECT quantity (coverage, heat, excitation) in a spare channel and draw only its deficit (held − now).
- Real-time decay beats per-frame k: if an A channel is spare, store a frame clock (time mod a few s) and decay by
  exp(-dt/τ) (the loom did this; cures the 10 fps over-persistence).
- Audio-only reads are inert in the stock harness (FFT bins 0, constant audio): copy the harness (`agents/mr_render_f<N>.mjs`)
  with a beat/FFT envelope and report those numbers; also report the stock 0 %.
- Names like temporal-*/feedback-* may already keep history in other textures (ring, B, extraBuffer): map the frame graph
  first; if the shader ALREADY reads history natively elsewhere, the C read must add a different, named idea — not duplicate it.
- tone-histogram-apply is pass 2/2 of a multipass chain (final pass, nextShader null): check which pass writes dataTextureA
  and what C holds in this slot before designing the read; if C is pass 1's data, read it AS that data.

## Lessons from chunk 4 (PR #1790)
- Real-time decay is now the default: 12/17 chunk-4 files stored a frame clock (time mod 8–64 s) in a spare A channel and
  decayed by exp(-dt/τ), gating history on dt ≤ 0.5 s. Per-frame k is allowed only when no channel is free — say so.
  Pick τ so the 10 fps step still shows the idea: τ = 0.0747 s (= ×0.8 @60 fps) vanished at 10 fps; 0.12 s worked.
- Per-frame ×0.8 holds gave ~six stepped ghost copies at the 10 fps step (origami 37.5 % px) — the coordinator fixed it.
- A can hold pure STATE (lens axis, scan age, burn charge, oxide birth time) instead of colour when nothing else reads A.
  Those were among the best reads: no colour reused → nothing can smear. Document the new A layout in the header.
- Cost: a 4-tap ring had to be trimmed to 2 taps (1.33x → 1.24x). Budget ≤ 1.25x on your own timing; time 384² too.
- Seeded frame 3 differing from zero-C frame 1 is usually the read warming up: prove it by rendering NEW at frame 3 with
  and without SEEDC (must be 0.0 %).
- Weak-at-defaults reads (needs pointer/beat/cut) are acceptable only if measured with a harness copy that exercises them.

## Lessons from chunk 5 (PR #1794)
- All 20 chunk-5 files decayed in real time and most held pure STATE in A; no coordinator code fixes were needed. Keep that bar.
- Spatially uniform state (lens axis, vortex eye/twist): read ONE texel (e.g. (0,0)) instead of a per-texel load — the per-texel
  load cost 1.26–1.40x at 384² on a cheap shader; the single-texel read cost nothing.
- Fork timings at load ~30 were useless (1.20–1.77 for files that re-timed at 1.19). Report them, flag "noisy", and do not
  trim a good idea on a noisy number alone; trim only if the paired median AND the control are both clean and it is > 1.3.
- A first version that shows ~0.1 % px is common: hold the RAW subject quantity (not a post-threshold glow), lower the
  threshold, lengthen τ — that rescued four chunk-5 reads.
- `gen-cymatic-void-glass-geode`'s header mentions dataTextureC in a RESCUE comment only; it has no read. The rg gate counts
  `textureLoad(dataTextureC` literally — a helper call like `loadBilinear(dataTextureC, …)` does not count; use textureLoad.

## Lessons from chunk 6 (PR #1795)
- Optical/physical "dispersion" ideas (Faraday rotation, prism split) must NOT repaint the frame with a new tint: apply only a
  RELATIVE per-channel offset (e.g. `k * (vec3(1.504,1.0,0.721) - 1.0)`), so a neutral subject stays neutral. The coordinator
  had to fix one that recoloured the whole frame.
- A flat-window full-frame deficit (the whole frame lifting a little while a held scalar decays) is acceptable when the idea is
  genuinely global (a flash, a cooling ambient), but SAY so in NOTES with the % px and max delta; the coordinator lists it.
- Before claiming "no read", search for helper reads (`loadBilinear(dataTextureC`, `sampleC(`): the gate needs a literal
  `textureLoad(dataTextureC`.
- All seed checks were 0.0 % on NEW frame 3 with vs without SEEDC: keep validity tags (A.a band or clock) so a foreign C never
  latches. Timing came in ≤ 1.28 — a single-texel read for uniform state remains the cheapest form.

## Lessons from chunk 7 (PR #1796)
- The app's history ring (`dataTextureC` layers > 0 / `historyTex`) stores each frame's FINAL OUTPUT, not the input
  (`src/renderer/webgpu/frame.ts` copies `blitReadTex`). The stock harness has a 1-layer ring and hides this. If your file reads
  older ring layers (slit-scan, time echo), check it on an 8-layer ring (see `agents/mr_render_c7f7.mjs` `RING=8` if present, or
  report) — temporal-slit-scan's HEAD was black over 2/3 of the frame in the app.
- Reads that show only with pointer motion / clicks / beats are fine (most of chunk 7), but measure them with a moving pointer
  (`MPATH`) or a harness copy, and say so. A read that is 0 % at defaults AND under motion is a fail: rework it.
- An "other idea" that changes the default picture broadly (vignette, lamp pool, eyepiece, mottle) is allowed but report its
  % px and meanL change; keep it gentle (meanAbs ≲ 0.02).
- Several forks hit the usage limit mid-work and were resumed: keep BRIEFS/NOTES current as you go so a resume loses nothing.

## Lessons from chunk 8 (PR #1798)
- Pointer/spring state kept in `extraBuffer[133..]` is ZEROED by the engine every frame and raced by other workgroups when one
  thread rewrites it mid-dispatch: HEAD output tears in workgroup tiles and differs between identical runs (gravity-well-em 45 %,
  speed-lines-focus 48 %). Check determinism (render HEAD twice, diff). If HEAD is nondeterministic, moving the state into C
  (single texels at (0,0)/(1,0), every thread integrates the same previous-frame value) is a legitimate RESCUE: prove it on HEAD,
  report the default-picture change. If the state is only dead (zeroed, but no visible race), list it as an open call instead.
- Uniform state that only depends on a row or column: read one texel per row (cyber-halftone-scanner) — per-pixel cost 1.38 → 1.15.
- An effect that already handles the output-ring history (Original Blend floor) needs no rescue; gate ring-only ideas to rings of
  3+ layers with a uniform branch so the 1-layer cost stays flat (chrono-luma-slit-scan 1.76 → 1.10).
- Keep the "other idea" gentle: the coordinator lists every one that moves > 3 % px > 4/255 at defaults.

## Lessons from chunk 9 (PR #1799)
- Dead extraBuffer[133..] spring state that is DETERMINISTIC (two HEAD runs identical) is an open call, not a rescue; only a
  visible race (two identical HEAD runs differ) justifies moving the state into C (digital-waves).
- Fork timings at load 12–25 over-reported by up to 0.4x; every at-risk file re-timed ≤ 1.25 on a quiet box. Trim only on clean
  numbers (paired median AND control clean), but DO trim real hot spots: gate extra work to where it can show (column/floor/zone
  gates, `pow(x,16)` as repeated squaring) — vaporwave-horizon 1.68 → 1.22.
- A state mix before ACES is acceptable only when A holds bounded native state (0..1 dye densities, coverage), not HDR colour;
  say so in NOTES (film-cross-process).
- Many forks first tuned τ/gain too high (whole-frame floods, washes). Start at τ 0.1–0.25 s and gain ≤ 0.4, then raise.

## Lessons from chunk 10 (PR #1800)
- Cheap HEAD passes leave no headroom: one extra full-frame `textureLoad` can be ~25% of a tiny shader
  (mouse-chromatic-explosion landed at 1.30). Time early; gate new maths to where it can show; reuse fetches HEAD
  already does (e.g. the depth sample); a branchless helper beats re-calling a branchy one.
- Re-cut / re-bin / cell-id triggers flood the frame whenever the pointer warps the whole grid (poly-art: 60–80%).
  Weight such triggers by pointer distance.
- Keep "other ideas" small at defaults: border bevels, halo rings and surround tints quickly exceed 3% px >4/255
  (bevel 18.6% before trimming). Measure the idea alone and say the number in NOTES.
- Two identical HEAD runs with a moving pointer: if they differ (kimi_spotlight 28%), the extraBuffer spring is a race
  → move it into C texels (0,0)/(1,0) as a RESCUE. If identical, it is an open call only.
- `flare-ghosts` is SATURATED in the idea ledger: pick another idea.
- A held-state term that changes energy (Doppler beaming etc.) must be normalised so its angle/area average is 1.

## Lessons from chunk 11 (PR #1802)
- Two more extraBuffer spring races (reactive-glass-grid 21%, digital-compression 15–21%): ALWAYS run two identical HEAD
  renders with a still off-centre pointer AND a moving one before deciding; a race shows as torn workgroup tiles.
- Spatially uniform state (needle, lens centre, per-channel centres) belongs in single texels: it is nearly free.
  A per-texel hold of pointer influence on a cheap shader cost 1.32x (cross-stitch) until moved to texel (0,0).
- Gate the fetch to where the trail can live (rain: only along wet drops, 1.40 → 1.23) when the effect is sparse.
- Exponential decay can be invisible when the live signal falls faster than τ (hybrid-spectral-sorting peak caps);
  a constant-rate fall (analyser peak-hold) is the native form there.
- When a HEAD Euler spring must be moved into C anyway, use an exact critically-damped step (stable at a 0.1 s step).
- Many first tunings washed the frame again (τ 0.25 / gain 0.4). Start at τ ≈ 0.12–0.2 s and gain ≈ 0.2–0.35.

## Lessons from chunk 12 (PR #1803)
- 12 of 20 reads were 0% on a still photo at defaults. Motion-only reads are allowed, but first look for a native
  quantity that changes on its own at defaults (drifting dots, travelling packets, runner lights, flicker) and hold
  THAT — chunk 12's strongest reads did (neon-contour-drag runner tails, hyb-iridescent film drift).
- A display-saturated scalar hold can show 0%: hold per channel, or hold the pre-saturation emission.
- Exponential hold of a quantity that changes more slowly than τ never shows (broad apertures, slow film): test the
  read in isolation (NOFB) at BOTH 60 and 10 fps steps before tuning anything else.
- For moving-content reads use the `SRCMOVE` harness copy (`agents/mr_render_f5.mjs`) rather than writing a new one.
- If a HEAD Hue/Color slider's endpoints coincide (full turn), that is an open call, not a dead slider.

## Lessons from chunk 13 (PR #1804)
- Holding a quantity that moves on its own at defaults worked: 9 of 20 reads showed with a still pointer
  (travelling rings, spinning ribs, drifting seams, moving tool packets). Keep looking for that first.
- Rate-scaled τ (τ = a fraction of the native period, e.g. ¼ wedge sweep) avoids washing fast-moving dense patterns.
- Single-texel state reads are cheap, but on a very cheap HEAD even two of them plus extra distance maths reached 1.30.
- "Rescue" means only an extraBuffer race proved by two differing identical HEAD runs. A HEAD that is merely inert on
  the stock photo is a weak-read open call, not a rescue.
- If no subject-native temporal idea exists for a file, report `excluded — no native read: <why>` rather than forcing
  a generic blend.

## Engine facts / failure checklist
Exactly as batch-42 COMMON "Engine facts" + "Failure checklist" + §3b (plasmaBuffer only [0]; extraBuffer [133..255] zeroed every
frame; ripples .w = 0; zoom_config = (time, mx, my, down); generative mode flips y (storage row 0 at screen bottom); present blit
adds pow(1/2.2) and ignores alpha; depth 0 = near; time*slider jumps). Defect fixes are RESCUES (prove on HEAD, list apart, say
if default picture moves). Do NOT fix the batch-42 "open calls" (in-shader double gamma, inverted depth, time*slider jumps,
frame-rate-dependent decay) unless the file cannot pass without it — list them as open calls instead. Note: any per-frame decay
you add is frame-rate dependent by construction; keep k moderate and say so.

## Per fork, in order
1. Read each file + JSON in full. Render HEAD (defaults; also exercised sliders/mouse/audio; T0=600). Checklist.
2. Write `agents/swarm-outputs/cload-sweep/chunk-14/BRIEFS-f<N>.md`: frame graph + Idea Card per file (§2 format) + §12.1 answers +
   formula admission (run `npm run -s upgrades:idea-usage`; no SATURATED rows unless justified; domain-native preferred) — BEFORE WGSL.
3. Implement. Each new idea visible at defaults (report % px it moves alone, by disabling it).
4. Header + JSON as above.
5. Verify: HEAD vs NEW renders (look at the PNGs, 3–4x crops), frame N vs N-1, zero-C / SEEDC start, T0=600 + audio 1,1,1 runaway
   check, NaN, slider sweep (each of 4 params min→max, % px moved, dead-slider gate), timing, gates.
6. Write `agents/swarm-outputs/cload-sweep/chunk-14/NOTES-f<N>.md`.

## Do NOT
Commit, push, stash, checkout, reset, or touch other files (src/**, storage_manager/**, wasm_renderer/**, .github/**, package.json,
lockfile, shared generated files: shader lists, search index, reports/, src/contracts/*, ledger). No new params/ids. No subagents.
`pkill` only with a `"[p]attern"` naming your own scratch files.

## Report back (≤ 25 lines)
Per file: C-read idea (+ coord form, packing space), other idea(s), rescues (with HEAD proof), A packing, diff-vs-HEAD px %, meanL
before→after, frame N vs N-1 behaviour, zero-C/SEEDC result, T0=600+loud result, timing ratio (+control), gates 4/4, open calls.
Or: "excluded — no native read: <why>".

