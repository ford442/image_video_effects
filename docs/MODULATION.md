# Modulation bus (#1513 Part A)

Slot params used to change only when a person or AutoDJ moved them. The modulation bus lets
LFOs, envelopes, audio bands, a step sequencer, a random walk and external controllers drive
any slot param, including the compositor's per-slot `opacity` (#1512). It is evaluated in the
render worker every frame, with no main-thread round trip.

Code: `src/modulation/` (pure TS, no DOM), UI in `src/components/modulation/`.

## Sources

Every source outputs a value in `[0, 1]`.

| kind | fields | notes |
|---|---|---|
| `lfo` | `shape` (`sine` `tri` `saw` `square` `sh`), `unit` (`hz` \| `beats`), `rate`, `phase?`, `seed?` | `unit: 'hz'`: `rate` cycles per second. `unit: 'beats'`: `rate` is the period in beats (tempo-synced). `sh` = sample & hold, seeded. |
| `adsr` | `attack` `decay` `sustain` `release` (seconds, sustain 0..1), `gate` | `gate`: `{from:'onset'}` (a trigger: A→D→R), `{from:'external', key}` (held while > 0.5), `{from:'beat', every, length}` (open `length` beats every `every` beats). |
| `audio` | `band` (`bass` `mid` `high` `onset`) | From the renderer's existing audio analysis (`audioDepth`), so whatever is ticked under "Audio Input": shader sound, microphone, video ([audio bus](BINDING_CONTRACT.md#the-audio-bus-1950)). `onset` is a bass-flux follower that jumps to 1 and decays (~120 ms). |
| `sequencer` | `steps` (16 numbers 0..1), `stepBeats` | Step `floor(beats / stepBeats) mod 16`; `0.25` = sixteenth notes. |
| `random` | `seed`, `rate` (steps/s), `step` (max move per step) | Seeded random walk, starts at 0.5. |
| `external` | `key` | Latest value from `controlBindings` (MIDI CC / note / keys; OSC adapters dispatch through the same registry), keyed `${source}:${id}`, e.g. `midi-cc:ch1/cc7`. Every dispatched event is seen, bound or not (`addControlEventTap`). |

## Routes

```ts
interface Route {
  id: string;
  source: ModSource;                 // inline spec (self-contained when saved)
  target: { slot: number; param: 'p1' | 'p2' | 'p3' | 'p4' | 'opacity' };
  depth: number;                     // in the target param's units
  offset: number;                    // in the target param's units
  curve: 'linear' | 'exp' | 'smooth';
}
```

```
modulated = clamp(base + depth * curve(src) + offset, min, max)
```

* `base` is what the UI (or AutoDJ) set. `min` / `max` are the param's range from the shader
  definition (opacity: 0..1). The page store resolves them into a `ResolvedRoute` before the
  routes go to the renderer; the sliders and the panel report ranges (`modulationStore.setRange`).
* Curves map `[0,1]` onto `[0,1]`: `linear` x, `exp` (e^(4x) − 1)/(e^4 − 1), `smooth` smoothstep.
* Several routes on one target sum their `depth * curve(src) + offset` before the single clamp.
* Opacity only changes the picture for slots whose layer output is `blend` (compositor rule).

## Where the overlay is applied

* Page: `modulationStore` (`src/modulation/store.ts`) holds routes, BPM, the beat-clock state
  (clock source, file grid, media-clock anchor) and the panel target.
  Every change is mirrored into the page realm's `ModulationRuntime` and announced.
* `WorkerWebGPUBackend` sends the routes with the `setModulation` command (on init — so a
  recovered worker gets them again — and on every change) and controller values with
  `setModulationExternal`. `renderWorkerHost` feeds them to the worker realm's runtime.
* `WebGPUFrameRenderer.renderFrame` (`src/renderer/webgpu/frame.ts`) calls
  `getModulationRuntime().applyOverlay(state.slots, state.currentTime, state.audioDepth)` right
  after the input ring drain, encodes the frame, then restores. The overlay swaps each modulated
  slot's `params` / `layer` for modulated copies for that frame only, so base values are never
  written and nothing flows back to UI state.
* `?renderer=main` runs the same `frame.ts` against the page realm's runtime, which the store
  updates directly: one evaluator for both render threads. The WASM renderer is not modulated.

## Determinism contract

* Same `ModClock` samples + same seeds ⇒ bit-identical output (unit-tested with a fake clock,
  `src/modulation/modulation.test.ts`). Randomness is an integer hash (`Math.imul`), no
  `Math.random`.
* LFO, sequencer, S&H and random walk are functions of clock time only (the walk is
  tick-indexed), so their value at time t does not depend on the frame rate. ADSR and onset
  integrate per sample and are deterministic for a given sample sequence and input.
* If the clock goes backwards, the random walk restarts from tick 0.

## ModClock seam for #1401

