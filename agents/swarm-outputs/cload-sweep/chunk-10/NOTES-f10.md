# NOTES f10 (SRC=img, defaults, mouse .5,.5,0, audio .3,.2,.1, 256px)
| check | focal-pixelate | black-hole |
|---|---|---|
| HEAD vs NEW static | 0.0% px, meanL 0.200→0.200 | 47.0% >1/255 (29.9% >4/255), meanAbs .020, meanL .440→.435 (Doppler) |
| read alone, MPATH 60 fps | 42.3% px, meanL .198→.175 (lagging disc) | 16.2% px, .452→.442 (trailing afterimage) |
| read alone, MPATH 10 fps | 27.2%, .198→.196 | 4.2%, .452→.450 |
| static N vs N-1 | 4.6% >1/255, 0% >4/255 (HEAD time anim) | 5.5% / 0.3% |
| zero-C 1-2 / SEEDC=1,0,1,1 f3 | identical (0.0%) | identical (0.0%) |
| T0=600, audio 1,1,1, held | nan 0, meanL .235 | nan 0, meanL .431 |
| slider sweep 0/1 x4 | nan 0, all respond | nan 0, all respond |
| timing paired-median (ctrl copy) | 1.03 (ctrl 1.03) | 1.06 (ctrl 1.05) |
| gates | precommit, naga-wasm, dead-sliders, extrabuffer pass | same |
