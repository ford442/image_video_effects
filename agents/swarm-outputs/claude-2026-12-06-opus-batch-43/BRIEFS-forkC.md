# BRIEFS fork C

## gen-chromodynamic-glass-labyrinth
Frame graph: A = ACES display RGB, alpha = glass transmission coverage (0.3 sky, 0.55..1 glass). Depth = t/20 (0 near). No chain
(grep: only its own JSON). C = last frame's A, display colour. Camera flies +z at 2 u/s, so everything moves on screen.
Idea card:
- Idea 9 (C read, §12.9 I chroma-preserving decay): **gluon afterglow** — the colour-charge tubes are pure R/G/B pulses that
  run along the edges; the glass holds their light a moment, so a pulse leaves a decaying single-charge streak behind it.
  Display space, after ACES: `col = max(col, prev.rgb * 0.84 * purity(prev) * glassHit)`; purity = one channel dominating the
  other two (flux tubes ~0.9, palette glass ~<=0.5). max() + gain 0.84 cannot run away; static picture unchanged (prev=cur ->
  cur wins); zero C -> no-op; foreign C decays in ~10 frames and only saturated primaries survive the gate.
- Idea 10: **baryon Y-junctions** — at each cube-frame corner the three charge tubes (R, G, B) meet and sum to a colour
  singlet: a white glint where the green interior ray passes closest to the nearest corner (analytic closest approach,
  same as edgeGlow), Beer-Lambert dimmed, pulsing with the flow phase. Formula rows: none.
§12.1: (1) subject = QCD colour confinement in glass -> junctions + afterglow of flux; (2) motion native = pulses along tubes +
fly-through; (3) existing flux tube data reused, cost = 1 textureLoad + ~20 ALU; (6) not generic trails: gated by charge purity.

## gen-symbiotic-bismuth-crystal-dragon-core
Frame graph: A = ACES display RGB, alpha = coverage x fog + haze. Depth = 1 - t/20 on hits, 0 on miss (REVERSED vs app 0=near;
open call, not touched). No chain. Camera static, so screen changes come from fold rotation, breathing, bolus pulses.
- Idea 10 (C read, §12.9 I per-channel lag): **cooling ichor** — molten gold and furnace-lit faces do not go dark the instant
  a lub-dub passes: history cools with blackbody per-channel decay (r 0.93, g 0.84, b 0.62), so a fading pulse slides
  white -> orange -> deep red. `col = max(col, prev.rgb * decay * warm(prev))`, warm = r dominance over b. Static warm area: cur
  wins (no smear). Zero C no-op. Bounded gain <1.
- Idea 11: **temper colours** — terraces near the furnace grow a thicker oxide film (heat tinting, like tempered bismuth/steel),
  so the oxide phase term rises with core heat and the faces nearest the artery run through the temper sequence as each bolus
  passes. Formula rows: none.
