# BRIEFS fork D

## gen-ethereal-cyber-aurora-mantis-shrine (generative)
Frame graph: A = ACES display RGB (aces(max(col,0)*1.25)) + semantic alpha (hit = 1.0, sky/mist = 0.18..1 by glow). Same value in
writeTexture. Depth = 1 - d/MAX for hits (near = high: reversed vs app 0=near; left as-is, open call). Not in any chain
(grep shader_definitions: only its own JSON). C = previous A in the same slot (display colour). HEAD reads no C.
Idea card:
- Idea 8: bioluminescent pulse afterglow (C read). The heartbeat light (ring, heart flash, filaments) is bioluminescent: where the
  body was lit cyan last frame and is darker now, it keeps 0.86x the excess (display space), so the ring leaves a fading wake and
  the heart flash lingers. Gates: prev.a > 0.99 (only our opaque hit texels; zero C has a=0 -> no-op), current pixel is a hit, prev
  must be cyan-dominant (g,b over r). out = cur + 0.86*max(prev-cur,0)*mask <= max(cur,prev) -> bounded, no runaway; foreign C
  needs alpha 1 and cyan to latch and decays geometrically. No HDR feedback.
- Idea 9: lotus vein conduits. The filaments plug into the lotus; thin radial/arched veins on each petal (shading only, mat 3)
  carry a faint cyan glow that flares when the heartbeat ring passes (reuses beatRing). No atan seam: angular term uses integer
  multiples of the azimuth.
§12.1: (1) subject = cyber-mantis heart light running into a lotus; (2) motion native = ring travelling outward; (3) the C read
lives only on the lit body; (6) reject: generic trails / full-frame mix. Formula rows: none (§12.9 I "chroma-preserving decay" in
spirit, 1 row).

## parallax_depth_layers (image, artistic)
Frame graph: A = acesToneMap display RGB + volumetric alpha (>= ~0.16 always), mirror of writeTexture. Depth = baseDepth (0=near).
Not in any chain. C = previous A (display).
Idea card:
- Idea 11: dolly shutter streak (C read). The rostrum camera's shutter is open while the dolly pushes in, so where the picture
  changed since last frame (motion mask |cur-prev|) the nearer cels (zoom fastest) carry a radial streak: history sampled one step
  back toward the vanishing point (textureLoad at px - (px-centre)*0.04, clamped), clamped to cur +-0.2 (history clamp, §12.9 I), mixed
  <= 0.5. Gate prev.a > 0.1 (zero C -> no-op). Static image regions with no change: mask 0 -> untouched.
- Idea 12: dust on the top glass. The top multiplane pane carries sparse dust specks and lint that sit still on screen (the glass
  does not dolly); near the head lamp they catch light (bright), away from it they read as faint dark silhouettes.
