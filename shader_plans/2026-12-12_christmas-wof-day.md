# 2026-12-12 — Christmas + Weeks on Fire Shader Day Plan

> **Context:** Today we generate and upgrade generative shaders instead of the usual upgrade-agent swarm.
> **Upgrade law (live):** [`docs/SHADER_UPGRADE_BATCH.md`](../docs/SHADER_UPGRADE_BATCH.md)
> **Weeks on Fire:** Not a generic fire theme. See `ford442/weeks_on_fire` — AI short-film series with musical cutaways (Minimax), Grok Imagine visuals, Episode 3 "Laser Snakes" (suburban backyard, neon lasers + warm porch light, black-lace cast, deadpan pizza guy, black cat). Hybrids should sit on cast stills / video clips and keep faces still while spectacle reacts.

**Agents:** Cursor (Grok 4.7 low/med/high), Claude Max (Sonnet / Opus / Fable), GitHub Copilot. Run non-overlapping batches. Claim before building.

**Slug rule:** Grep `public/shaders/` and `shader_plans/` before claiming any `gen-*` name. Several similar concepts already exist (e.g. cymatic-plasma-mandalas). Use the suggested slugs below or suffix if taken.

---

## Priority new shaders (user liked)

| Slug | Theme | Notes |
|------|-------|-------|
| `gen-snowglobe-refraction` | Xmas | Hybrid. Source image inside a shaken snow globe: sphere-lens refraction + Fresnel, flake particles on curl noise, settling drift height texture. Mouse drag = shake. |
| `gen-laser-snake-edge-crawl` | WoF | Hybrid. Neon snakes crawl along Sobel edges (fence, porch, cat outline), light the scene with cyan spill. On drop, snakes rear and fire beams. Face-guard friendly. |
| `gen-solar-prominence-loops` | WoF | Pure. Magnetic plasma arcs lifting off a limb and snapping back. Beat = reconnection. |
| `gen-ritual-sand-mandala` | WoF/Xmas | Pure (hybrid palette option). Sand mandala builds grain-by-grain then sweeps away. Radial symmetry, persistent deposition texture. |

**Also strong / ready for batches:**

- Christmas: `gen-tinsel-caustics`, `gen-gingerbread-sdf-village`, `gen-bauble-reflection-wall`, `gen-frost-fern-dla` / `gen-hoarfrost-dla`, `gen-growing-wreath-lights`, illuminated wreath with string lights.
- WoF hybrids (Episode 3 / cutaways): `gen-wof-porchlight-laser-duel`, `gen-wof-silhouette-laser-cage` / `gen-silhouette-laser-rim`, `gen-wof-deadpan-pizza-freeze` / `gen-deadpan-freeze-hold`, `gen-wof-black-lace-veil`, `gen-wof-serpent-aura-halo`, `gen-laser-harp-haze`, `gen-drop-hit-kit`.
- Bridges: rainbow oil-slick lake with dancing-lady silhouettes (audio-reactive), little houses in tree boxes.

Many more prototype ideas exist from Claude / Gemini / this session (ice cathedral caustics, music-box cylinder, Chladni laser resonator, cryo-forge quenching, etc.). Prefer the priority list and the Episode-3-aware hybrids first.

---

## Shared helpers to build early (WoF)

1. **Face guard** — ellipse (centre, radii, feather) that fades effects to zero. Hand-placed; better than auto-detect for locked Grok framing. Default off.
2. **Drop envelope** — one-shot trigger (fast attack, tunable decay) from audio onset or manual `hit`. Plus optional `segment_phase` (0→1 over a 6/10/15 s clip) so shaders can build → hit → settle inside one Grok segment.

Add these as prelude helpers or shared snippets. Nearly every Ep3 hybrid benefits.

---

## Agent batch guidance

**Fast Cursor / Grok (single-pass, UV + shading):**
- `gen-snowglobe-refraction` (simpler version), `gen-bauble-reflection-wall`, `gen-ritual-sand-mandala` (basic), `gen-solar-prominence-loops`, face guard + drop envelope, several of the silhouette / rim / freeze hybrids.

**Deeper Claude Opus (persistent textures, multi-pass, agents, JFA/DLA):**
- Edge-crawling snakes, DLA frost, fluid smoke, girih mirror halls, jump-flood burn fronts, full snow-globe particle + drift, laser-cage JFA.

