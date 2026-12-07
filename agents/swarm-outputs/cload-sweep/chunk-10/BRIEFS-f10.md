# BRIEFS f10 — focal-pixelate, black-hole
## Frame graph
- Both: single pass, image effects, not in any chain (no nextShader, no registry entry). ACES inside; writeTexture alpha + depth unchanged from HEAD.
- focal-pixelate: HEAD A = ACES display mirror, unread. NEW A = uniform AF state (focusX, focusY, time mod 8, tag -182.5); C read at texel (0,0).
- black-hole: HEAD A = scalar fields, unread. NEW A = (held horizon occupancy, time mod 8, 0, tag -183.5); C read per texel.
## Idea cards
- focal-pixelate / autofocus servo lag (C read): focus point eases to pointer, first-order tau 0.15 s real time; invalid/stale (>0.5 s) snaps.
- focal-pixelate / focus hunt narrowing: in-focus radius shrinks up to 50% with remaining servo lag, reopens on lock.
- black-hole / frozen-star afterimage (C read): occupancy held max(now, prev*exp(-dt/0.3)); deficit dims display after ACES, green/blue first (reddens).
- black-hole / relativistic Doppler beaming: disk glow x (1+0.3cos)^3/1.135, blue-shifted approaching side, red-shifted receding.
## idea-usage
- `npm run -s upgrades:idea-usage`: none of the four names collide with existing ideas.
