# Notes: gen-art-deco-sky re-upgrade (2026-12-13)

Card: `BRIEFS-art-deco-sky.md` (committed before the WGSL edit).

## Kept verbatim
Tower SDF, materials, camera orbit and ascent wrap, lighting and fake reflections, window
flicker, mullions, elevator cabs, the Idea 3 sunburst rays and tier edges (their terms are
unchanged; the new terms add to them), drag searchlight, click halos, temporal blend,
A packing, all four saved params (byte-exact; JSON only gained words in `description`).

## Ideas in the diff
- Idea 4, fan-vault tessellation: sky branch, `tileCount = 48.0 / exp2(tier)`, `grout`,
  `lacquer`, `vault`. Tile counts are integers per tier, so the atan2 seam stays closed.
- Idea 5, ray detail: `minorRay` (tiers 1 to 3) and `chevron` inside every major ray just
  above each tier edge.
- Idea 6, facade relief: the `mat == 2.0` block before the final lighting sum; groove
  darkens diffuse, albedo and specular, ridge adds a small gold emission. No SDF change.

## Sliders
Gold Glow scales ideas 4 to 6, Fog Density thins 4 and 5. No new params (the uniform has
four slots and all four are used).

## Proof
- naga-wasm: valid. wgsl_precommit_gate: pass. audit:extrabuffer, dead sliders: pass.
- No SwiftShader render: this cloud session has no Playwright browser and cannot download
  one, so HEAD and the edit were not rendered. Real-GPU look is still needed.

## Open, not changed
- Ascent offset is `time * Ascent Speed`, so the slider jumps the view (3b time rule).
- Camera vertical term is negated while 3b says the generator stage shows row 0 at the
  bottom. Check on a real GPU whether the tower is upright.
