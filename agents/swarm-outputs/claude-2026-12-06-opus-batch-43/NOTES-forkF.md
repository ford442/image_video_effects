# Fork F briefs — frame graph first
Routing (src/renderer/webgpu/framePlan.ts compileChain + slotDispatch.resolveSlotDispatchProgram): selecting `*-pass1` resolves the
Tier B chain [pass1, pass2]; both dispatch in ONE slot, same bind group, no copy between; then (if any step reads C) A->C feedback copy.
Pass 2 fully overwrites writeTexture, so pass 1's writeTexture is never visible -> no ACES on pass 1 by design (pass 2 already has
display ACES on writeTexture only). C = A as left by the LAST step of the previous frame.
- aurora-rift(-2): pass1 A = raw (aurora RGB, density); pass2 HEAD ALSO wrote A = echo of its own C, overwriting pass 1's field
  every frame -> C latched at zero forever; proven: chain output with pass1 writing A=0 is byte-identical to HEAD (both files).
  Fix (rescue): pass2 no longer writes A. Revealed field was white-noise confetti (fbm used raw hash2; curl /0.02 FD) -> rescue fbm
  to smooth value noise. Never worked since creation (09c8ff85 pass2 also wrote A) => open call on the new look.
- digital-glitch: pass1 A = raw (displacedUV.xy, intensity, blockSeed); pass2 reads C, does not write A -> alive (1-frame lag).
  Defect: mouse spring state in extraBuffer[133..138] (zeroed every frame; only texel 0 writes, all read -> race).
Ideas: aurora-1 sharp lower border, pulsating aurora patches; aurora-2 black aurora, westward travelling surge;
glitch dropped-DCT flat macroblocks, vertical hold roll. All subject-native, no §12 formula rows. Existing C reads kept (bounded mix<0.6).

## Cost trim (coordinator request)
aurora-rift-pass1: curlNoise fbm 4 -> 3 octaves. Chain timing 384x256x30f, 4 rounds, ms HEAD / HEAD-copy / NEW:
283/161/129, 160/156/187, 149/206/233, 144/189/137 -> min NEW/HEAD 129/144 = 0.90x (control 156/144 = 1.08x); box noisy.
Ideas still visible: no-Idea6 moves 92.8%, no-Idea7 39.6%; no speckle (smooth value-noise curl). Gates 4/4 pass.
