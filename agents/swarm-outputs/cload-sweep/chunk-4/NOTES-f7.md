# NOTES-f7 (chunk 4)

## audio-voronoi-displacement (band (-55,-54])
- C read: Idea 6, elastic dome hysteresis. Held drive H = max(live drive, H_prev·exp(-dt/0.18 s)). The domes inflate at once on bass and relax slowly. Only the sag above live drive is added to bulge and slope.
- Idea 7: lens caustic, a soft lamp focus inside each dome on its far side.
- A packing: A.rg = display RG, A.b = clock (time mod 8), A.a = -54.001 - 0.99·H/3. writeTexture is unchanged (ACES display, HEAD alpha).
- HEAD vs NEW @f40: 20.9% of px >4/255; meanL 0.531→0.545 (the caustic). N vs N-1: 17.0%, against 16.2% for HEAD.
- Isolated read (BEAT=0.5, audio 1,0.2,0.1, NOFB) at the 60 fps step: f34 13.1%, f40 25.6%, f46 20.1%, f52 9.9%. At the 10 fps step, 0.2 s after a beat: 25.1% (was 63% with per-frame decay).
- Zero C and out-of-band seeds (1,0,1,1 and a=1): 0.0% at f1 and f3. An in-band seed changes f1, as it should.
- T600 with audio 1,1,1 and the mouse down: nan 0, meanL 0.639 (HEAD 0.627). With BEAT: 0.627.
- Sweep (four corners): no NaN, meanL 0.35..0.75.
- Timing at 256: 0.91 against copy 0.87. At 384 (7 rounds): 1.17 against copy 1.15. That is about 1.02x the control.
- Gates: 4/4 pass. JSON gets one sentence plus "temporal".

## temporal-decay-multiresolution (band (-56,-55])
- Frame graph: a history ring of 8 layers holds the shader's own writeTexture outputs; head is in extraBuffer[4]. HEAD's "ultra" = the 7-frame ring average, and HEAD never read C.
- C read: Idea 9, recursive ultra band. U is an IIR of the ring-average luma. It rises with τ 0.08 s and falls with τ 0.6..2.4 s (set by Slow Decay), in real time from the A.b clock. U replaces stillL as the stationary mute's target, so the scene remembers where it was bright for 1–2 s after the 0.12 s ring forgets. Zero or out-of-band C seeds U from the ring average, which matches HEAD exactly.
- Idea 10: retinal afterimage. Where U − live luma > 0.03, a complementary tint (max(slowK) − slowK)·0.35·deficit is added before the per-channel max-hold, so the floor of out ≥ live stands.
- A packing: A.rg = display RG, A.b = clock, A.a = -55.001 - 0.99·U. writeTexture alpha is still HEAD's stillL; the ring reads writeTexture, not A.
- Static image (8-layer ring harness): f10 56.6% of px >4/255, a ~0.17 s warm-up while the ring fills. f40 and f120 0.0%, identical to HEAD. N vs N-1: 0.5%, against 0.4% for HEAD.
- FLICK=0.23, STOP=40, isolated read: f44 1.3%, f50 10.4%, f70 9.8%, f100 7.5%, f160 3.8%. The read decays and holds no static smear. It shows as a grey ghost where the wave band crossed the black disc.
- 10 fps step (STOP=30): 25.7% 0.2 s after the stop and 12.2% 1 s after.
- Seeds: zero C and out-of-band (1,0,1,1 and -54.5) give 0.0% at f1 and f3. An in-band -55.5 seed changes f1 by 16% and f3 by 13%.
- T600 with audio 1,1,1, mouse down and flicker: nan 0, meanL 0.520 (HEAD 0.520). At 10 fps: 0.524.
- Sweep: no NaN. One open call: 1,1,0,0 under flicker gives meanL 0.596 against HEAD's 0.557. The added persistence is most visible with high fast/medium decay.
- Timing: the stock 1-layer dummy ring gives 1.13 at 256 and 1.18 at 384, with controls at 1.00 and 0.98. A real 8-layer ring is dominated by ring taps, so the ratio will be lower.
- Gates: 4/4 pass. The JSON gets one sentence; "temporal" was already in features.

## Shared
- The audits rewrite reports/*.json|md, and that is shared with sibling forks. I did not revert them (checkout is forbidden), so the coordinator should restore reports/.
