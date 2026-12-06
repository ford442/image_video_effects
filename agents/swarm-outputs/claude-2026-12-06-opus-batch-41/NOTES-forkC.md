# NOTES fork C
fluid-grid-rgba-fluid: rescues (1) pressure divergence taken of pressure (p == 0 forever; probe dump max|p| = 0.0 on HEAD with pointer+ripples) -> velocity divergence; (2) grid lines sub-pixel -> min 1 px. Ideas 4 tank eigenmodes (audio), 5 pressure-dome relief, 6 Boussinesq buoyancy. A unchanged raw (vel.xy, p, density). No ACES (display-referred <= 1).
  Rest (no pointer, silence, T0=600): only rescue 2 moves 21.5 % px, meanL 0.326 -> 0.307. Exercised (pointer path + 2 ripples + audio .3/.2/.1): 75 % vs HEAD, meanL 0.335 -> 0.321; per idea off: I4 66.5 %, I5 14.6 %, I6 16.4 %; rescues alone 72.4 %.
spec-temporal-path-tracer: Ideas 4 hero-wavelength dispersion (treble widens), 5 Fresnel-Schlick, 6 bass-pumped sky + horizon. A unchanged. No rescues. meanL 0.221 -> 0.262 at bass .3; silence T0=600 0.223 -> 0.216, nan 0.
Timing p25 ratios vs HEAD: fluid 0.99/1.10, PT 0.98/1.08 (control 0.99-1.04). Gates 4/4 each.
