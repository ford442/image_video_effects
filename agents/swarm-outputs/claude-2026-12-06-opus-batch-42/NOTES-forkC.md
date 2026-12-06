# NOTES — fork C
## gen-cybernetic-plasma-orchid-nexus
Kept verbatim: map(), march, all prior Ideas, params, alpha, depth, A packing (ACES display RGBA).
Ideas in diff: Idea 6 pollen dust motes from projected pollinia tip (bass brightens); Idea 7 plasma afterglow — exact
textureLoad(dataTextureC) display-space excess-over-now, decay 0.82, violet tint, gated smoothstep(0.04,0.15) (first
ungated version ratcheted a violet max-envelope haze from march noise — fixed).
Renders (256², 30 frames, dt 1/60): meanL 0.095 → 0.098, ~1.2% px moved at defaults; no NaN. Afterglow subtle at 60 fps (slow spin).
Open call: depth = 1 - t/12 on hit, 0 on miss — inverse of app 0=near convention (HEAD, untouched).
## interactive_neural_swarm
Kept verbatim: topology, all prior Ideas, params, A.a = maxActivation, alpha/depth formulas.
Ideas in diff: Idea 8 astrocyte Ca2+ waves (4 hashed glia, 6 s period, bass widens); Idea 9 GCaMP afterglow — exact C load,
excess-over-now decayed 0.88, re-tinted green, gated smoothstep(0.04,0.15).
Renders: meanL 0.093 → 0.113, 34% px moved (mostly the faint teal glial waves). No NaN.
Gates: precommit/naga 2/2, naga-wasm 2/2. Timing: box load ~70, frameMs not comparable (orchid 1.7→1.5–1.8 s; neural 7.6→6.4 s): unverified.
