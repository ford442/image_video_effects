# BRIEFS f1 (chunk 7)
## fractal-noise-dissolve (band (-105,-104])
Frame graph (HEAD): A = ACES display RGBA (same as writeTexture), C unread; alpha = mask/edge coverage; depth = depth + edge lift.
No chain or nextShader (grep: none). NEW: A holds STATE (r held burn heat, g clock mod 8 s, b soot, a -104.5); writeTexture unchanged in role.
Idea Card: smouldering wake (C read): burnt paper does not un-burn; held heat = max(burnt, C.r*exp(-dt/0.4)); draw deficit only
(char darkening + cooling ember red), post-ACES. Static pointer → deficit 0 → no smear. Validity: tag + dt ≤ 0.5 s.
Idea Card: rising soot (C read, advected): soot = max(edge source, mean of C.b at (x±1, y+rise))*exp(-dt/0.45), rise = dt*0.25*H px; stains paper only.
§12.1: subject = burning paper; temporal behaviour native (char persistence, smoke rise). Formula admission: exp decay + max hold, domain-native.
## holographic_interference (band (-106,-105])
Frame graph (HEAD): generative; A = ACES display RGBA + semantic alpha (contrast*speckle*depth), C unread; depth passthrough; no chain.
NEW: A = STATE (r reference object phase fract(φ/TAU), g clock, b 0, a -105.5); writeTexture unchanged in role.
Idea Card: live double-exposure interferogram (C read): reference exposure of the object wave relaxes toward live (τ 0.2 s); lag Δφ shows
cos fringes (×3 fringe multiplication, seam-free at ±0.5 turn); still object → Δφ = 0 → untouched.
Idea Card: time-average Bessel washout: fringe visibility × J0(k·a), a = bass*0.012 (vibrating plate). Silence → J0(0)=1.