**Rules for all new shaders:**
- Start with `python3 scripts/new_shader.py "<Name>" --category generative` (or the prelude skeleton).
- Do **not** paste the 13 bindings or `struct Uniforms` — use `#include "_prelude.wgsl"`.
- Hybrid shaders must define a procedural fallback when no source is bound.
- Clamp emissive before ACES.
- Saved params stay byte-exact on upgrades; new params append and default off.

---

## 20 generative shaders for reupgrade (choose 4 at a time)

These are existing catalog shaders. Pick any 4, write Idea Cards (2–4 native, identity-preserving additions), implement, then pick the next 4. Log ideas here or in a companion file as the day progresses.

| # | Shader | Notes / starting ideas |
|---|--------|------------------------|
| 1 | `gen-orb` / `gen_orb` | Strange-attractor trails around the existing orb |
| 2 | `gen-grid` | Domain-warped FBM displacement on the grid |
| 3 | `gen_reaction_diffusion` or `gen-bioluminescent-reaction-diffusion` | Source-luminance feed/kill map (default 0); extra species layer |
| 4 | `gen-julia-set` or a Mandelbrot/Buddhabrot variant | Orbit-trap or density glow layer |
| 5 | `gen-lenia` / `bio-lenia` | Continuous kernel or extra species |
| 6 | `gen-cosmic-web-filament` or `gen-stellar-web-loom` | Better topology / Delaunay-style edges |
| 7 | `gen-bismuth-hyper-crystals` or `gen-prismatic-bismuth-lattice` | Hopper growth or faceted specular |
| 8 | `gen-ferrofluid` or `gen-auroral-ferrofluid-monolith` | Extra field / magnetic stress visualization |
| 9 | `gen-cymatic-plasma-mandalas` or `gen-cymatic-void-glass-geode` | Extra resonant modes |
| 10 | `gen-aurora-borealis-synthesis` or `gen-audio-reactive-aurora-ribbons` | Curtain thickness / secondary band |
| 11 | `gen-alien-flora` or `gen-ethereal-glass-flora-terrarium` | Space-colonization growth layer |
| 12 | `gen-bioluminescent-abyss` or `gen-bioluminescent-aether-jellyfish-swarm` | RD skin or extra creature detail |
| 13 | `gen-celestial-forge` or `gen-astral-plasma-accretion-forge` | Accretion-disk angular momentum |
| 14 | `gen-hyper-labyrinth` or `gen-chronos-labyrinth` or `gen-chronos-crystal-labyrinth` | Extra temporal layer |
| 15 | `gen-quantum-mycelium` or `gen-bioluminescent-mycelial-nexus` | Pathfinding / transport network |
| 16 | `gen-cosmic-slime-mold` or physarum-style | Chemotaxis refinement |
| 17 | `gen-kimi-nebula` or nebula/geode style | Dust extinction / scattering |
| 18 | `gen-art-deco-sky` | Radial tessellation / sunburst detail |
| 19 | `gen-cyber-terminal` or cyber-organic lattice | CRT phosphor / scanline depth |
| 20 | `gen-echo-dunes` or `gen-prismatic-fractal-dunes` | Extra dune / wind layer |

**Upgrade rules (reminder):**
- 2–4 named native ideas per file. Keep algorithm, look, and saved params.
- New params append and default off.
- Plumbing (prelude, ACES, alpha, sliders) is the floor, not the upgrade.
- Log Idea Cards before touching WGSL.

**Suggested first 4 (easy wins):** `gen-orb`, `gen-grid`, a Voronoi/cellular one if present, and a simple plasma/fbm fire.

---

## Next steps

1. Grep and claim the four priority new-shader slugs (or close variants).
2. Implement face guard + drop envelope.
3. Build `gen-snowglobe-refraction`, one strong laser hybrid, `gen-solar-prominence-loops`, and `gen-ritual-sand-mandala`.
4. Pick the first 4 from the reupgrade list above and start Idea Cards.

Prototypes for many of the new ideas were generated in the planning chat (snow globe, various laser snakes, solar flares, mandala, porchlight duel, black-lace veil, etc.).
