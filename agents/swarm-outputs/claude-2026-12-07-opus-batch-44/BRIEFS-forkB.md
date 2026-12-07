# BRIEFS fork B
## complex-exponent-warp (image, distortion)
Frame graph: A = ACES display RGBA (a = distance/depth coverage); writeTexture same; depth passthrough of readDepth. No chain (only listed in src/shader_coordinates.json). C = last frame's A = display colour, HEAD never read it.
Checklist: no defect found (ACES fed max(.,0), audio plasmaBuffer[0], no extraBuffer, time terms periodic).
Idea 8 "Julia-trap phosphor" (C read, §12.9 I peak-hold decay): inside this frame's orbit-trap mask only, max(cur, 0.86·tint·C) on warm C texels, display space. Source picture (may be video) never ghosts outside the trap.
Idea 9 "branch-point eye": z=0 is the branch point of z^w; dark iris + warm rim, radius ∝ |w| (mouse), breathes on bass.
## gen-cyber-organic-void-mycelium-pulsar (generative)
Frame graph: A = ACES display RGBA, alpha = hit/bloom/beam coverage; depth = 1 - t/MAX (NEAR=1: inverted vs app 0=near, HEAD fact, open call, not touched). No chain.
Idea "cytoplasmic streaming": sap beads along each tube axis in the septal qt frame, stopped at walls, bass speeds flow.
Idea "electroplaque phosphor wake" (C read): last frame's bright cyan texels (beam/ring hue) held ×0.88 via max(), display space; camera flight never smears obsidian/fog.
