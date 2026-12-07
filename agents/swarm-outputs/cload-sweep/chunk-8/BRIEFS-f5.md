# BRIEFS — chunk 8, fork f5

## pixel-stretch-interactive (band (-133,-132])
**Frame graph.** Single pass, image category. HEAD: A = ACES display RGBA (C not read), writeTexture = same, alpha semantic
(0.85..1, raised where a streak tears), depth passthrough. Not in multipassRegistry; no nextShader chain; nothing else reads A.
**Idea Card — tear inertia (C read).** Subject: pulled, torn pixel streaks. Native temporal behaviour: a pulled streak has mass;
its axis cannot jump. Mechanism: hold the stretch direction per texel in A.rg, relax toward the current direction in real time
(τ 0.2 s, clock in A.b, tag -132.5 in A.a, valid only when dt ≤ 0.5 s and tag in band). Visible when the pointer moves (the axis
is 45 % pointer-driven); converges to HEAD on a still pointer.
**Idea Card — streak grain.** Grain cells stretch ~6 px along the tear axis where the tear is long; isotropic elsewhere.
**Rejected:** streak bloom afterglow (0.1–1.8 % px — bloom barely depends on direction); elastic snap-back of the held tear
length (0 % at defaults, 0.7 % px >4/255 even under loud beats — bass only scales the stretch by 1+0.8·bass).
**§12.1:** no new params; no saturated formulas; no extraBuffer; params byte-exact.

## speed-lines-focus (band (-134,-133])
**Frame graph.** Single pass, artistic. HEAD: A = ACES display RGBA, writeTexture = same, alpha = mix(input alpha, 1, effect),
depth passthrough. Not in multipassRegistry; no chain.
**HEAD defect.** The "spring-damped focus" kept state in extraBuffer[133..137]: the engine zeroes [133..255] every frame
(SHADER_UPGRADE_BATCH §3b), so the spring never ran, and every thread races thread (0,0)'s write → nondeterministic
torn vertical bands where some workgroups centre the burst on (0,0) (proof: two identical HEAD runs differ on 48 % px,
`<S>/c8f5/PROOF-speed-lines-head-race.png`). §3b says to move such state to A → C.
**Idea Card — whip-pan surge (C read).** The spring state lives in A(0,0) = (pos, vel) and A(1,0) = (clock, tag -133.5),
read back as two single-texel loads; every thread integrates the same state (no race). The sprung velocity is the camera
whip: blur strength ×(1+1.2·surge), line contrast ×(1+0.6·surge), surge = 1−exp(−1.5·|v|). Rescues the header's
spring-damped focus at the same time.
**Idea Card — screentone ground.** 45° manga dot grid (5 px cells) on the blurred ground, dots swell with darkness, kept off
the clear focus, ink ×0.12.
