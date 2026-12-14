# Notes: gen-abyssal-chrono-coral re-upgrade (2026-12-14)

Card: `BRIEFS-abyssal-chrono-coral.md`. Three rescues and two ideas; saved params byte-exact; the JSON only gained words in `description`.

## Rescues (verified on HEAD)
1. Time x audio. Share of pixels moving more than 0.05 for a 0.01 step, 128 px (bass / mids / treble / press):
   HEAD t = 40: 99.9 / 97.4 / 76.7 / 100; t = 600: 99.4 / 95.5 / 81.3 / 100; t = 1200: 100 / 99.9 / 93.6 / 100.
   New t = 40: 26.5 / 43.2 / 9.0 / 90; t = 600: 38.4 / 45.0 / 17.0 / 87.6; t = 1200: 29.3 / 41.7 / 16.6 / 87.4.
   HEAD's response is the whole reef jumping; the new one is the reef's own designed audio pulse (branch radius, glow) and no longer grows with uptime.
   With audio at zero the camera path is unchanged: mean brightness at t = 3, 10, 30, 60, 120, 240, 600, 1200 matches HEAD to within 0.006.
2. Pointer and click y: with the cursor at (0.62, 0.40) HEAD drew the well at about (0.62, 0.60); the new well sits on the cursor.
3. Flat frames: sampling t = 1 to 600 every 6 s with no audio, 12 of 100 HEAD frames were one flat colour (stdL < 0.06; the camera inside solid
   coral, every ray hitting at t = 0). New: 0 of 100; the ray walks out of the solid (step -d + 0.05) and the camera passes through the branch.

## Ideas
- 6, lensing: `lensUV = m + theta (1 - thetaE^2 / (|theta|^2 + 0.06 thetaE^2))`, thetaE = 0.9 x the dilation strength. At the default slider
  the reef bends gently around the well; at max it is a wide ring with arcs and an inverted inner image. Its share of pixels (more than 0.1):
  58 % at the default slider, 82 to 89 % at 0.8. Time Dilation's slider sweep rose from 34.5 % to 95.4 % of pixels.
- 7, spawning: four layers, cells hashed per layer, beads with a soft halo, fade in and out over each layer's 6 s rise; drawn only where the layer
  is in front of the reef hit. Visible as glowing orange and pink beads in open water and a few in front of the reef.

## Proof (160 px, defaults 0.5 / 4 / 1 / 0.2, audio 0.3 / 0.2 / 0.1)
- Slider sweeps, min to max at t = 600 (% of pixels moving more than 0.02): density 100, complexity 100, bioluminescence 98.4, time dilation 95.4.
- nan = 0 at t = 600 and 1200 with defaults and a held click, all sliders and audio at max, and all at min with no audio.

## Cost (lavapipe, CPU, 160 px, 12 times spread over t = 17 to 1000, with audio)
Mean 1.27x HEAD. With the inside-walk turned off the edit is 0.85x HEAD (the audio rescue removed work), so the whole rise comes from rescue 3:
HEAD's flat frames were cheap because every ray stopped at once; those frames now draw the reef. The ideas themselves cost nothing measurable.
CPU-rendered, not a real-GPU reference.

## Open, not changed
- The A trail (`mix(prev * 0.94, col, 0.3)`) is written every frame but `writeTexture` shows `col`, so the trail is never seen.
- The held press still doubles the dilation inside the well and grows the nodes, as designed; it moves most pixels on press.
