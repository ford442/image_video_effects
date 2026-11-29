# COORDINATOR REVIEW — sonnet/batch-57

Five forks (A bismuth pair, B ferrofluid pair, C swarm + lotus, D gemstone + live studio, E monument + tortoise). All pictures and timings are SwiftShader; no real-GPU visual QA.

## Orientation correction (supersedes parts of COMMON.md and NOTES-forkA)
In Generative input mode the app presents storage row 0 at the screen BOTTOM (`GENERATIVE_BLIT_WGSL = makeBlitWGSL(false)`); `zoom_config.z` stays 0 at the top. Confirmed in a production build with a test shader: red-low-rows appeared at the bottom and a top-left pointer landed bottom-left; image mode showed neither. `agents/mr*.mjs` PNGs are unflipped.

| file | at HEAD in Generative mode | action |
|---|---|---|
| bismuth lattice | upside down (bath on top) | coordinator: camera up + pointer y (presented view = fork A's harness view, 1 px offset) |
| chrono-core | upside down, pointer mirrored | coordinator: removed `uv.y = -uv.y` (presented view = intended view, exact) |
| auroral monolith | pointer pole mirrored | coordinator: `my = (0.5 - z) * 12` (by the camera maths; picture tests inconclusive) |
| dragon-core | pointer y correct, x/scale overshot | fork A's y flip reverted; scale fix kept |
| neural swarm | pointer/click y mirrored | fork C |
| monument, tortoise | upside down | fork E |
| lotus | scene upside down but radial; pointer tracks | left alone |
| live studio, gemstone | overlay / image effect, correct over image/video | left; studio overlay reads upside down in Generative mode (open) |

Not changed, outside this batch: `gen-magmatic-cyber-hex-lattice`, `gen-abyssal-leviathan-iridescence` (batch-56 `uv.y = -uv.y`); fork E also points at 909a624e / e765a123. Needs an audit.

## Per file against the cards

| id | new ideas | §12.2 rows | verdict |
|---|---|---|---|
| bismuth lattice | growth spirals; melt-light | — | pass (melt-light subtle) |
| neural swarm | inhibitory spike summation; refractory wake | — | pass; both are fine detail, rescues carry the visible change |
| gemstone | growth colour zoning; birefringent facet doubling | Beer–Lambert | pass (subtle) |
| chrono-core | field hand; strike droplet; softbox reflections | — | pass |
| lotus | golden-angle carpel pits; TIR light piping | golden angle, Snell | pass (both subtle) |
| dragon-core | heart valve; mirrored artery | — | pass; default look changes heavily |
| live studio | luma waveform; chroma vectorscope; ACES on emitted light | — | pass |
| monument | HG sun haze; Rayleigh aerial; lit windows | HG, Rayleigh | pass; default picture entirely new |
| monolith | mirrored aurora; dipole glyphs | — | pass; static much reduced, still grainy |
| tortoise | blinking amber eyes; flipper wake | — | pass |

De-dup: no §12.2 row on more than one file. No new springs or ripple overlays. Saved `params` identical 10/10. Only live studio's `features` changed (HEAD `[]`).

## Cost vs HEAD (interleaved, 256 px; box loaded 10–20 by another session)
chrono-core 0.76 default / 1.20 held-loud · studio 1.13 · monument paired 1.17 and 1.29 (p25 1.33–1.35) · lotus paired 1.14 and 1.32. Monument and lotus sit at the 1.3× cap. Others per fork notes: ≤ ~1.2.

## Needs a human call
1. Large default-look changes: monument, neural swarm, dragon-core, chrono-core.
2. Monument at Sun Angle ≳ 0.6 is a near-black night with lit windows.
3. Orientation audit of other generative shaders; `docs/AUTHORING.md` / `BINDING_CONTRACT.md` "do not add a flip" is wrong for Generative mode.
4. Gen shaders fixed here are now mirrored/upside down if used in a slot over image/video input.
5. Studio LIVE lettering reads about "LI!E" (HEAD letterforms). Lotus JSON claims AO; `calcAO` is never called.
