# BRIEFS — chunk 10, fork f6 (virtual-lens, signal-modulation)

## virtual-lens (band (-175,-174], tag -174.5 family: a = -174 − 0.99·fract(t/8))
**Frame graph.** Single pass, image effect. HEAD writes ACES display RGBA to writeTexture AND an identical copy to A; nothing
reads A (C unread; not in multipassRegistry; no nextShader/prevShader references). Alpha = lens edge falloff × Fresnel ×
depth attenuation (semantic). Depth: passthrough of readDepth (0 = near).

**Idea Card — Idea 5 "hand-held loupe drag" (C read).** A hand lens has mass: the glass trails the cursor instead of
teleporting. Uniform state (held lens centre xy) is written to every texel of A and read once from C at (0,0). Real-time
first-order lag τ 0.1 s, valid only with the tag in band and dt ≤ 0.5 s; invalid/stale state snaps to the cursor (no fade-in,
a foreign C cannot latch). No colour history: geometry only, so a still photo cannot smear and a still cursor converges to HEAD.
**Idea 6 "focus hunting" (same state, A.z).** After the glass arrives, the focal plane eases to the depth now under its centre
(τ 0.3 s) — the familiar "focus pull" of a hand-held magnifier — instead of snapping. Drives HEAD's existing defocus disc.

§12.1: native to the subject (a hand-held optic); not a generic mix; bounded (mix of two in-range values, gain < 1); no
strobe; no runaway; zero-C → snap. Cost: one texel load + one existing depth sample moved; expected ≈1.0x.
Formula admission: first-order exponential lag on a uniform state (domain-native for an optic held by hand). Springs are
on the saturated list, so no spring.

## signal-modulation (band (-176,-175], a = -175 − 0.99·fract(t/8))
**Frame graph.** Single pass, image effect. HEAD writes ACES display RGBA to writeTexture and the same to A; nothing reads A.
Alpha semantic (signal/band), depth = source depth + signal·0.04. Spring cursor in extraBuffer[133..138] is zeroed every frame:
thread (0,0) always sees [138] = 0 and writes springPos = mouse, so every workgroup sees the mouse (deterministic; checked by
two HEAD renders) → dead spring, open call, not a rescue.

**Idea Card — Idea 3 "phosphor persistence" (C read).** An oscilloscope trace is drawn on a P31 phosphor that keeps glowing
after the beam leaves. Per-texel C read of the held trace intensity (A.r, state), held = max(now, prev·exp(−dt/0.15 s)), valid
only with the tag in band and dt ≤ 0.5 s. Only the deficit (held − now) is drawn, after ACES, in phosphor green, so the moving
carrier leaves a short fading wake; a still trace adds nothing; the photo is never held.
**Idea 4 "beam writing-rate intensity".** On a real scope the beam sweeps at constant horizontal speed, so steep slopes are
written faster and look dimmer, flats brighter: glow × f(1/√(1 + slope²)), slope from the analytic d(wave)/dx. No new fetch.

§12.1: native (scope phosphor / CRT beam physics); bounded; no strobe (real-time τ); zero-C → nothing held, no fade-in.
Formula admission: phosphor exponential decay (domain-native), analytic derivative.
