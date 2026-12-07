# NOTES — chunk 10 / fork f3 (256², SRC=img, JSON defaults; scratch <S>/c10f3/)

## neon-topology
- Ideas added: vector-scope contour persistence (C read), tide line. A packing = state (held, clock, 0, -168.5).
- HEAD vs NEW defaults: 1.7 %/1.6 % px (>1/>4), meanL 0.485→0.488 (all tide line). Zero-C frame 1 = HEAD 0.0 %. SEEDC f3 vs none 0.0 %.
- Read alone (NOFB vs normal, MPATH): 60 fps 54.5 %/36.5 %, meanL 0.484→0.498; 10 fps 8.3 %/3.4 %.
- N vs N-1 (MPATH): HEAD 11.4/2.9 %, NEW 15.0/3.2 %. T0=600 + loud 1,1,1 + down: H→N 6.0/5.4 %, meanL 0.509→0.510, bounded, no NaN.
- Sliders (min→max, >4/255): 98.2 / 95.5 / 44.6 / 94.9 %. Timing paired-median 1.10 (copy control 0.94). Gates 4/4.
- Open: HEAD double ACES (final_color already tone-mapped, then acesToneMap on write) left as is.

## quantum-tunnel-interactive
- Ideas added: tunnel-mouth afterglow (C read), approach Doppler tint. A packing = state (held, clock, 0, -169.5).
- HEAD vs NEW defaults: 45.3 %/0.0 % px, meanL 0.497→0.496 (Doppler tint; at pulse=1 it is 55 % >4/255). Zero-C f1 >4/255 0.0 %. SEEDC 0.0 %.
- Read alone with MPATH: 60 fps 6.4 %/3.3 %; 10 fps 0.5 %/0.0 %. RIPPLES read alone 0 % (harness ripples have fixed age so rings are static; in the app they expand and leave a trail).
- N vs N-1 identical to HEAD (82.1/44.0 %). T0=600 + loud: 70.4 %/2.9 %, meanL 0.501→0.502, no NaN.
- Sliders: 97.1 / 86.7 / 95.0 / 99.4 %. Timing paired-median 1.16 (copy control 1.09). Gates 4/4.
- Open: extraBuffer spring is dead and deterministic (slots zeroed) — no rescue. Read is pointer/click-driven only.
