# BRIEFS fork A
## gen-aethereal-ferrofluid-chrono-core (generative)
Frame graph: A = writeTexture = ACES display RGBA, a = coverage(hit)/seam halo(bg). Depth = 1-t/FAR ("near = 1", see open call). No chain. C = last A (display).
Idea 10 "amber strike afterglow" (C read, §12.9 I peak-hold decay): warm bright prev texels (lit tick, strike droplet) held ×0.8 with a cooling-to-red tint, max() in display space. Static = no-op; zero-C = no-op; gain<1.
Idea 11 "dipole field lines in the void": background filings on r = k·sin²θ (k = r³/x²), bass breathes phase. Native: the core is a magnet.
## fabric-zipper (interactive-mouse, image input)
Frame graph: A = writeTexture = ACES display RGBA, a = fabric/metal transmission alpha. Depth passthrough. No chain.
Idea 10 "pressed slider track": slider-wide band below the slider along the closed chain: twill grooves filled + glossy sheen, relaxes over ~0.3 H.
Idea 11 "slider glint streak" (C read, peak-hold): bright near-neutral prev texels (steel dome/tab speculars) held ×0.72, only where mask<1 (never over the revealed image, so video never ghosts).
