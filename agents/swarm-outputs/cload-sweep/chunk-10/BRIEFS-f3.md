# BRIEFS — chunk 10 / fork f3 (written after the WGSL edits, see NOTES-f3)

## neon-topology (band (-169,-168], tag -168.5)
Frame graph (HEAD): readTexture → height/depth field → contour lines (indexed + phantom), quake glow, rim, slope hachures →
emission = neonColor·strength → composite → final_color (already ACES) → acesToneMap again → writeTexture + dataTextureA (same RGBA); depth passthrough. No C read, no ring use.
Idea Card 5 — vector-scope contour persistence: exact `textureLoad(dataTextureC, global_id.xy, 0)`; A = (held emission scalar, clock mod 8, 0, -168.5).
held = max(now, prev·exp(−dt/0.18)), valid only when tag in band and dt ≤ 0.5 s; draw neonColor·(held−now)·0.35 after ACES (display space). Swept contours leave phosphor tails.
Idea Card 6 — tide line: bass-raised sea level floods low depth blue (×0.35) with a cyan shore line; pre-ACES, same as other layers.
§12.1: subject-native (a neon vector display's phosphor), not a full-frame mix; bounded (gain 0.35, held ≤ 4, decay <1/frame); zero-C → trace 0 (frame 1 = HEAD); foreign C rejected by tag.
Formula admission (`upgrades:idea-usage`): exp-decay persistence and smoothstep shoreline; no saturated family named.

## quantum-tunnel-interactive (band (-170,-169], tag -169.5)
Frame graph (HEAD): extraBuffer spring (dead: slots zeroed each frame → center = mouse) → log-z pulse/twist/aberration taps → streak, ridges, pupil → blue mouth glow + click-ring glow →
peak limit → ACES → writeTexture + dataTextureA (same RGBA); depth − glow·0.06.
Idea Card 6 — tunnel-mouth afterglow: exact `textureLoad(dataTextureC, texel, 0)`; A = (held glowEmit, clock, 0, -169.5); τ 0.18 s, gain 0.4 in the glow blue after ACES.
Idea Card 7 — approach Doppler tint: walls near the rim blue-shifted, throat red-shifted, ∝ pulseSpeed·tunnelStrength·0.25, pre-ACES.
§12.1: same as above. Formula admission: no saturated family (linear tint; exp decay).
