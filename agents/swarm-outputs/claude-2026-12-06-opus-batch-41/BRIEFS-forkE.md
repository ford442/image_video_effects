# BRIEFS fork E

## Frame graphs (recorded before any WGSL edit)
### selective-color
- A (dataTextureA) = same vec4 as writeTexture: ACES display RGB + alpha (alpha = desat-weighted source alpha + 0.15*boundary). No state texels.
- dataTextureC: never read. B never used. Depth: read (Sobel + passthrough to writeDepthTexture).
- No nextShader/multipass chain (grep shader_definitions: only own JSON). "temporal" feature tag refers to time animation only.
- Audio: no plasmaBuffer / extraBuffer read at HEAD. ACES present on display write, fed max(…,0). Keep packing.
### blueprint-reveal-guided
- writeTexture = display (ACES blueprint bg+hatch, grid+pen added post-tonemap; revealed photo LDR), alpha 0.85..1 confidence.
- A = vec4(filteredColor (raw guided colour, >=0), confidence). Nothing reads C. No state texels. B unused.
- No chain (grep: only own JSON). No audio at HEAD. Keep A packing byte-identical in meaning.

## Idea Cards
selective-color (Voronoi Multi-Focal Selective):
- Idea 5: hand-tint bleed — a misregistered colourist's wash leaks the source chroma a short way outside each colour island
  (offset sample, lower saturation), like a hand-coloured print whose tint overruns the line. Bass widens the overrun (bounded 0..1).
- Idea 6: selenium/sepia split-tone on the removed-colour field — mono stock gets toned-print shadows (cool) and highlights (warm)
  instead of neutral gray; treble lifts the existing grain amplitude (bounded, x(1+0.6*treble)) as part of the stock.
- Interrogation: (1) what is the medium? hand-coloured silver print -> tint overrun + toning are native. (2) what slider is weakest? softness -> bleed reach scales with it.
  (3) where does it break? islands are hard-keyed; bleed softens the key. (6) audio: bass = wash overrun width, treble = grain hiss. No time*audio phase.
- Formula rows: none from §12.2.
blueprint-reveal-guided:
- Idea 3: construction circle — the reveal lens edge is drafted as a dashed pencil construction circle with radial tick marks every 15°.
- Idea 4: cyanotype wash mottle — the navy ground has low-frequency density unevenness (static value-noise, pre-ACES) like a real diazo/cyanotype sheet; hatching sits on it.
- Audio: bass = pen pressure (line weight 1+0.6*bass on the line amount, bounded by clamp), mid = dash rotation offset? no -> mid not used. 
- Interrogation: (1) drafting sheet -> construction lines + paper mottle native; (2) weakest: softness -> circle drawn at radius+softness*0.5; (3) breaks: none known; (6) audio as pen pressure, stateless.
- Formula rows: none.
