# BRIEFS — fork f5 (opus/cload-sweep-1)

## soft-vignette-bloom
FRAME GRAPH: single pass, image input. A = rgb graded ACES display colour, a = max(source alpha, bloom energy × vignette × 2,
ghost light) — identical to writeTexture. HEAD never reads C. Depth = source depth passed through (0 = near). Chain check:
`grep -rn soft-vignette-bloom shader_definitions src/renderer/multipassRegistry.ts` → only its own JSON. C = last frame's A
(display space).
HEAD render (SRC=img 256², defaults): meanL 0.290 stdL 0.301 meanA 1.0, no NaN; bloom, hex bokeh, flare, vignette all read.
IDENTITY: cinematic lens/film finishing — bloom pyramid, flare, starburst, ghosts, superellipse vignette.
KEEP VERBATIM: Ideas 1–5 (rack focus, halation, lens dirt, highlight-priority vignette, ghost chain), bloom pyramid, flare,
starburst, bokeh, vignette + 2026-11-28 rescue, params roles, A packing.
ADD:
 6. Highlight lag / comet tails (THE READ) — camera pickup tubes and slow sensors retain clipped highlights for a few frames:
    a moving highlight (the cursor-driven flare/starburst, a lamp in video) leaves a short warm comet tail. Exact
    `textureLoad(dataTextureC, coord, 0)`; held = prev.rgb × (0.86, 0.80, 0.70) gated by smoothstep on prev luma (only near-clip
    light lingers); out = max(now, held) in DISPLAY space (after ACES). Static photo: prev == now → max(now, 0.86·now) = now,
    no smear. Zero C → no-op. A foreign picture in C only survives where it is near-white, decays ×0.86/frame (gone < 0.3 s).
    Gain < 1 → bounded.
 7. Veiling glare — light scattered inside the barrel lifts the blacks in proportion to how much light the whole frame
    holds (bright scenes look lower-contrast through a real lens). 3×3 stratified source taps → frame-mean of bright light;
    adds a warm, shadow-weighted lift before ACES, scaled by Bloom Intensity (+ bass). Cheap (9 taps vs ~150 already).
FORBID: generic full-frame trails, spring cursor, ripple rings, IQ palette.
A PACKING: unchanged (graded display RGBA, alpha rule unchanged); C read back in the same display space.
§12.1: (1) subject = a cinema lens + film/sensor; (2) its own temporal behaviour = highlight lag / image retention;
(3) its own large-scale optics not yet modelled = veiling glare; (6) both ride existing sliders (Bloom Intensity).
Formula admission: §12.9 I "Motion mask from history" style (lag is motion-revealed by construction of max()); veiling glare
domain-native, no §12 row. No SATURATED rows.
RESCUES: none found (HEAD render healthy; sliders covered by earlier batches).

## crystalline-shatter
FRAME GRAPH: single pass, image input. A = ACES display RGB + semantic alpha (source a + cracks), same as writeTexture. Header
"A packing: ACES display RGBA (C not read)". Depth = source depth + facet relief (0 = near). No chain (grep: own JSON only).
HEAD render (SRC=img 256², defaults): meanL 0.514 stdL 0.174, no NaN; Voronoi shards, bevels, impact star at the pointer.
Animated parts on a still photo: crack glint pulse (sin(time·3)), sweeping key-light flash, iridescent drift; the impact star
follows the pointer; bass rescales the cells.
IDENTITY: photo shattered into refracting Voronoi crystal shards with an impact star under the pointer.
KEEP VERBATIM: all 7 header ideas + both fixes, params roles, alpha recipe, depth relief.
ADD:
 8. Fractoluminescent afterglow (THE READ) — breaking glass/crystal emits a brief blue-white flash along fresh fracture that
    fades (fracto-/triboluminescence). Where last frame held crack light that is gone now (the impact star swept along with
    the pointer, a glint pulse dimming, bass-rescaled walls), the old crack line keeps glowing and cools toward blue:
    `prev = textureLoad(dataTextureC, coord, 0)`; held = prev.rgb × (0.62, 0.74, 0.90) gated by bright + near-neutral prev and
    by the crack neighbourhood (nearCrack or inside the impact web); out = max(display, held), display space. Static photo
    interior: gate 0 → untouched; static cracks: prev ≈ now → no-op. Zero C → no-op; foreign C only inside crack band, ×<0.9
    per frame.
 9. Hertzian cone crack — a point impact on glass punches a cone-shaped crack: seen from the front, a bright closed ring just
    outside the crushed powder with the cone plug inside it refracting as one piece. Ring at r≈0.034 (aspect-corrected), drawn
    with the star's glint and lit on its key-light side; the plug offsets the lookup slightly. Rides Edge Glow like the star.
FORBID: generic trails over the photo, spring cursor, ripple rings, IQ palette.
A PACKING: ACES display RGBA (now C is read as display colour, same space).
§12.1: (1) subject = fractured glass/crystal; (2) temporal phenomenon of fracture = fractoluminescence; (3) the impact star
lacks the Hertzian cone every real point impact has; (6) both ride Edge Glow / the pointer.
Formula admission: domain-native, no §12 rows.
RESCUES: none found.
