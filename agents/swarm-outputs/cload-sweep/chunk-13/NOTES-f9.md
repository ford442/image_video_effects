# NOTES — chunk 13, fork f9 (nano-assembler, interactive-rgb-split-explosion)
SRC=img, JSON defaults, 256², audio 0.3,0.2,0.1 unless noted. Diffs: px >1/255 (px >4/255).

## nano-assembler — band (-241,-240]
- C read, Idea 5 "re-assembly lag": per-texel `textureLoad(dataTextureC, coord, 0)`. A.g holds the scatter (mouse repel) as
  STATE; held = max(now, prev·exp(−dt/τ)), τ = mix(0.45, 0.12, Rebuild Speed) (0.285 s at default), valid only in band with
  dt ≤ 0.5 s (else snap → no fade-in). The held value replaces the live repel in current_state and the ballistic radial, so
  bots flung by the pointer re-dock behind it. No colour reused → nothing can smear.
- Other idea: none kept. "Cooling weld seams" (held dock heat, ember deficit after ACES) was tried and dropped: weld seams are
  thin and the rebuild pulse is slow, so it moved only 0.3% / 0.1% px >4/255 (60 / 10 fps) even at τ 0.3 s / gain 0.6.
- A packing: (0, held scatter, 0, −240 − 0.99·fract(t/8)). Was ACES display RGBA, read by nothing. writeTexture, alpha, depth = HEAD.
- Rescues: none (two HEAD runs identical; no extraBuffer).
- HEAD vs NEW, still pointer at defaults: 0.0%; frame 1: 0.0%. N vs N−1 = HEAD (21.3% / 13.4%, the rebuild pulse + jitter).
- Read alone (NOFB vs FB), moving pointer: 60 fps step 24.5% (20.0%), meanL 0.589→0.549 (scattered wake);
  10 fps step slow drag (0.125/s) 1.0% (0.1%); 10 fps fast drag (0.8/s) 28.0% (20.5%). Smooth wake, no stepped copies.
- Seeds at frame 3 (magenta, own-band stale, neighbour band, own-band near-zero clock): 0.0%.
- T0=600, audio 1,1,1, pressed moving pointer, ripple: nan 0, meanL 0.615 (HEAD 0.617).
- Sliders min→max (px >4/255): 100 / 91.7 / 35.3 / 51.4%, no NaN. Dead-slider audit PASS.
- Timing (load ~20, noisy): 1.27 at 256 (ctl 1.05), 1.23 at 384 (ctl 1.07).
- Gates: precommit, naga-wasm, dead sliders, extrabuffer — pass. rg count 1.

## interactive-rgb-split-explosion — band (-242,-241]
- C read, Idea 3 "dispersive pointer lag": single texels `textureLoad(dataTextureC, (0,0))` (R.xy, B.xy prism centres) and
  `(1,0)` (tag + clock). R and B centres trail the pointer with exact first-order real-time steps (τ 0.05 / 0.12 s); G stays
  live. Snap to the pointer when the tag is foreign/stale. Geometry only (the tangential prism and the radial split use the
  lagged centres per channel); glow, corona and ripples stay on the live pointer.
- Other idea: none (HEAD is cheap; one idea keeps cost ≈ 1.1x).
- A packing: texel (0,0) = (R.xy, B.xy); every other texel = (displacement alpha, 0, 0, −241 − 0.99·fract(t/8)).
  Was ACES display RGBA, read by nothing. writeTexture, alpha, depth = HEAD.
- Rescues: none (HEAD deterministic, no extraBuffer).
- HEAD vs NEW still pointer: 0.0% (all centres coincide); frame 1 0.0%; N vs N−1 0.0% as HEAD (static at defaults).
- Read alone, moving pointer: 60 fps 80.6% (67.0%), meanAbs 0.041, meanL 0.497→0.495; 10 fps slow drag 47.5% (22.6%);
  10 fps fast drag 71.9% (50.5%). The prism deflection is 1/dist, so moving a centre re-aims the whole pinwheel — broad but
  converges to HEAD within ~0.5 s of the pointer stopping. Smooth (no stepped copies in crops). NOFB = HEAD exactly.
- Seeds at frame 3: all 0.0%.
- T0=600 loud, pressed moving pointer, ripple: nan 0, meanL 0.534 (= HEAD).
- Sliders (px >4/255): 94.6 / 96.0 / 0.0 / 99.0%. Ripple Strength is 0% without clicks — same on HEAD; dead-slider audit PASS.
- Timing (load ~20, noisy): 1.11 at 256 (ctl 1.00), 1.15 at 384 (ctl 1.05).
- Gates: 4/4. rg count 2.

## Open calls
- Both reads are pointer-motion only; HEAD rgb-split is static at defaults, and nano's rebuild pulse is too slow for a decay.
- rgb-split: broad under fast pointer motion (whole pinwheel re-aims), meanL unchanged.
- rgb-split: Ripple Strength inert without clicks (HEAD).
- nano-assembler JSON keeps `feedbackPacking: "A = ACES display RGBA (no persistent sim)."` — now stale (JSON diff limited).
