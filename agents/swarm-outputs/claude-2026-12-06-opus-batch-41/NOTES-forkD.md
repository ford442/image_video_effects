# NOTES fork D
hybrid-sdf-plasma: Idea 6 press slur (bass), Idea 7 mechanical ghosting (mid, +1 readTexture tap). No A/C; ACES no (display-referred print <= 1).
 Default diff vs HEAD 29.7% px, meanL 0.255->0.255; slur alone 20.7%, ghost alone 14.5%; audio(1,1,0) moves 21%. NaN 0 incl t=600 extremes. Timing ~1.0-1.1x (noisy box, control 0.8-1.4).
ink-dispersion-guided: Idea 5 coffee-ring wet dots (bass -> feather), Idea 6 capillary wick (treble -> reach). Rescue: reversed smoothstep in pointer vignette (no-op on SwiftShader).
 A = display copy unchanged; no C read; ACES no. Default diff 53.1%, meanL 0.259->0.247; ring alone 49.6%, wick alone 5.5%; audio(1,0,1) 56.6%. Timing 0.84x (1 round).
Open calls: ink-dispersion posterize floor(c*L)/L never reaches white (same bug hybrid rescued); Idea-3 comment claims depth 1=near.
Gates: precommit, naga-wasm, dead-sliders, extrabuffer all pass both files.
