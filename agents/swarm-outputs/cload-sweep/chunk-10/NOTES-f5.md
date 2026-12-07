# NOTES — chunk 10 fork f5 (kaleido-scope, cursor-aura). 256 px, SRC=img. Uncommitted.

## kaleido-scope (tag -172.5, band (-173,-172])
- Idea 5 (C read): mirror-edge glint wake. textureLoad(dataTextureC, coord, 0) at the same pixel. Hold max(now, prev*exp(-dt/0.15)), validity is tag + 0<dt<=0.5 s. The deficit is drawn after ACES, warm white, gain 0.35. Held profile is smoothstep(0.16/segments), wider than the drawn seam so the 10 fps step doesn't comb.
- Idea 6: dust specks in the object cell. One hash per 46-grid cell of sampleUV, darken 0.55. Alone: 0.3% px (sparse by design).
- A packing: r = held glint, g = clock mod 8 s, b = 0, a = -172.5.
- HEAD vs NEW at defaults: 10 fps step 10.9% px>1, meanL 0.430->0.432. 60 fps step 24.6%, meanL 0.435->0.444. Moving pointer at 60 fps: 40.2%.
- Read alone (NOFB vs NEW): 10.6% at 10 fps, 24.4% at 60 fps.
- Frame N vs N-1: HEAD 43.8%, NEW 47.2% (the seams turn on their own).
- Zero C: frame 1 differs only by specks (0.4%). SEEDC 1,0,1,1 is out of band and ignored. Stale in-band clock (dt 5.1 s) gives 0.0%. Valid seed (dt 0.1) gives a bounded +0.16 meanL lift, so the read is live.
- T0=600 with audio 1,1,1 and mouse down: nan 0, meanL 0.455->0.462.
- Timing, paired median vs a HEAD copy: 1.29/1.03 and 1.23/0.96 at 256; 1.45/1.16, 1.35/1.08 and 1.39/1.14 at 384. That is about 1.22–1.28x net, borderline. I cut the speck hash from 3 sin calls to 1.

## cursor-aura (tag -173.5, band (-174,-173])
- Idea 3 (C read): aura wake. textureLoad(dataTextureC, texel, 0). Hold mask*min(glow,1) with tau 0.25 s, same validity. The deficit is drawn after ACES in glowColor, gain 0.4.
- Idea 4: outer halo ring at 1.7*radius+0.02, hue offset +0.08, 0.12*intensity, with bass swell. Alone: 8.5% px, meanL +0.002.
- A packing: r = held glow, g = clock, b = 0, a = -173.5.
- Moving pointer at 60 fps: HEAD vs NEW 40.9%, read alone 38.7%, meanL 0.503->0.514. At 10 fps: read alone 11.9%.
- Still pointer at defaults: read alone 0.0% at 60 fps, and 5.1% px>1 / 0% px>4 at 10 fps (the aura's breathing release is slightly lagged).
- Frame N vs N-1: HEAD 20.0%, NEW 31.1% (breath release plus ring).
- Zero C: frame 1 differs only by the ring. Stale seed gives 0. Valid seed gives a bounded lift. T600 loud: nan 0, meanL 0.571->0.572.
- Timing: 1.33/1.15 at 256, 0.88/0.90 at 384, about 1.0–1.15x net.

Gates: precommit, naga-wasm, dead sliders and extrabuffer all PASS for both files.
