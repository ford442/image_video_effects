// ═══════════════════════════════════════════════════════════════════
//  _gen_pointer.wgsl — pointer and click positions in storage uv for
//  generative (gen-*) shaders
//
//  Hand-written, not generated. Not bundled into the app yet
//  (scripts/generate_shader_libs.py BUNDLED_HAND_WRITTEN): bundle it in the
//  first PR that makes a shipped shader include it, because the deploy and
//  the storage API do not serve `_` libraries as siblings.
//
//  @requires prelude
//
//  Use it with:
//      #include "_prelude.wgsl"
//      #include "_gen_pointer.wgsl"
//
//  The rule: docs/BINDING_CONTRACT.md#pointer-and-ripple-orientation.
//  u.zoom_config.yz and u.ripples[i].xy are canvas uv with y = 0 at the TOP
//  of the screen. In Generative input mode the present pass shows storage
//  row 0 at the BOTTOM, so the pixel under the pointer is at storage uv
//  (x, 1 - y). These helpers return that position, so compare them with
//  uv = (vec2<f32>(pixel) + 0.5) / resolution and write no flip by hand.
//  An image-input effect uses u.zoom_config.yz as it is; do not include
//  this file there.
//
//  Names this file declares (a shader that includes it must not reuse them):
//    genFlipY, genPointerUv, genRippleUv
// ═══════════════════════════════════════════════════════════════════

/// Canvas uv (y = 0 at the top) to generative storage uv (row 0 at the
/// bottom of the screen). Its own inverse.
fn genFlipY(canvasUv: vec2<f32>) -> vec2<f32> {
  return vec2<f32>(canvasUv.x, 1.0 - canvasUv.y);
}

/// The pointer in storage uv: the pixel under the cursor on screen.
/// Pressed when u.zoom_config.w > 0.5.
fn genPointerUv() -> vec2<f32> {
  return genFlipY(u.zoom_config.yz);
}

/// Click ripple i in storage uv. Loop over min(u32(u.config.y), 50u)
/// ripples; u.ripples[i].z is the click's start time in seconds.
fn genRippleUv(i: u32) -> vec2<f32> {
  return genFlipY(u.ripples[i].xy);
}
