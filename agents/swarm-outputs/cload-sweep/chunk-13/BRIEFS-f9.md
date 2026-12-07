# BRIEFS — chunk 13, fork f9 (nano-assembler, interactive-rgb-split-explosion)

## Frame graph (both files)
- Single pass. `grep -rn <id> shader_definitions src/renderer/multipassRegistry.ts`: only each file's own JSON
  (nano-assembler-crystal.json mentions "nano-assembler" as a tag only, it has its own wgsl). No nextShader in/out,
  not in multipassRegistry. Neither reads C at HEAD. No extraBuffer use.
- HEAD determinism: two identical HEAD renders (defaults, pointer 0.5,0.5) are 0.0% apart for both files.
- nano-assembler: A = writeTexture = ACES display RGBA; alpha = bot coverage/dock (0..1); depth = pass-through.
  Nothing reads A. HEAD animates at defaults (Rebuild Speed pulse + hash jitter): N vs N-1 13.4% px >4/255.
- interactive-rgb-split-explosion: A = writeTexture = ACES display RGBA; alpha = total chromatic displacement
  (×5, clamped); depth pass-through. Nothing reads A. HEAD is static at defaults (time only drives ripples).

## nano-assembler — Idea Card
- **Idea 5 (C read) "re-assembly lag":** per-texel `textureLoad(dataTextureC, coord, 0)`. A.g holds the scatter
  (mouse repel) with a real-time decay whose τ comes from Rebuild Speed (τ = mix(0.45, 0.12, rebuild)); the held
  value replaces the live repel, so bots flung by the pointer re-dock over a moment behind it. State only.
- **Idea 6 (same read) "cooling weld seams":** A.r holds the docking-weld heat (dock term); when a weld breaks
  (pulse falls, pointer scatters bots) the held−now deficit is drawn after ACES as a weld cooling from white-hot
  orange to dull red, gain ≤ 0.35, τ 0.2 s. Shows at defaults because the Rebuild pulse opens/closes welds.
- Packing: A = (held weld heat, held scatter, 0, -240 - 0.99·fract(t/8)) — band (-241,-240]; history valid only
  in band with 0 < dt ≤ 0.5 s, else snap to live (no fade-in). writeTexture unchanged (ACES display RGBA + alpha).
- §12.1: subject = nanobot swarm; native temporal behaviour = bots need time to re-dock; welds are hot when made.
  Formula admission: real-time exp decay only (no SATURATED formula).

## interactive-rgb-split-explosion — Idea Card
- **Idea 3 (C read) "dispersive pointer lag":** C texels (0,0) and (1,0) hold the R and B prism centres; each
  trails the pointer with its own first-order real-time lag (R τ 0.05 s, B τ 0.12 s; G = live pointer), exact
  exponential step. A moving pointer fans the channels apart along its path like a dispersing pulse; at rest
  every centre equals the pointer → bit-identical to HEAD. Geometry only, nothing smears.
- Packing: texel (0,0) = (R.xy, B.xy); every other texel = (displacement alpha copy, 0, 0, tag) with
  A.a = -241 - 0.99·fract(t/8) — band (-242,-241]. Texel (1,0) = (0,0,0,tag) carries the clock.
  writeTexture unchanged.
- §12.1: subject = prism / chromatic split; native temporal behaviour = wavelength-dependent delay (group delay).
  No SATURATED formula. Only one new idea (cost: HEAD is cheap).
