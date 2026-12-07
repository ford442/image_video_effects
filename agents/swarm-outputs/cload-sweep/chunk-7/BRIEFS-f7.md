# BRIEFS — chunk 7, fork f7 (gen-solar-wind-ribbons, temporal-slit-scan)

## gen-solar-wind-ribbons — band (-117,-116]
Frame graph:
- HEAD A held the ACES display RGBA (the same as writeTexture). Alpha = luma*0.9 + streak*0.1. Depth = radial falloff.
- Nothing chains into or out of this shader: no nextShader, not in multipassRegistry, C was never read.

Idea card:
- **C read: oxygen green-line afterglow.** Aurora is O(1S) relaxing at 557.7 nm with a ~0.7 s lifetime. A.r holds the excitation (sum of core masks, clamped to 1) with a real-time exp(-dt/0.7) hold. Only the deficit is drawn, as a green wake behind moving sheets.
- **Red-line afterglow.** O(1D) at 630 nm lives longer (τ 2.2 s on screen) but is quenched in dense plasma. It is re-excited only by excite², held in A.g, and drawn only where it exceeds the green hold.
- **New A layout:** (heldG, heldR, clock = t mod 8, tag -116.5).
- **Formula admission:** an exp hold with a max() deficit, the same as chunks 4–6. Domain-native (auroral line lifetimes).

## temporal-slit-scan — band (-118,-117]
Frame graph:
- **binding 13 holds the effect's own output, not the input.** frame.ts copies blitReadTex into ring layer `head` after dispatch. For a single slot, blitReadTex is writeTex: this shader's own ACES display output.
- **HEAD's slit is therefore a self-recursion.** Column x at age a reads its own output from a frames ago, which itself read age a.
  - Columns past ~2 frames of age never see the live input.
  - On a real 8-layer ring (harness copy `agents/mr_render_c7f7.mjs`, RING=8) the left ~2/3 of the frame stays black forever (zero-initialised ring); otherwise it freezes.
  - History is also re-ACESed every lap.
  - The stock harness's 1-layer ring hides all of this.
- HEAD A = writeTexture = ACES display RGBA; C was unread.

Plan:
- **Rescue:** taps are in display space (age 0 = aces(current), no final ACES), plus a leaky refresh. Each aged column takes 0.35 × smoothstep(ageF) of the live frame.
  - Still content converges to the input.
  - Motion keeps decaying echoes.
  - In the stock 1-layer harness the result is bit-identical to HEAD.
- **C read: long-exposure light trails.** A.rgb holds the highlight excess above a 0.55 display knee, with a real-time exp(-dt/0.35) hold. Only the deficit is drawn.
  - A.a = -117 - clock/8 × 0.999, a clock in this shader's band.
  - writeTexture keeps HEAD's alpha.
- **Harris-shutter channel stagger.** The red/blue weights of the two exposure taps lean ±0.15 toward the younger/older tap.
  - Still content stays neutral.
  - No extra fetches.
