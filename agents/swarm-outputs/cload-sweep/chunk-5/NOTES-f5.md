# NOTES f5 — chunk 5: selective-color, lighthouse-reveal

All renders: 256², SRC=img, JSON defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 unless stated.

## selective-color (band (-73,-72], tag -72.5)

**Idea 7, the read: hand-tint wash lingers.**
- Same-texel `textureLoad(dataTextureC, gid, 0)` of STATE.
- A = (held island coverage H, frame clock = t mod 8 s, held hue-window tint K, -72.5). Both holds use max(now, prev·exp(-dt/0.35 s)) in real time and are valid only for an in-band tag with dt ≤ 0.5 s.
- The lingering wash (0.75·held − now) re-weights THIS frame's tint path (`selective`) and the island mix. No colour is reused from C.

**Idea 8: watercolour tide line.** A thin pigment-darkening rim on the fading band, smoothstep(0.06..0.28) of the linger.

**Change from BRIEFS.**
- At defaults, HEAD's polar-sector mask is ~1 almost everywhere: 99.2% of pixels are "island", and voroMask alone is only 51%. A coverage-only hold therefore showed 0%.
- I added the hue-window tint K (the pointer-keyed colour window), which is what visibly changes when the pointer moves.

**A packing.** A was display RGBA (unread) and is now state. writeTexture's packing and alpha, and depth, are unchanged.

**Measurements.**

| Check | Result |
|---|---|
| HEAD vs NEW, still pointer | 0.0% (a still frame is exactly HEAD) |
| Frame N vs N−1 | 0.1%, same as HEAD (the grain) |
| Read isolated (NOFB vs FB), pointer drag MPATH 0.2,0.3 → 0.8,0.7, 60 fps step | 36.0% px>4, meanL 0.524 → 0.513 |
| Same at 10 fps step | 5.1% |
| Zero C at frame 1 | 0.0% |
| Seeds (magenta, warm, stale clock) | 0.0% vs no seed |
| Forged in-band seed with valid clock | 0.0% px>4 at frame 3; 0.0% at frame 10 |
| T600, loud, mouse down | meanL 0.521 → 0.521, NaN 0 |
| Sliders min → max | 0.3 / 2.3 / 0.6 / 0.3% (HEAD p2 = 0.6%: HEAD's weak sliders, see open calls) |
| Dead sliders | PASS |

On the drag, the diff is a soft lingering tint plus the tide-line rim around where the key hue was.

**Timing (box load ~27 on 4 cores, very noisy).** Paired median at 20 rounds: 0.91 (control 1.06) at 256; 1.30 (control 1.03) at 384. Earlier 10-round runs gave controls of 1.77 and 1.37. The new work is one textureLoad plus ~20 ALU ops on a shader with 5-octave fbm and 12+ taps. Coordinator please re-time.

## lighthouse-reveal (band (-74,-73], tag -73.5)

**Idea 5, the read: scotopic afterimage (Purkinje).**
- Same-texel textureLoad of STATE: A = (held reveal R, clock, 0, -73.5).
- R = max(mask·revealPulse, R_prev·exp(-dt/0.4 s)) in real time.
- Only the deficit is drawn: a cool rod-luma lift of THIS frame's texColour, gain 0.45·(1 − 0.55·ambient), before ACES. That is not C colour into HDR: C holds a scalar state, as with obsidian in chunk 3.
- Zero or foreign C gives R = mask, which is HEAD.

**Idea 6: drizzle glints in the shaft.** One hashed droplet per cell on a 22-cell grid that drifts and falls, lit by sqrt(angle_mask)·radial·shaftTrans and × min(swing, 2). It is visible as sparkle points on the shaft fringe (the core is clipped white).

**A packing.** A was display RGB + coverage (unread) and is now state. writeTexture (straight RGB, coverage alpha) and depth are unchanged.

**Measurements.**

| Check | Result |
|---|---|
| HEAD vs NEW @40 | 20.2% px>4, meanL 0.454 → 0.465 |
| Read isolated, 60 fps step | 20.0%: a smooth fading wake behind the beam |
| Read isolated, 10 fps step | 20.0% |
| Glints alone | 0.2% |
| Frame N vs N−1 | 95.1% vs HEAD 95.0% (the beam sweeps at 2 rad/s) |
| Frame 1 | 0.2% (glints) |
| Seeds (magenta, warm, stale clock) | 0.0% |
| Forged in-band seed with valid clock | 76% at f3, 17% at f10 (1 s), decaying with τ 0.4 s, no latch |
| T600, loud, mouse down | meanL 0.409 → 0.419, NaN 0 (bounded: deficit ≤ 1, gain 0.45) |
| Sliders | 93 / 72 / 14 / 91% px |
| Dead sliders | PASS |

At the 10 fps step the beam itself jumps 11° per frame, so the wake shows faint wedge edges, one per frame. They are visible in the ×4 diff and hard to see in the picture.

**Timing (very noisy).** Paired median 1.02 (control 1.08) at 256, 20 rounds. At 384: 1.35 (control 1.12) at 20 rounds, and 1.18 (control 1.10) at 30 rounds. Coordinator please re-time.

## Gates
precommit 2/2, naga-wasm 2/2, dead sliders PASS, extrabuffer PASS. rg `textureLoad(dataTextureC` = 1 per file.

## JSON
- selective-color: one description sentence. It already had `temporal`.
- lighthouse-reveal: one sentence, plus `temporal`.
- Params byte-exact.

## Open calls (not fixed)
- selective-color, HEAD: the polar-sector mask is ~1 nearly everywhere at defaults, so the islands cover ~99% of the frame and Radius, Desat. Strength and Mask Feather barely move the picture (0.3–0.6% px). The read is invisible with a still pointer (by design).
- lighthouse-reveal: the 10 fps wedge edges described above, and HEAD's in-shader dither at 23·time.
- Both: reports/ were rewritten by the gates and left for the coordinator.
