# NOTES — fork B
## gen-sentient-aether-plasma-nebula-moth
Kept verbatim: SDF, camera, storm/wake/tracks, all prior ideas, params. A packing: ACES display RGBA (unchanged); alpha unchanged.
Ideas in diff: Idea 10 imbricated scale rows (wing branch, after base wing colour); Idea 11 shed scale-dust afterglow
(after acesToneMap: textureLoad(dataTextureC, coord, 0), k = 0.5 + 0.2*TimeRift, fixed per-texel grain, void-only gate, max-blend).
Proof: frame-1 render meanL 0.151 = HEAD (zero C start is clean); 40 frames/4 s harness shows faint ghost wing strokes in
the void (harness runs ~10 fps so the trail is longer than in-app at 60 fps). No NaN.
Open call: depth is 1=near on hit (app convention 0=near) — untouched.
## gen-prismatic-cyber-auroral-manta-swarm
Kept verbatim: map/sdf_manta, aurora volume, all prior ideas, params, the in-shader pow(1/2.2).
Rescue: rd.y = uv.y (was -uv.y) and breach rings use 1-uv01.y — formation was upside down / pointer mirrored in Generative mode.
Default picture changes (vertical flip): 20% pixels moved vs HEAD at 256², meanL unchanged 0.092.
Ideas in diff: Idea 11 terminal mouth gape (dark slot + glowing filter plates, wider with feed); Idea 12 dinoflagellate wake
glow (per-channel lag 0.45/0.72/0.8 on non-manta texels, max-blend, display space). Read moves 14% px vs no-read; meanL 0.092→0.110.
Open calls: time = config.x*(0.2+speed) jumps when Speed moves; second gamma encode after ACES.
Unverified: mouth too small to confirm at 256² harness size; timing not measured (box shared with 4 forks).
