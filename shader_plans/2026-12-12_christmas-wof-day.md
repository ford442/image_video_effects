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

## Upgrade work (parallel)

Pick ~20 existing generative shaders and collect 2–4 native idea cards per file as the day progresses. See `shader_plans/generative_upgrades.md` and the live upgrade contract. Prefer identity-preserving additions (F2–F1 bevel + specular on Voronoi, source-luminance feed/kill on RD, blackbody option on fire/plasma, AO + soft-shadow toggle on SDFs, curl-noise on feedback UVs, shared beat-onset, etc.).

---

## Next steps

1. Grep and claim the four priority slugs (or close variants).
2. Implement face guard + drop envelope.
3. Build `gen-snowglobe-refraction`, one strong laser hybrid, `gen-solar-prominence-loops`, and `gen-ritual-sand-mandala`.
4. Keep a living Idea Card log for any upgrades worked today.

Prototypes for many of these were generated in the planning chat (snow globe, various laser snakes, solar flares, mandala, porchlight duel, black-lace veil, etc.).
