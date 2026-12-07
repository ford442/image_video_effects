# BRIEFS — chunk 9, fork f1 (spectral-rain, mouse-julia-morph)

## spectral-rain (band (-145,-144], tag -144.5)
Frame graph: A stored ACES display RGBA (copy of writeTexture), read by nothing; C unread. Alpha = semantic (drop/head/displace/lum).
Depth = pass-through. Not in multipassRegistry, no nextShader chain. Spring state in extraBuffer[133..137] (engine-zeroed; with a
constant goal every path lands on the goal, so it is dead but deterministic → open call, not a rescue).
- Idea 3 (C read): **wet glass film** — rain on a pane leaves it wet behind each streak; held wetness max(drop, prev·e^(-dt/0.2 s)),
  deficit adds a weaker chromatic split (×0.4) and a faint cool sheen after ACES. Native: water film on glass.
- Idea 4: **drop bead lensing** — the bright head is a water bead lens, pulling the three existing samples back along the fall direction
  (no extra fetch).
§12.1: subject = rain on glass; both ideas are physical behaviour of water on a pane. Formula admission: held-max decay (domain-native).

## mouse-julia-morph (band (-146,-145], tag -145.5)
Frame graph: A stored ACES display RGBA with alpha = normalized escape, read by nothing; C unread. Depth pass-through. No chain.
- Idea 5 (C read): **filament morph trails** — as c morphs the orbit-trap filaments sweep the plane; held trap glow pow(1−trap,3)
  decays τ 0.3 s, deficit drawn as a violet ghost after ACES (gain 0.4). Frozen c → nothing.
- Idea 6: **exterior equipotential lines** — faint ink at whole levels of the smooth escape potential (exterior only).
Rejected: Fatou basin shading via arg(z_final) — interior final z is near-constant, gave a flat lift (50 % px, meanL +0.022).
