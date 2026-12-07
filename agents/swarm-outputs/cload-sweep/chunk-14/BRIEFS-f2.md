# BRIEFS — chunk 14, fork f2 (pp-tone-map, rainbow-vector-field)

## pp-tone-map — frame graph
- Single pass, image effect. Reads readTexture (+ depth passthrough). A = writeTexture = tone-mapped display RGBA
  (ACES/Uncharted/Reinhard/AgX blend; no second ACES). Alpha = src.a*0.6 + highlight rolloff*0.4. Depth = passthrough.
- `grep -rn pp-tone-map shader_definitions src/renderer/multipassRegistry.ts`: only its own JSON; no nextShader, not in registry.
  Nothing reads its A except its own C next frame.
- HEAD: no C, no extraBuffer. Deterministic (no state).

### Idea Card — C read: eye-adaptation lag (dazzle on cuts)
- Domain: tone mapping / photographic exposure; auto-exposure with temporal adaptation is THE temporal tone-map idea.
- State: texel (0,0) of A = (adaptedLog2Lum, sceneLog2Lum, 0, tag) with tag = -246 - 0.99*fract(t/8) in band (-247,-246].
  Only thread (0,0) measures the scene (16 sparse taps of readTexture, log2 luminance mean) and integrates
  adapted ← scene + (adapted − scene)·exp(−dt/τ), τ = 0.35 s when the scene brightens (light adaptation), 1.1 s when it darkens
  (dark adaptation is slower). Invalid/foreign C or dt > 0.5 s → adapted = scene (no fade-in, no latch).
- Every other thread reads ONE texel C(0,0): stops = clamp(0.6·(scene − adapted), −1.5, 1.5) added to exposure.
  Steady state (still photo, any slider) → stops = 0 exactly → default picture unchanged, nothing smears (no colour history).
  A cut to a brighter scene dazzles (over-exposed) and settles; a cut to dark goes murky and opens up.
- Pixel (0,0)/(1,0) of A carries state; writeTexture keeps the true colour (A is read only by this slot's C).
- Bounded: |stops| ≤ 1.5; adapted is a convex mix of finite logs (log2 of max(L,1e-4)).

### Idea Card — Purkinje shift while dark-adapting
- Domain: human vision; scotopic (rod) vision during dark adaptation shifts sensitivity toward blue and loses colour.
- Uses the same held state: when stops < 0 (scene darker than adaptation), shadows (luma < ~0.35) desaturate and take a relative
  blue-cyan shift (relative per-channel gain, neutral stays neutral in hue balance proportion), weight ∝ −stops, max 0.35.
- Zero at steady state → default picture unchanged.

### §12.1 answers
- Lineage kept: four-curve blend, hue-preserving contrast, toe, shoulder untouched. No params added. JSON: + one sentence, + temporal.
- Formula admission: auto-exposure / Purkinje are domain-native (ledger: neither SATURATED).
- Visibility: motion/cut-only by nature (a tone mapper on a still image has no native moving quantity). Measured with
  `agents/mr_render_c14f2.mjs SRCCUT=frame,gain` (source brightness steps at a frame) and with bass changes.

## rainbow-vector-field — frame graph
- Single pass, procedural (does not read readTexture). Header says "Pass 1 of 2 — feeds prismatic-feedback-loop"; but
  `grep` shows no nextShader link and no multipassRegistry entry; prismatic-feedback-loop.json does not name it. Standalone.
- A = writeTexture = ACES display RGBA; alpha = brightness/ring/crest coverage; depth = displacement strength (written, not read).
- HEAD: no C, no extraBuffer; deterministic.

### Idea Card — C read: crest phosphor wake
- The ring leading crest travels outward on its own (0.11 uv/s at defaults). Hold the RAW crest intensity per texel in A.r
  (A becomes pure state: (heldCrest, 0, 0, tag), tag = -247 - 0.99*fract(t/8), band (-248,-247]); writeTexture keeps colour+alpha.
- held = max(crestNow, heldPrev·exp(−dt/τ)), τ = 0.18 s; draw only the deficit (held − crestNow) after ACES as a cooling
  white-to-hue glow behind the crest (inside the ring). Invalid tag / dt > 0.5 → held = crestNow (no fade-in, no latch).
- Bounded: held ≤ max(1, ...) since crest ≤ 1 and decay < 1.

### Idea Card — crest/spoke crossing glints
- Where a travelling crest crosses an angular spoke, the two light lines add into a small bright node (product crest·spoke),
  drawn as a small white glint in HDR before ACES. Gentle; moves with the crest at defaults.

### §12.1 answers
- Ideas line kept verbatim; params untouched; JSON: + one sentence, + temporal.
- Ledger: ripple-front SATURATED is the click overlay; this is the file's own crest wake — not a ripple overlay.
