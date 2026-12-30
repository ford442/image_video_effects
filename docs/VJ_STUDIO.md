# VJ Studio — Performer Guide

VJ Studio is the unified control surface for live visual performance in Pixelocity. Open **Controls** and expand **🎬 VJ Studio** at the top.

## Quick start

1. Load shaders into slots 1–6 via the slot stack below Studio.
2. Adjust parameters with on-screen sliders (touch-friendly on mobile).
3. Copy a **chain URL** to share your full stack + params with another machine.
4. Optional: map MIDI knobs to parameters (desktop + MIDI hardware).

## Studio sections

| Section | What it does |
|---------|----------------|
| **Active slots** | Jump between slots; shows shader id per slot |
| **Transitions** | Auto-transition timer or audio beat (requires AI VJ mode for some paths); a duration above 0 dissolves a shader change ([Cue crossfade](#cue-crossfade)) |
| **MIDI & keyboard** | Map hardware CCs, notes, or keys to params and actions |
| **OSC** | Opt-in bridge for live desks (TouchOSC, Max, Resolume…) via a local relay |
| **Audio-reactive** | Drive parameter motion from microphone / audio analysis on every active slot |
| **Share & export** | Chain URL, VJ set link, JSON export/import, set recorder |
| **🎞 Render** | Render the recorded set to `.mp4` / `.webm` offline, frame-accurately, at any size / rate ([Render](#render-offline-export)); keyframes |
| **My VJ sets** | Locally saved stacks (browser storage) |
| **VJ history** | Restore recent AI-generated stacks |

## MIDI learn (no console required)

1. Expand **VJ Studio → MIDI & keyboard** and enable MIDI.
2. On any parameter slider, click the **🎛** button next to the param name.
3. Move a knob or press a pad on your controller (or press a key for keyboard mapping).
4. Click **Confirm** when the capture appears.

Bindings persist in `localStorage` (`vj_control_bindings`). Bindings can target slots 1–6 (the physical slot cap in `src/contracts/slot_limits.json`).

**Channels:** every binding id includes the MIDI channel (`ch1/cc7` ≠ `ch2/cc7`), so two controllers on different channels never collide.

**14-bit faders:** enable **14-bit CC (MSB/LSB pairs)** under MIDI & keyboard to pair CC 0–31 with CC 32–63 (16 384 steps instead of 128). The coarse MSB still fires on its own, so 7-bit gear keeps working; leave the toggle off if your controller uses CC 32–63 as independent knobs.

## Audio-reactive parameters

Toggle **Audio-reactive parameters** (or press `A`; `[` / `]` change the amount).

- Drives sliders on **every active slot** up to the quality-tier slot cap (1–3), not only slot 1.
- **Generative** shaders map their four params to bass / mid / treble / overall (from `params[].audio`, else by position).
- **Simulation, interactive-mouse and graph** shaders are driven only for params that declare `audio` in their JSON (`"audio": "bass"` or `{ "fft": 12 }`) — graphs without metadata are left alone.
- **Hands win:** grabbing a slider, arming 🎛 MIDI learn on it, or moving a mapped MIDI CC / OSC fader freezes audio on that param. On release, audio resumes *around the value you left it at* instead of snapping back to the shader default.
- The analyser spectrum still reaches WGSL as `plasmaBuffer[0].xyz` and FFT bins in `extraBuffer[5..132]` (engine-owned; shaders must not store state there).

## OSC

Browsers cannot receive UDP, so OSC goes through a tiny relay in `storage_manager` that forwards raw datagrams over a WebSocket. OSC is **off by default**.

1. Run a local storage manager with the relay enabled:
   ```bash
   OSC_RELAY_ENABLED=1 uvicorn storage_manager.app:app --host 127.0.0.1 --port 7860
   ```
   Optional env: `OSC_UDP_HOST` (default `127.0.0.1`), `OSC_UDP_PORT` (default `9000`), `OSC_ALLOWED_ORIGINS` (extra comma-separated page origins; localhost is always allowed).
2. Open Pixelocity with `?osc=1`, or tick **VJ Studio → OSC → Enable OSC bridge**. The default relay URL is `ws://127.0.0.1:7860/osc/ws`; override with `?osc_ws=ws://host:port/osc/ws` or the URL field.
3. Point your controller at UDP `127.0.0.1:9000`.

### Address space

| Address | Args | Effect |
|---------|------|--------|
| `/pixelocity/slot/{0-5}/param/{x\|y\|z\|w}` | `f` (0–1; `i` / `T` / `F` accepted) | Set slider 1–4 of that slot (clamped). Freezes host audio on it briefly. |
| `/pixelocity/slot/{0-5}/shader` | `s` | Load a shader id into the slot (`none` clears; unknown ids are ignored) |
| `/pixelocity/transition` | optional `s` / `f` | Fire the next transition (a `0` — button release — is ignored). Bare, it cuts exactly as a MIDI binding does; with the string `crossfade` a shader change dissolves ([Cue crossfade](#cue-crossfade)) |
| `/pixelocity/audio/amount` | `f` (0–1) | Host audio-reactive amount |

Slots are 0-based on the wire (slot `0` = "Slot 1" in the UI). Slots beyond the current stack are ignored. Bundles are supported (applied immediately; timetags ignored).

Quick test from a terminal (needs `pip install python-osc`):

```bash
python3 -c "from pythonosc.udp_client import SimpleUDPClient as C; C('127.0.0.1', 9000).send_message('/pixelocity/slot/0/param/x', 0.42)"
```

The OSC decoder ships as a lazy `osc` chunk — it is never in the main bundle (`npm run verify:bundle-size` enforces this).

## Share links

- **Copy chain URL** — encodes up to 6 slots with compact params (`?chain=…`). Safe to bookmark or send in chat.
- **Share VJ set link** — includes vibe metadata when available.
- **Export JSON** — full portable file including optional MIDI bindings; use **Import JSON** to restore on another machine.

## Project files

The running session is also saved on its own and offered again after a crash or reload: [SHOW_MODE.md](SHOW_MODE.md).

Use **Export project (.pixelocity.json)** to download a user-owned session file; no account or server is involved. **Import project…** validates the complete file before applying any part of it and lists anything that needs attention.

Project schema v2 is an envelope around the existing formats, not another shader-stack model:

- `chain` embeds `SharedChain` unchanged, including its own `v`, ordered slots, compact params, enabled flags, chain/parallel modes, and each slot's compositor layer (`b` blend, `o` opacity, `m` mask, `k` key; see [COMPOSITOR.md](COMPOSITOR.md)).
- The envelope adds the active slot, safe image/video/stream references or generative shader id, render quality, HDR paper white / peak (`render.hdr`), MIDI/keyboard mappings, and an optional embedded `VjSetExportPayload` recording.
- Unknown shader ids become empty slots with a warning. A source that is not in the current media catalog becomes `none` with a relink warning.
- Media bytes, `data:`/`blob:` URLs, camera or microphone permission state, device/track handles, transient GPU objects, and adaptive render-scale telemetry are never saved. Webcam projects save only the source choice and ask the browser for permission again when applied.

The contract is [`src/contracts/project_file.json`](../src/contracts/project_file.json) (JSON Schema draft 2020-12). Project migrations are explicit one-version steps. Version 0 compatibility accepts a bare `SharedChain` or existing v1 `.vjset.json` and lifts it into project v1; v1 steps to v2 by its version number alone (a slot without layer fields is a replace layer, #1512). v2 → v3 adds `modulation`, v3 → v4 `tempo`, and v4 → v5 an empty `outputs` (stage output layout, see [STAGE_OUTPUTS.md](STAGE_OUTPUTS.md#project-file-schema-v5)). Unknown future versions are rejected with a reason. Chain URLs, preset packs, and the older VJ-set export remain separate and backward-compatible.

## Cue crossfade

Recalling a saved set used to cut the picture whenever the shader stack changed: sliders eased, shader ids did not. With a duration above 0 the **TypeScript WebGPU renderer** dissolves instead.

- **One frozen image, one mix.** On cue start the renderer copies the last presented color into a single `rgba8unorm` texture at the canvas size (the *hold*). The present pass then mixes it over the live frame: mix 1 shows the hold, mix 0 the new stack, and the ramp is the transition orchestrator's eased progress (`crossfadeMix` in `src/utils/transitionMath.ts`). The mix is a 16-byte uniform on the blit pipeline only, never in the compute `Uniforms` struct, `zoom_params` or `extraBuffer`. Recording grabs the presented frame, so a recording captures the dissolve.
- **One copy per cue.** A cue during a cue replaces the hold with what is on screen at that moment and restarts the ramp; there is no queue of holds. The texture exists only while the fade runs.
- **Only a change of shader identity holds.** The first change to a slot's shader id, its enabled state or its chained/parallel mode after a cue is armed sends the single `startCrossfade` command; the rest of that recall lands inside the same fade. Slider moves — randomize transitions, audio, MIDI — keep lerping and never allocate a hold.
- **Who fires it.** Recalling a chain from the Studio panels (**My VJ sets**, an imported `.vjset.json`, preset packs, the community gallery), the **Next transition ▸** button under *Auto Transition* (a *Cycle Presets* swap), and OSC `/pixelocity/transition crossfade`. A bare `/pixelocity/transition`, MIDI and key *Trigger Transition* bindings, and the timer / beat auto transitions keep cutting. Project files and chain URLs are unchanged: the fade is runtime only.
- **Duration** is the *Auto Transition → Duration* slider (default 2 s). **0 is a hard cut**, today's behavior.
- **Where it does not run.** `?renderer=wasm` and `?renderer=js` have no hold and cut (the C++ present path stays frozen). If the hold texture cannot be allocated, that cue cuts: no retry, no drop of the working resolution, and the frame loop keeps running. In the render worker the hold and the mix live on the worker's device; the page sends only the duration (see [`RENDER_WORKER.md`](RENDER_WORKER.md)).

The ramp runs on the renderer's simulation clock (`RenderClock`, #1401): live that is wall time, so nothing changes; in an offline render it is the stepped clock, so a fade covers the same frames however slowly they render.

Out of scope: a second live stack rendered in parallel and wipe / luma / shader-authored transitions.

## Set recorder

Under **Share & export**: **● Record set** samples every slot's shader and all of its params (the four sliders plus light strength, ambient, normal strength, fog falloff and depth threshold) at 20 Hz, storing only changes. It also records **source changes**: image URL, video URL with the position it was at, or generative shader id, so a set is self-describing. **▶ Play** replays the recording through the same path as MIDI/OSC (source events switch the source too; webcam and stream sources need a person, so they are only noted).

- What's recorded is what was on screen. That includes audio-reactive motion and the effect of transitions, so playback is deterministic and does not re-roll randomize.
- During playback, grab any slider to ride it by hand. Playback skips that param until you let go.
- **Export JSON** includes the recording (the optional `timeline` field in the v1 `.vjset.json`) when *Include recording* is ticked. **Import JSON** restores it. Older builds ignore the field.
- Recordings are capped at 200 000 events, roughly 7 minutes with audio driving 6 slots and far longer for hand-driven sets. **My VJ sets** (browser storage) keeps the chain only, not the recording.
- Local uploads (`blob:` URLs) and pasted media (`data:`) are recorded as the source *type* only: they are not saved into files. Older builds read the shader and slider events of a new file and skip the rest.

## Render (offline export)

**🎞 Render** turns the recorded (or imported) set into a video file **frame by frame**, not by recording the live picture. Live, everything is vsync-paced: a 7-pass Physics Lab graph at 2048² records at whatever frame rate the laptop manages, dropped frames included. A render instead steps the renderer's clock by exactly `1 / fps` per frame and waits for each frame, so it can export at sizes and rates the GPU cannot sustain live (4K/60, 8K, 120 fps for slow motion). Every frame is in the file: `round(duration × fps)` frames, frame *n* stamped *n / fps*, nothing dropped or repeated.

| Setting | Choices |
|---------|---------|
| Resolution | Match canvas · 720p · 1080p · 1440p · 4K · 8K · Custom (up to the device's `maxTextureDimension2D`) |
| Frame rate | 24 · 30 · 60 · 120 fps |
| Format | **MP4** (H.264 → HEVC → AV1 → VP9; what Resolume, Premiere and Instagram take) or **WebM** (VP9 → AV1 → VP8). *Auto* picks the first codec the browser can encode at that size and rate; codec levels follow the frame size and rate (4K/60 H.264 is High@5.2). |
| Quality | Standard · High · Master: a bitrate ladder by resolution and frame rate, scaled for codec efficiency (1080p30 H.264 High ≈ 12 Mbps, 4K60 ≈ 76 Mbps). The panel shows the frame count, bitrate and estimated file size. |
| Audio | Optional soundtrack for audio-reactive shaders (see below). Without shader sound the file is **video only**: the soundtrack drives shaders, it is not muxed. |
| Sound | Shown when a shader of the set makes sound. *Include shader sound* (on by default) adds an audio track; *Mix in the soundtrack* puts the loaded soundtrack into it too; *Sound only (WAV)* writes the same sound as a 48 kHz stereo float WAV and no video. |

- **Progress** shows the frame, the render rate and an ETA; **■ Cancel render** stops between frames. The live picture freezes while a render runs and comes back (stack, params, source) when it ends, finished or not.
- **Where the file goes:** with the File System Access API (Chromium) you pick the file first and it is written to disk as it renders (no memory ceiling for long or 8K renders). Elsewhere the file is built in memory and downloaded at the end.
- **A hidden tab keeps rendering.** Nothing waits on `requestAnimationFrame` or timers: each frame is an awaited `renderFrameAt` round trip to the renderer (the render worker by default).
- **Deterministic.** The job starts every simulation from scratch (fresh feedback / history textures, sim-ring frame 0, modulation sources reset) and holds live input out: mouse, sliders, ripples and live video never reach a render frame, and live stack / source changes (auto image switch, AutoDJ, roulette) wait until it ends. The same set rendered twice on the same adapter gives the same frames.
- **Params** between the 20 Hz samples are interpolated where the slider was moving (two samples ≤ 100 ms apart) and held where it was not, so a 60 fps render does not stair-step.
- **Sources.** Image and video sources from the recording are loaded by URL. A video gets its own hidden, muted element, seeked to the exact time of every frame (the live `<video>` keeps playing); times past the end wrap around. Webcam, stream and unsaved local sources render the still that was on screen when the render started.
- **Audio-reactive shaders** get a reproducible signal: the soundtrack is decoded with an `OfflineAudioContext` and analysed per frame like the live analyser (fftSize 256, Blackman window, smoothing 0.8, -100…-30 dB → 128 bins; bass / mid / treble over bins 0–11 / 12–63 / 64–127). Without a soundtrack or shader sound, audio is silent. Audio-reactive *slider* motion needs no soundtrack: it is already in the recording.
- **Shader sound** (#1952) is generated ahead of each frame's picture: frame *n* owns samples `round(n / fps × 48000)` up to `round((n + 1) / fps × 48000)`, so the error never adds up at 29.97 fps, and audio-reactive shaders already respond to the sound that starts with their frame. `audio_main` itself hears the previous frame. Two renders on one machine give identical samples. The mix with a soundtrack is bent softly above 0.8 instead of clipping; shader sound alone is written as generated. WebM gets Opus; MP4 gets AAC, or Opus where the browser has no AAC encoder. With neither, the render stops at once and says so.
- **Where it runs:** the TypeScript WebGPU renderer, in the render worker or on the page (`?renderer=main`). `?renderer=wasm` / `js` stay realtime-only.

### Keyframes

Under the Render settings, **◆ Add** places a keyframe: slot, param (any of the nine), time, value and ease (`linear`, `step`, `easeIn`, `easeOut`, `easeInOut`); ✕ removes one. From the first keyframe of a slot / param on, its curve replaces the recorded value; each keyframe's ease shapes the segment that arrives at it, and the last value holds. Keyframes alone (no recording) make a renderable set too. They are saved in the `.vjset.json` / project file as `timeline.keyframes` (additive, `exportVersion` stays 1) and survive a re-record. Live **▶ Play** replays recorded events only; keyframes apply in the render.

### Under the hood

`RenderClock` (`src/renderer/webgpu/renderClock.ts`) is the frame state's time source: realtime wraps `performance.now()`, stepped advances on command. The renderer's `beginOfflineRender({ width, height, fps })` stops the rAF loop, switches to a stepped clock and resizes the render target; `renderFrameAt(t, input)` renders exactly one frame from a complete input snapshot and returns the presented `VideoFrame`; `endOfflineRender()` restores the live size, clock, quality policy and loop. `renderAudioAt(t, input, { sampleRate, startFrame, frames })` generates the frame's shader sound first, when it is wanted. In the render worker these are RPCs ([`RENDER_WORKER.md`](RENDER_WORKER.md)). `TimelinePlayer` (`src/services/timelinePlayer.ts`) answers "what was on screen at *t*?" without running state. Golden frames for shader PRs use the same path (`tests/golden-frames.swiftshader.spec.ts`).

## Mobile

On phones and tablets, MIDI controls are hidden. Use touch sliders and chain URLs. Keyboard learn may still work with external keyboards on some tablets. OSC stays available (it is a WebSocket, not WebMIDI) — handy for driving a tablet from a desk on the same network via `?osc_ws=`.

## Tier C physics demos (Physics Lab)

Simulation category — look for the **graph · N passes** badge. Full guide: [`PHYSICS_LAB.md`](PHYSICS_LAB.md).

### Ripple Tank (`ripple-tank`, 7 passes)

- **Click** to drop expanding ring ripples
- **Hold** to drive a local oscillator
- **Audio** bass boosts sources; treble densifies ambient rain
- **4 wave steps/frame** under the pass budget — target **60 fps** on discrete GPU at **balanced**

Params: Wave Speed, Damping, Source Strength, Boundary Reflect.

### Fabric of Reality (`fabric-of-reality`, 7 passes)

- **Hold** near the cloth for a tear force; hover for a gentle push
- **Self Heal** slider reconnects torn springs when elevated
- Soft gravity + velocity clamp — drapes instead of exploding
- Bass breathes wind; mouse spotlight rides the weave

Params: Stiffness, Tear Threshold, Gravity, Self Heal.

### Photonic Caustics (`photonic-caustics-graph`, 4 passes)

- Move the mouse to steer the area light; hold raises light height
- Temporal **accumulator** leaves chromatic ribbons (visible, not a faint wash)
- `emit → trace×2 → accumulate` fits **battery** (4) and balanced alike — extra traces truncate first if over budget

Params: IOR, Light Size, Dispersion, Intensity.

### Chromatographic Fluid (`chromatographic-fluid`, 7 passes)

- **Hold** paints dye + local swirl; **move** steers the wind vane
- **Click** solvent splashes; bass gusts, mids heat, treble sparkle
- Shared velocity — R/G/B dyes separate by viscosity, not three NS solvers

Params: Viscosity Split, Wind, Temperature, Dye Inject.

### Gray-Scott Tank (`gray-scott-tank`, 6 passes)

- **Hold** paints V; **click** seeds spots; four Jacobi steps per frame at balanced
- Feed/Kill sliders map to classic Gray–Scott ranges (clamped U/V)

Params: Feed, Kill, Diffusion, Seed Strength.

### Optical Flow Dream (`optical-flow-dream`, 1 pass)

- Exact `dataTextureC` history estimates flow in the canonical 13-binding path;
  **hold** creates a dream vortex and **click** tears the field
- Battery-friendly single pass; decay + chroma smear follow the inferred flow

Params: Flow Scale, Decay, Chroma Smear, Dream Mix.

### Physarum Agents (`physarum-agents`, 3 passes, sim ring)

- 65k slime-mould agents weave a glowing transport network that feeds on the image's **red** channel
- **Click** drops a pheromone bloom the network reroutes toward; **hold** lures the agents
- Bass pulses the deposit (veins flare), treble speeds the agents; battery-friendly

Params: Sense Angle, Sense Distance, Move Speed, Trail Persistence.

### SPH Fluid (`sph-fluid`, 4 passes, sim ring + hash)

- Zero-g droplets of SPH liquid refract the image; **bright areas** of the image are obstacles
- **Hold** parts the fluid, **click** splashes, bass bursts the droplets outward; a slow tide gathers them
- One hash scatter feeds both solver passes (`keepsHash`), so it fits battery's 4 passes

Params: Viscosity, Rest Density, Pointer Force, Obstacle Strength.

### Pass budget in the HUD

**Controls → Render Quality** shows `≤N passes/frame`. That is `performancePolicy.maxPassesPerFrame` (battery 4 / balanced 8 / ultra 16). Over budget, Jacobi/diffuse repeats shrink first so the color pass still runs. Prefer **balanced+** for the 6–7-pass stacks.

### Preset pack

Open **Preset Packs** in VJ Studio for **Physics Lab** solos (Ripple / Fabric / Photonic / Chroma / Gray-Scott / Dream / Physarum / SPH) and the original Triptych, or load [`public/presets/physics-lab.json`](../public/presets/physics-lab.json).

## Troubleshooting

| Issue | Fix |
|-------|-----|
| MIDI devices empty | Grant browser MIDI permission; use Chrome/Edge on desktop |
| Chain link doesn't restore | Ensure shader ids exist in catalog; check URL wasn't truncated |
| OSC status "Relay unreachable" | Start storage_manager with `OSC_RELAY_ENABLED=1`; check the URL/port; a page served over `https` needs a `wss://` relay |
| OSC connects but nothing moves | Check the address prefix `/pixelocity/…`, 0-based slot numbers, and that the slot exists in the current stack; **last:** in the OSC section shows what arrived |
| Audio "fights" my fader | Should not happen — file a bug with the slot / shader id; holds last ~0.6 s after the last MIDI/OSC message |
| Import JSON fails | File must be `.vjset.json` from Export JSON or a project file of schema v1 or v2 |
| Ripple/fabric look “stuck” on battery | Raise quality to balanced — 7-pass graphs exceed the battery pass cap |
| Fabric explodes | Lower Gravity / raise Stiffness; Self Heal mid-high after tearing |

## Related

- [`PHYSICS_LAB.md`](PHYSICS_LAB.md) — flagship QA, attract dwell, thumbnails
- [`MULTIPASS_GRAPH.md`](MULTIPASS_GRAPH.md) — Tier C graph schema
- [`WASM_SMOKE_TEST.md`](./WASM_SMOKE_TEST.md) — renderer smoke (separate from Studio)
- Live Studio tab (canvas overlay) — recording / stream bridge via `LiveStudioTab`
