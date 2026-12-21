# NOTES — 2026-12-21 re-upgrade batch 5

Render proof: SwiftShader, the `scripts/lib/minirenderCore.mjs` core, 256 and 384 px, JSON
default params, t = 2 and `T0=600`, black source and `SRC=img`. `gen-jfa-burn-front` is a
graph (seed, flood x 8, render), which `shader-minirender.mjs` does not run, so it was rendered
with a scratch copy of the core that dispatches the ten passes with the A → C copy after each.

No param was appended: all four `zoom_params` slots were already in use in every file. Each
idea is driven by an input that is zero in the default frame, and the default frame (silence,
button up, no click) was dumped with `RAW=` on HEAD and on the edit and compared with `cmp`.

## gen-jfa-burn-front
- Kept verbatim: the flood pass (file untouched), anchors, kindling grid, reach, char / rim /
  core / coals, cracks, rim sparks, face guard, parchment, the copy-back of the field.
- Ideas in the diff:
  1. Drawn fuse — seed: `// Drawn fuse` block (`was`, `born`) and the `sid` select in the
     pointer stamp; render: `// Drawn fuse` block (`fAge`, `sputter`, `line`, `halo`).
  2. Lofted embers — render: `// Lofted embers` loop (`site`, `hot`, `pos`, `cool`).
  3. Preheat curl — render: `// Preheat curl` block (`pre`, `away`, `shimmer`, `srcUv`, `scorch`).
  4. Coal-vein breath — render: `// Coal-vein breath` block (`ridge`, `bed`, `wave`), `vnoise`.
- Seen: a held drag leaves a row of white-hot beads that stay after release and each start
  their own burn; treble 0.9 puts rising sparks round the rim; mids 0.9 shrinks and browns the
  unburnt island; bass 0.9 draws thin curling orange veins through the char near the front.
- Rescue: with no picture bound the held pointer, click seeds and face-guard centre are now
  flipped to storage uv (`select(..., blank)` / `hasSource`). With a picture bound they are
  used as before. This changes where held and click ignition lands in Generative mode only.
- The fuse beads are one stamp per frame, so a fast drag leaves gaps between them.
- Default frame: HEAD is not deterministic here. Two HEAD runs differ in 1 to about 20 pixels
  of the first workgroup (the flood reads `extraBuffer[133]` while texel (0,0) writes it).
  The edit differs from HEAD by the same amount (1 pixel, max 0.004), meanL 0.099 → 0.099.
  That race is HEAD's and was left alone.
- Packing unchanged. Seed ids >= 2 now mean a fuse born at id - 2 seconds.

## gen-wof-black-cat-laser-chase
- Kept verbatim: dot state and steer, trail field, Sobel scatter, eyeshine, spark bursts,
  drop sweep and lawn burn, face guard, stand-in backyard.
- Ideas in the diff:
  1. Pounce rake — `// Pounce rake` block (`dotSpeed`, `pounce`, the three `catSdSeg` lines)
     and `+ 1.2 * pounce` in `eyeLight`.
  2. Prism split — `// Prism split` lines in the click loop (`ringR`, `spokes`, `cyanD`, `magD`).
  3. Drop bounce — `bounce`, its term in `spill` and the `CAT_GREEN * bounce` emissive term.
- Seen: a fast held drag leaves three amber lines beside the red streak; a click shows a
  dashed ring, cyan outside and magenta inside; bass 0.9 late in the drop lifts the lawn green
  round the hit and rims the cat. On a bright picture the bounce is a green tint.
- Default frame byte-identical to HEAD (black source, `SRC=img`, `T0=600`). meanL 0.063 → 0.063.
- The lawn hit is off screen for the first second of the sweep (HEAD geometry), so the bounce
  shows in the later part of the drop. It uses sqrt(segHit) to still be visible then.

## gen-wof-laser-chladni-stage
- Kept verbatim: `clMode`, `clField`, band weights, fans, gates, cross flares, haze, sheet,
  rim, the drop / click harmonic jump and truss aim, face guard, stand-in stage.
- Ideas in the diff:
  1. Nodal dust — `// Nodal dust` block (`grain`, `twinkle`, `dustTint`).
  2. Plate lean — `// Plate lean` block (`leanAim`, `lean` in `s1.z`), the rotation of `pp`,
     the `lean` term in `swing`.
  3. Overtone ring — `// Overtone ring` block (`ringM`, `over`), `node = max(nodeBase, over)`,
     `overSheet`.
- Seen: treble 0.9 scatters small glittering points along the figure, brightest on the beams;
  dragging the plate sideways swings all three fans and turns the figure; 0.7 s after a click
  a pale second figure shows in a band round the click.
- Default frame byte-identical to HEAD (black source, `SRC=img`, `T0=600`). meanL 0.076 → 0.076.
- Packing: texel (1,0).z now holds the lean (HEAD wrote 0 there and never read it).

## gen-ice-cathedral-caustics
- Kept verbatim: every SDF, march, normal, shadow, caustics, icicle glints, reflection, bell
  cadence, click toll, bass glow, camera, lantern control.
- Ideas in the diff:
  1. Frost motes — `// Frost motes` loop in `main` (`zp`, `mote`, `shaft`), `toll`.
  2. Rib sub-bounce — `// Rib sub-bounce` block in `icShade`, `IcCtx.warm`, `carry` in `st.z`.
  3. Bell ripple — `// Bell ripple` loop (`tilt`, `crest`), the bent `nrm`.
  4. Organ-chord refraction — `chord`, `disp`, passed to both `IcCtx`.
- Seen: treble 0.9 fills the nave with warm points, larger near the camera; holding the lantern
  turns the ribs orange over about a second; after a click, rings cross the floor and the
  reflection wobbles; bass 0.9 changes the colour split on the piers and floor.
- Default frame byte-identical to HEAD (t = 2 and `T0=600`). meanL 0.166 → 0.166.
- Cost: the mote loop adds six plane tests and up to six Voronoi lookups per pixel, only while
  treble or a recent click is present. On SwiftShader at 384 px a frame with treble 0.9 took
  about 460 ms against about 390 ms for HEAD with the same inputs (4 frames, noisy).
- Packing: texel (0,0).z now holds the carry envelope (HEAD wrote 0 there and never read it).

## Not done
- `scripts/pointer-orientation-probe.mjs` was not run. Held and click positions were checked
  in the renders.
- Real-GPU visual QA at full size and frame rate: external.
- Thumbnails: marked stale by `upgrades:record`, refreshed on a GPU machine.
