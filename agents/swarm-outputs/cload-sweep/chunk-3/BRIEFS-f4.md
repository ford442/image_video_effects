# BRIEFS — fork f4 (opus/cload-sweep-3): neural-raymarcher, gen-raptor-mini-flow

## neural-raymarcher (advanced-hybrid, image input)
**Frame graph.**
- A = `display`: ACES display RGB, with a = the volumetric alpha. writeTexture gets the same values.
- Depth = baseDepth (the marched average of the input depth).
- No other shader chains into or out of this one: `multipassRegistry` has 0 hits.
- C is not read at HEAD.
- Alpha meaning: volumetric coverage. The present pass ignores it, and writeTexture keeps it unchanged.

**Idea card: calcium-indicator afterglow (THE READ).**
- **What:** a slow green fluorescence (GCaMP-style calcium imaging) that each action-potential front loads into the shell it fires through. It builds while the spike passes and decays after it, so it lags behind the warm front.
- **State:** F is a per-pixel scalar stored in A.a as −26 − 0.49·F, with F in [0, 2]. This uses band (−27, −26]. A zero C, or a foreign alpha in [0, 1], reads as F = 0.
- **Update:** F = clamp(F_prev·0.93 + 0.30·AP, 0, 2), where AP is the actionPotential term.
- **Why it can't smear the photo:** the history is a scalar on the emissive layer, so no picture colour is carried.
- **Stability:**
  - It is bounded: gain < 1, and F is clamped.
  - No reprojection is needed, because the image is static and the fronts move in phase. So there is no low-fps smear.
- **Display:** added after ACES, in display space, to writeTexture only.
- **Formula family:** none of the SATURATED ones. It is a leaky integrator, domain-native (calcium imaging).

**Idea card: synaptic vesicle quanta.**
- Hashed 3-px cells pop as tiny bright points only inside the firing front at depth creases (spike × membrane). They read as quantal transmitter release where the front meets a boundary.
- It is stateless: one hash per pixel.

**§12.1 answers.** The subject is a neural tunnel with spike fronts. The temporal idea is native, because calcium imaging is how neural activity is actually seen. The picture stays the input photo; only the emissive layer persists.

## gen-raptor-mini-flow (advanced-hybrid; reads readTexture for the structure tensor)
**Frame graph.**
- A = `display`: ACES display RGB, with a = coverage/glow alpha. writeTexture gets the same values.
- Depth is passed through.
- No chain.
- C is not read at HEAD.

**Idea card: pounce dust (THE READ).**
- **What:** the hind feet kick up dust where each raptor launches its lunge. The dust hangs in place and settles: D = max(kick·grain, D_prev·0.94).
- **State:** D in [0, 1] is stored in A.a as −26 − 0.98·D, band (−27, −26].
- **Display:** a warm tan haze over the ground (not over bodies), in display space after ACES, scaled by D·0.6.
- **Why it doesn't smear:** the history is a scalar density at a fixed place, with no reprojection, so a static frame does not smear. Animals that crouch and rest raise no dust.
- **Stability:** bounded, with gain 0.94.

**Idea card: leap shadow.**
- A soft ground shadow sits under each body. It separates from the body and shrinks while the animal is airborne mid-pounce (burst), and darkens the ground under it.
- One extra length() per animal.
