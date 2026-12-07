# BRIEFS f3 — chunk 6: chroma-vortex, alucinate-hdr

## chroma-vortex (A.a band (-89,-88], tag -88.5)

**Frame graph.**
- A at HEAD is the pre-ACES swirl colour (rgba32float). Nothing reads it: no registry entry and no nextShader; this shader never reads C.
- writeTexture is ACES display RGBA, with alpha = mix(source alpha, 1, vortex intensity). Depth passes through.
- C = this slot's previous A.

**Idea 5 — vortex core dye streaks (THE READ).**
- Flow visualisation injects dye at a vortex core; a moving core leaves a streak of dye along its path that diffuses away.
- Per texel, the core coverage of the three vortices (a tight core, 0.25 × radius) is held: Q = max(core now, Q_prev·exp(−dt/0.8 s)), in real time from a frame clock.
- Only the deficit Q − core (the streak behind a moving core) is drawn: a spectral dye tint in display space after ACES, on writeTexture only.
- A becomes state: (Q, clock = t mod 8 s, 0, −88.5).
- The orbiting dipole (c2/c3) moves all the time, so the streaks show at defaults. The mouse vortex streaks when the pointer moves.
- Safety:
  - Zero C, a foreign tag or a stale clock (dt > 0.5 s) all read as Q_prev = 0, so frame 1 is HEAD.
  - No colour is reused, so a static frame cannot smear.
  - Gain < 1, so nothing runs away.

**Idea 6 — low-pressure eye.**
- A vortex core is a pressure minimum (the dimple and the darker eye).
- Each core darkens by up to 22% in a small Gaussian eye, weighted by its strength.
- No extra fetch.

**§12.1:** subject = a fluid vortex field over a photo. Both ideas are fluid-dynamics native. Formula admission: no SATURATED entry (no fresnel, beer-lambert, thin-film or domain-twist).

## alucinate-hdr (A.a band (-90,-89], tag -89.5)

**Frame graph.**
- A at HEAD is raw HDR (pre-tonemap) with a = overexposure. Its header says it is unread: no registry entry, no nextShader, nothing in src reads this id's A.
- writeTexture is a premultiplied display colour, alpha = glyph/music strength. Depth passes through.

**Idea 5 — peak-hold markers on the LED ladder (THE READ).**
- Every real spectrum meter has peak-hold: the highest segment a band reached stays lit for ~0.6 s, then falls at a fixed rate.
- Bar i's state lives in A texel (i, 0): (held peak H, clock, hold timer T, −89.5). Each pixel near bar i does one `textureLoad(dataTextureC, (i,0), 0)`.
  - The coord is an offset coord: the bar's state texel.
  - Every pixel recomputes the same H, T from the same inputs, so all agree.
- Update:
  - If now ≥ H_prev, then H = now and T = 0.
  - Otherwise T += dt, and H falls at 0.35 heights/s once T > 0.6 s. All in real time.
- The lit segment containing H, when it sits above the bar, draws in a bright tint of the band colour.
- All other A texels keep HEAD's HDR + overexposure.
- Zero or foreign C means H = the current height, so the marker coincides with the bar top and frame 1 = HEAD.

**Idea 6 — unlit LED segments.**
- A real ladder shows its dark segments faintly.
- The unlit segments above each bar, up to the ladder's full height, glow at 6% of the band colour.
- No fetch.

**§12.1:** subject = a music meter (spectrum glyphs) over a psychedelic warp. Peak-hold and dark segments are meter-native. No SATURATED entry.
