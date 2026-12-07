# NOTES fork D

## gen-ethereal-cyber-aurora-mantis-shrine
- Idea 8 bioluminescent pulse afterglow (C read, display space; gate prev.a>=0.99 & cyan-dominant & current hit;
  out = cur + 0.86*max(prev-cur,0) <= max(cur,prev): bounded, zero C = no-op). ~2.7% px at 256/30f defaults.
- Idea 9 lotus vein conduits (mat 3 shading, integer azimuth multiples -> no atan seam; flares with beatRing).
- A packing unchanged: ACES display RGB + semantic alpha (1 on hits). JSON: description appended, `temporal` added.
- Open call: writeDepthTexture stores 1 - d/MAX (near = high), reversed vs app 0=near. Left as HEAD.
- Orientation: harness PNG flipped vertically shows the mist band on top; earlier "upright camera" rescue left untouched.

## parallax_depth_layers
- Idea 11 dolly shutter streak (C read: motion mask at same texel, history one step toward zoom_center, clamp to cur +-0.2,
  mix <= 0.5 on near cels; prev.a < 0.1 -> no-op). 1.6% px at defaults (moving silhouettes only).
- Idea 12 dust on the top glass (jittered sparse specks, lamp-lit near the pointer, dark elsewhere). ~2.9% px.
- A packing: display RGBA mirror (now the post-idea colour), alpha unchanged. JSON: description appended, `temporal` added.
