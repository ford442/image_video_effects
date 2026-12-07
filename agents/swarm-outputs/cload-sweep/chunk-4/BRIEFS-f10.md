# BRIEFS f10 — chunk 4 extras: gen-radiant-chrono-glass-nautilus, ink-dispersion-guided

Written before any WGSL. `upgrades:idea-usage`: none of the formulas below is SATURATED (drying 5, wet-edge 12).

## gen-radiant-chrono-glass-nautilus (A.a band (-61,-60])

**Frame graph.**
- A = ACES display RGBA (same as writeTexture). Alpha = glass coverage (0.3 hit + fresnel + glow). Depth = 1 − t/10 on a hit.
- Single pass. No registry entry; only its own JSON names it. C = this shader's previous A.
- HEAD at the 10 fps step: N vs N−1 is 99.5% px (meanAbs 0.31). The escapement throws the whole spiral forward 4× per second (ticking), so the previous picture is a different geometry. A same-pixel colour hold would ghost the old spiral, so A must hold a subject quantity.

**Idea Card 1 — plasma recombination afterglow (THE READ).**
- Subject: the chambers' interior is a glowing plasma (ray-accumulated `glow`). An ionised gas does not go dark the instant the escapement drop throws its chamber onward: it recombines over a fraction of a second, so each tick leaves a fading violet-blue ghost of the plasma band behind its new position.
- Form: g = 1 − exp(−glow·0.12) (0..1). G = max(g, G_prev·exp(−dt/τ)), τ = 0.12 s in real time, with dt from a frame clock in A.g. Only the deficit (G − g) is drawn, as a violet-blue screen-add after ACES on writeTexture. A carries no trace.
- Packing: A = (G, clock = time mod 8 s, 0, −60.5). History is accepted only for C.a in (−61, −60] with dt ≤ 0.5 s. Zero or foreign C means G_prev = 0, the HEAD picture.
- Bounded: deficit ≤ 1, gain < 1. No colour is reused.

**Idea Card 2 — escapement impact flash.**
- Subject: on each drop the pallet strikes the ratchet teeth (Idea 8). The septum tooth tips flash gold-white for about 30 ms after the landing: exp(−30·beatF) · smoothstep(0.75, 1, toothSaw), on septum hits only.

§12.1:
- Native: the plasma and the escapement are both this shader's own subjects.
- Visible at defaults: yes, ticks run 4 times a second.
- No new params.

## ink-dispersion-guided (A.a band (-62,-61])

**Frame graph.**
- A = ACES display RGBA (ink colour, ink coverage α). writeTexture is the same. Depth = (ink α, 0, 0, ink α).
- Single pass (no registry entry, no chain). C = this shader's previous A.
- Static photo: N vs N−1 is 0.0%. The read must keep a still photo exactly HEAD.

**Idea Card 1 — wet-ink dry-down (THE READ).**
- Subject: fresh ink on paper is darker and slightly glossy while wet, then dries lighter over about half a second (printmakers call it dry-down). Wherever the ink coverage rises over last frame's (a dot grows, a line moves in under video, a ripple or the pointer moves the guided filter), the new ink lands wet and dries.
- Form: laid = max(inkα − C.cov, 0); W = max(smoothstep(0.04, 0.25, laid), W_prev·exp(−dt/0.45 s)). Display: darken by up to 30%·W·inkα with a slight cool shift, after ACES, on writeTexture.
- Packing: A = (ink α as coverage, W, clock = time mod 8, −61.5); writeTexture keeps the display colour and alpha.
- Zero or foreign C: W = 0 and prev coverage = current (nothing is "laid"), so frame 1 is HEAD with no wet fade-in.
- Static photo: laid = 0, so W stays 0 and nothing changes.

**Idea Card 2 — dot gain.**
- Subject: printed halftone dots spread as the ink soaks into the paper. Midtone dots grow most, and the shadows fill in.
- Form: dotRadius += 0.12·dotRadius·(1 − dotRadius/0.7)·(0.5 + inkDensity) (classic midtone-peaked gain).

§12.1:
- Native: drying and dot gain are both properties of ink on paper.
- The read needs a changing image. With the stock still photo it is 0% by design. It is measured with a moving disc or the pointer.
