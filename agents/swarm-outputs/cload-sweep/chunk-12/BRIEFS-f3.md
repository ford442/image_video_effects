# BRIEFS — chunk 12, fork f3 (velvet-vortex, posterize-neon-edges)

## velvet-vortex — band (-209,-208]
**Frame graph.** Single pass (no nextShader, not in multipassRegistry; grep clean). A = ACES display RGBA (`finalPixel`), read by
nothing (C never read at HEAD). writeTexture = same. Alpha = swirl/nap coverage blend (0.08..1). Depth = source depth + softFactor·0.05.
extraBuffer[133..138] spring: engine zeroes it every frame → the spring is dead; two identical HEAD runs (still off-centre pointer
0.3,0.6 and a moving MPATH) are identical (0.0 %) → deterministic, open call, NOT a rescue. Consequence: springVel = 0, so HEAD's
Idea 2 (speed-thinned radius) never engages.

**Idea Card — Idea 3 "crushed-pile track" (C read).** Velvet pile pressed by a passing hand stays laid down and shows a lighter,
cooler shading mark that recovers over a fraction of a second ("finger writing" on velvet). State: A.r = held crush =
max(softFactor_now, prev·exp(−dt/τ)), τ 0.3 s real time; A.a = band tag + clock (−208 − 0.99·fract(t/8)); history accepted only
in band and dt ≤ 0.5 s, else 0 (no fade-in, foreign C ignored). Only the deficit (held − now) is drawn, in display space after
ACES, on writeTexture only: lighter/cooler laid-pile tint. Shows where the vortex moved off (pointer) and where the pulse
contracts the radius. No colour is reused → cannot smear a still photo.
§12.1: subject = velvet (pile direction, crushing); mechanism = pile recovery time; visible = moving pointer / radius pulse.
Formula admission: none SATURATED (first-order recovery, not in ledger rows).

## posterize-neon-edges — band (-210,-209]
**Frame graph.** Single pass, grep clean. A = (ACES display rgb, alpha) read by nothing. Alpha = ridge/edge/cel coverage.
Depth = pass-through. HEAD deterministic; N vs N−1 5.9 % / 2.2 % px (FBM boundary wobble at time·0.2 moves cel filaments).

**Idea Card — Idea 5 "neon tube afterglow" (C read).** A neon tube's gas keeps glowing for a moment after the discharge moves on.
State: A.r = held neon emission e = max(e_now, prev·exp(−dt/0.15 s)), with e_now = ridge·glow + celEdge·glow·0.35 (the two neon
layers HEAD draws); A.g = held hue (hue of whichever was stronger); A.a = band tag + clock. Deficit (held − now) is drawn after
ACES as neonHue(heldHue)·deficit·gain, clamped, writeTexture only. Shows as short glowing trails where the wobbling cel filaments
and Sobel ridges move (and on video wherever edges move); a static edge adds nothing.
§12.1: subject = neon tubing; mechanism = gas afterglow; visible at defaults via the FBM wobble.
Formula admission: none SATURATED.
