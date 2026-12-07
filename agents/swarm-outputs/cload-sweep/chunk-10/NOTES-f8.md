# NOTES — f8 (chunk 10)
Size 256 unless noted; diffs are px>1/255 (px>4/255).

gen-liquid-metal-chrono-flora (0.8,1.0,0.5,0.7):
- HEAD vs NEW @40f/4.0s: 11.5% (6.6%), meanL 0.156→0.158. Frame 1: 0.4%.
- N vs N−1: HEAD 28.3%, NEW 30.3% (the shader animates).
- C read alone (NOFB vs FB): 60 fps step 15.5% (8.9%); 10 fps step 11.1% (6.4%).
- SEEDC=1,0,1,1 @f3: 0.0% (out-of-band tag rejected). T0=600 + audio 1,1,1 + mouse down: nan 0, meanL 0.171.
- Timing NEW/HEAD vs control copy/HEAD: 256 0.99 vs 0.81 (noisy); 384 1.12 vs 0.83.

pixel-focus (0.5,0.2,0.5,0, SRC=img):
- HEAD vs NEW at defaults, still pointer: 0.0%. Converges to HEAD; default cells are about 1 px at 256².
- C read alone, MPATH moving: default block size 60 fps 8.6% (0.5%), 10 fps 2.3% (0.2%); block 0.9 at 60 fps 18.6% (4.8%).
- Screen-door at block 1.0 @384: 35.8% (28.7%), meanL 0.505→0.490.
- SEEDC: 0.0%. T0=600 + loud audio: nan 0.
- Timing NEW/HEAD vs control copy/HEAD: 256 0.90 vs 0.92; 384 1.11 vs 0.95 (6 rounds).

Gates: precommit 2/2, naga-wasm pass, dead-sliders 0, audit:extrabuffer PASS.
Open calls: flora keeps HEAD's alpha = 0.04 background and depth = t/20 (no change). pixel-focus alpha now uses the held focus (intended: re-binned cells keep the pool alpha while they fade).
