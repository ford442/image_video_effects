# NOTES — chunk 8, fork f5

Harness: `agents/mr_render.mjs`; beat runs with `agents/mr_render_c7f8.mjs BEAT=2.2`. pixel-stretch measured on `SRC=tex`
(the smooth `SRC=img` photo has almost no edges: HEAD moves only 2 % px for a full pointer move there). Load 10–21 during runs.

## pixel-stretch-interactive — PASS
- C read: `textureLoad(dataTextureC, coord, 0)` (1). A = (held dir.xy, clock mod 8 s, -132.5). writeTexture/alpha/depth = HEAD.
- Tear inertia alone (NOFB vs normal, pointer 0.2,0.3 → 0.8,0.7): 60 fps step 67.0 % / 44.9 % px (>1/255 / >4/255),
  meanAbs 0.028; 10 fps step 22.6 % / 6.2 %. Streaks sweep round behind the pointer; no shards or stepped copies.
- Streak grain alone (still pointer, NEW vs HEAD): tex 19.1 % / 0.4 % px, img 0.8 % / 0.0 % (grain is ±2.5/255 at default).
- N vs N−1: HEAD 64.3 %, NEW 57.8 % (>1/255; both are the per-frame grain). Frame 1 vs HEAD = the streak grain only.
- Seeds (frame 3 vs unseeded): magenta 0.0 %, warm 0.0 %, speed-lines' band 0.0 %; own band with a fake direction
  (0.3,0.6,7.9,-132.5) is accepted as own state (53.8 % / 16.5 %, then relaxes) — only this shader writes that band.
- T0=600 loud + mouse down: meanL 0.572 = HEAD, no NaN; fast 5-point pointer path at T600 loud: no NaN.
- Timing (paired median NEW/HEAD, control): 256² 1.02 (1.02); 384² 0.94 (1.12). Noisy.
- Sliders min→max: 85 / 69 / 90 / 77 % px. Gates 4/4.

## speed-lines-focus — PASS (with RESCUE)
- RESCUE (HEAD proof): extraBuffer spring inert + racy; two identical HEAD runs differ 48.1 % / 45.1 % px (torn vertical
  bands); NEW runs are bit-identical. Default picture in the app changes: the burst is now always centred on the (sprung)
  pointer instead of a per-workgroup mix of (0,0) and the pointer.
- C reads: `textureLoad(dataTextureC, vec2(0,0))` and `(1,0)` (2). A elsewhere = HEAD display RGBA.
- Read alone (NOFB vs normal, moving pointer): 60 fps step 94.5 % / 80.4 % px, meanL 0.448 → 0.471; 10 fps step 71.6 % / 33.5 %.
  It is the focus lag + surge (a radial effect moves the whole frame). Still pointer: 0 % (spring at rest = raw mouse).
- Screentone alone (still pointer, NEW vs HEAD): 28.6 % / 18.7 % px, meanAbs 0.0070, meanL 0.471 → 0.464.
- Frame 1 with zero C = HEAD + screentone (spring seeds at the cursor, no snap).
- Seeds: magenta, warm, both bands 0.0 % at frame 3. T0=600 loud: meanL 0.478 (HEAD 0.484), no NaN; fast pointer at
  T600 loud: no NaN, velocity clamped ±20 uv/s.
- Timing: 256² 1.08 (control 1.12); 384² 1.09 (0.97). Noisy.
- Sliders: 65 / 31 / 32 / 19 % px. Gates 4/4.

## Open calls (not fixed)
- speed-lines-focus: per-frame noise scroll and dash phase use raw time (fine); none new.
- pixel-stretch-interactive: on smooth photos the stretch only fires on hard edges (HEAD behaviour).