```ts
interface ModClock { now(): number /* seconds */; bpm(): number; beats?(): number | null; }
```

Today the runtime uses a frame clock (`now` = the renderer's `currentTime`, `bpm` = the store's
BPM). #1401's RenderClock plugs in with `getModulationRuntime().setClock(renderClock)` in each
realm (in the worker: from the host when #1401 adds its command); `setClock(null)` restores the
frame clock. Nothing else changes.

## Audio-file beat grid (tempo-synced sources locked to the music)

Beat-unit LFOs, the sequencer and `from: 'beat'` gates read `beatsAt(clock)`. With no beat grid
that is `now() × bpm / 60` on the frame clock, exactly as before. With a grid it is
`continuousBeat + phaseOffsetBeats` on the **media** clock. Shader `time`, ripple stamps, the cue
ramp, `hz` LFOs and the random walk keep reading the frame clock: the grid is a separate input.

**Grid** (`src/modulation/beatGrid.ts`): `{ version: 1, bpm, firstBeatSec, beatsSec?, barStride,
phaseOffsetBeats, confidence, source, fileIdentity? }`. A static `{bpm, firstBeat}` drifts. At
120 BPM a 0.15 BPM error is more than 200 ms off after 3 minutes. So tracked grids keep one
timestamp per beat (ms-rounded, about 3 KB for a 4-minute track).
`getBeatPosition(mediaTimeSec, grid)` → `{ continuousBeat, phase01, instantBpm }` is the one pure
function for live and offline. It binary-searches `beatsSec`, extrapolates at `bpm` outside it,
and its `phase01` is a positive modulo, so it stays in [0, 1) before `firstBeatSec`. Beat 0 is
`firstBeatSec`. "Downbeat" in v1 means first-beat phase plus `barStride` (default 4), not
detected bars.

**Analysis** (`src/services/beatGrid/`):
1. Loading a soundtrack in the Render tab decodes it (`offlineAudio.decodeAudioFile`, main thread).
2. A lazy chunk (`analyzeAudio.ts`) decimates it to about 11–12 kHz and transfers the copy to a
   one-shot worker (`beatAnalysis.worker.ts`).
3. The worker runs `estimate.ts`:
   - 3-band log spectral flux (30–150 / 150–2000 / 2000–5500 Hz, each normalised)
   - autocorrelation tempo with a log-Gaussian prior around 120 BPM, plus 1/2/4 metrical
     harmonics (these reject 2/3 tempos)
   - Ellis-2007 DP beat tracking with sub-frame peak refinement
   - edge trimming: beats over a beatless intro or outro are dropped, keeping one masked hit
   - the bar phase with the strongest low-band onsets
4. A newer load or ✕ bumps a job counter, so a late result is discarded.
5. Files over 150 MB or 20 minutes are not analysed. The Render tab points at manual / tap
   tempo instead.

The estimator sits behind `BeatGridBackend` (an MIT ML tracker can replace it). There is no AGPL
code. The main chunk carries no DSP: `scripts/check-bundle-size.mjs` fails if it does.

**Media clock** (`mediaBeatClock.ts`, mounted on the live `<video>` in `WebGPUCanvas`):
- The page sends a `BeatClockAnchor { mediaTimeSec, wallMs, playbackRate, playing, durationSec?,
  loop? }` on play / pause / seeked / ratechange / ended / loop wrap, plus a 750 ms heartbeat.
  It sends no per-frame messages.
- `wallMs` is `performance.timeOrigin + performance.now()`, which is comparable across the page
  and the worker, so delivery jitter does not move the beat.
- The anchor's media time comes from `requestVideoFrameCallback` `mediaTime` when a frame is
  fresh. Otherwise it is `currentTime` minus the shared `AudioContext`'s output latency
  (`getOutputTimestamp`) when the element is routed through the audio bus (`audioGraph.ts`).
- The bus extrapolates `anchor + (now − wallMs) × rate` while playing. It freezes while paused
  and wraps at the duration when looping.
- Worker messages: `setBeatGrid { grid, live }` and `syncBeatClock { anchor }`.

**Clock source** (mod matrix → Clock):

| Source | Which clock the grid uses |
|---|---|
| Manual | Never: the typed / tapped BPM on the frame clock |
| Audio file | Always, on whatever element is synced |
| Auto (default) | Only while the synced element plays the analysed file (same identity, else a duration match within 0.25 s). Otherwise manual. |

Sources are never blended (`resolveBeatClock`). Below confidence 0.35 the badge turns amber. Tap
tempo sets the manual BPM and switches to Manual. ×2 / ÷2 edit the file grid (midpoints / every
other beat), or the manual BPM in Manual. ◀ ▶ nudge `phaseOffsetBeats` by 0.05 beat, within ±0.5.
The analysis data is never rewritten by a nudge.

**Offline (#1401):** `beginOfflineRender` switches the realm's bus to the offline beat clock.
`renderFrameAt(t)` reads `getBeatPosition(t, grid)`, because the job's `t` is the soundtrack's
media time. Offline frames run in the renderer's realm, which is the worker by default and the
page with `?renderer=main`. That is the same realm as the bus. `setBeatGrid` is sent whenever the
grid changes, so it precedes the `beginOfflineRender` RPC on the same port; on the page it is
applied synchronously. In Auto, offline renders use the grid even with no live element: the grid
is the soundtrack's by construction.

**Known skew:** MP3/AAC encoder priming can offset decoded time from `<audio>.currentTime` by
10–50 ms. It is not corrected automatically in v1; nudge with ◀ ▶.

**Not in v1:** bar/meter detection, live-mic tempo, AudioWorklet tracking, ML backends, and tempo
maps beyond `beatsSec` interpolation.

## AI VJ: grid-quantized auto-transitions

AI VJ / AutoDJ → Auto Transition → Source **Grid (downbeat)** starts each transition ON a
downbeat of the audio-file grid instead of on any onset or on a timer. It reads the same grid and
media clock as the bus (`modulationStore.getBeatSnapshot()` + `getBeatAnchor()`, then
`mediaTimeAt`); there is no second beat clock and nothing new is sent to the render worker.

| Setting | Meaning |
|---|---|
| Start every N bars (1 / 2 / 4 / 8 / 16) | Relative: the first downbeat after the run starts, then N bars after the last start. |
| Align to phrase | Absolute: only bars whose index `% N == 0` (bar 0 = first downbeat; `grid.barStride` beats per bar). |
| Duration (beats) | Fade length, converted with the grid BPM and playback rate when the fade starts (`beatsToMs`). |
| If there is no grid | Timer (default) or Audio beat (the onset detector). "Listen to" picks the microphone (default), shader sound or the source video, here and for the Audio Beat source. |

**Timing.** `src/services/gridQuantize.ts` is pure: `nextQuantizedStart(nowMediaSec, grid,
{everyBars, beatsPerBar?, phrase?, afterBar?})` and `beatsToMs`. It works for tracked grids
(`beatsSec`) as well as static ones and includes `phaseOffsetBeats`, as the bus does. The
orchestrator (`source: 'grid'`) fires on the tick at or just before the boundary (lookahead = one
frame, widened to the frame time, at most 50 ms) and times the fade from the downbeat itself, so
the `TransitionHoldRequest` / `mix` start on the boundary, within a frame at 60 fps. A fade that
ends on a later downbeat chains: the next start is allowed on that exact downbeat.

**Seek, loop, pause.** A media-time jump the wall clock cannot explain (> 0.25 s: seek or loop
wrap) re-bases the search and forgets the last bar. Boundaries jumped over are never fired for, and
a boundary is never fired twice. Paused media waits (the badge says "paused"); it does not fall
back. "Next transition ▸" and MIDI/OSC triggers stay immediate, not quantized.

**Fallback.** The grid drives only while `gridAvailability` says so: a grid exists, its
confidence is at least `LOW_CONFIDENCE` (0.35) and the media clock is live (Auto clock source:
the grid's file is the playing one). Otherwise the run uses the chosen fallback, with the duration
taken as the same beats at the hand-set BPM, and the badge in the panel says why ("No beat grid",
"Low grid confidence (NN%)", "Clock source is Manual", "Grid file is not the playing media" → falling
back to timer / audio beats). It switches back by itself when the grid becomes usable. The settings
are not persisted (like the other Auto Transition settings), so the project file is unchanged.

## Persistence

Project file schema v3 (`src/contracts/project_file.json`) added a required `modulation: Route[]`
(at most 256, unique ids, slot 0..5). `migrateV2ToV3` adds `modulation: []`; v1 and the legacy
v0 formats step through it, so old files still import. On import, routes whose slot is empty
after the shader check are dropped with a warning; a project replaces the whole bus.

Schema v4 adds a required `tempo: { bpm, clockSource, beatGrid? }`. The grid has no audio bytes;
`fileIdentity` names its file. On import, the BPM and clock source apply at once. A saved grid is
reused, with its edits, when the same file is loaded again, instead of being re-analysed.
`migrateV3ToV4` adds `{ bpm: 120, clockSource: 'auto' }` and no grid. v3 never stored a tempo,
so this gives identical LFO values (tested over 0–10 s); a grid would move beats onto the
media clock.

## UI

* "∿" (Modulate…) next to each slot param slider opens the panel pre-targeted at that param.
* The panel (`ModMatrixPanel`, lazy chunk `mod-matrix`) is a sources × targets grid: add a source
  from the presets, tick a cell to create a route, then set depth, offset and curve. The clock
  bar at the top holds the clock source, the BPM (typed, or the analysed file's with its
  confidence), the live bar.beat of a file grid, Tap, ×2, ÷2 and the nudge. Esc or ✕ closes it.
