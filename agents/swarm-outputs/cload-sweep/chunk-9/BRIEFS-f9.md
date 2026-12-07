# BRIEFS — chunk 9, fork f9

## kaleido-portal-interactive (band (-161,-160], tag -160.5)
Frame graph: single pass. HEAD A = raw portal tuple (mask, border, segments/16, alpha), read by nothing (not in multipassRegistry, no nextShader chain). writeTexture = ACES display, alpha = semantic portal alpha, depth = source + mask*0.04. C = last frame's A.
HEAD defect (open call, not rescued): spring centre, dt and click spin phase live in extraBuffer[133..139], which the engine zeroes every frame, so the spring never glides (centre = raw mouse) and the click spin snaps back. Deterministic in the harness (two runs 0.0 %), so per the chunk-8 lesson it is dead state, not a visible race: listed, not fixed.
Idea Card — C read: **lip afterglow trail.** The glowing lip is hot glass; where the portal has just been, the ring keeps a fading cyan afterglow. Held = max(lip glow now, C.r·exp(−dt/0.1 s)), validity = tag in band and 0 < dt ≤ 0.5 s; deficit × borderColor × 0.3 added after ACES. Bounded (held ≤ 1, gain 0.3), cannot darken.
Idea Card — other: **throat shading.** Inside the portal the view darkens up to 14 % toward the rim, so the mandala reads as recessed. Pre-ACES multiply, inside the mask only.

## digital-waves (band (-162,-161], tag -161.5)
Frame graph: single pass. HEAD A = raw diagnostic (wave, depth, ripple, alpha), read by nothing. writeTexture = ACES display.
HEAD defect (RESCUE): spring cursor kept in extraBuffer[133..138]; the engine zeroes it every frame while thread (0,0) rewrote it mid-dispatch, so workgroups saw smoothMouse = (0,0) or the raw mouse. Two identical HEAD runs differ on 0.5 % px (the interaction zone). Fix: spring position/velocity in C texels (0,0)/(1,0); every thread integrates the same previous-frame state (same ω = 9 dynamics, same dt clamp).
Idea Card — C read: **phosphor crest persistence.** CRT phosphor keeps glowing after the beam leaves: each travelling wave crest leaves a short cyan-green afterglow. Held crest = max(smoothstep(0.3,0.9,wave), C.r·exp(−dt/0.15 s)); deficit drawn after ACES at (0.1 + 0.2·intensity). The crests are the effect's own animated layer, so a still photo is not smeared.
Idea Card — other: **cursor bow wake.** The interaction zone stretches behind the cursor along the spring velocity (from C), like a hull's wake; inert when the cursor rests.
