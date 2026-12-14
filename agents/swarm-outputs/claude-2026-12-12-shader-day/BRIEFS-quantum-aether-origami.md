# Idea Card: gen-quantum-aether-origami (Christmas + Weeks on Fire shader day, 2026-12-14)

Batch: Claude (Sonnet 5.5), sixth round (origami, moth swarm, silk weaver, glass phoenix egg). Card written with the edit.

```
SHADER: gen-quantum-aether-origami
IDENTITY (one sentence): a KIFS-folded sheet of thin-film paper in a dark aether, with creases, fold parity, curl-noise drift, a pointer that flattens the sheet
  around it, and bass-driven tearing.
KEEP VERBATIM: the four Ideas (superposition tearing, chromatic fold creases, mountain/valley parity, whitened crease lines), the map(), the march, the
  thin-film palette and Fresnel, the four saved params (ids, ranges, defaults), the ACES display RGBA packing and the weak C mix.
ADD (3 native ideas on the sheet as an object):
  5. Crease signals: aether light races along the creases in short bright runs (constant rate; treble only brightens them).
  6. Click unfold ring: a click irons the sheet flat in an expanding ring (fold factor drops in the band) that relaxes back; the band carries a gold rim.
  7. Washi fibre grain: long paper fibres lying in the surface plane streak the sheen, at two scales, each faded out before it aliases.
FORBID: a second pass, new buffers, changing the saved params, extra map() calls (the march is the cost), new flicker.
A PACKING: unchanged. A = ACES display RGBA.
RESCUES (HEAD defects, listed apart from the ideas, verified on HEAD):
  1. The sliders are raw (1..10, 0..5, 0..2, 0..2) but the shader clamped all four to 0..1: Fold Complexity did nothing (always 10 folds); Crease Glow,
     Audio Reactivity and Interference Shift were dead above 1, 1 and 1. They read their raw ranges now. Crease Glow is divided by 1.5 so its default keeps HEAD's strength.
  2. The flat state marched on d = p.z, negative from the camera side, so t ran backwards and the fog 1 - exp(-0.05 t) blew up: a black hole around the pointer.
  3. 'Edge glow' smoothstep(0.05, 0, min_dist) is ~1 on every hit, so a flat yellow wash covered the whole sheet; it is a grazing-angle rim now.
  4. Pointer y was z - 1.0 (mirrored, and half a frame off); it is 0.5 - z. The exact-centre idle pointer is read as no pointer, so the default view stays folded.
  5. audio_pulse read u.config.y (the click count) as audio; it reads bass.
  6. Depth was written near = 1; the app's depth is 0 = near.
CHECKED, not changed: the time offset t = time * 0.2 + audio * 0.5 (a bounded offset); the weak 2 % C mix (no burn-in); shift = slider * time (a rate slider).
```
