/**
 * mediaBeatClock.ts — keeps the modulation bus's beat clock on a media element (#1513).
 *
 * Sends a BeatClockAnchor on play / pause / seeked / ratechange / ended / loop wrap and a
 * ~1.3 Hz drift-correction heartbeat; the render worker extrapolates between anchors. Never
 * per frame. Anchors are taken from, in order of preference:
 *   - requestVideoFrameCallback's `mediaTime` + `expectedDisplayTime` (video, when fresh);
 *   - `currentTime` minus the output latency of the shared AudioContext, when this element
 *     is routed through it (getOutputTimestamp; the audio bus, audioGraph.ts);
 *   - plain `currentTime`.
 *
 * It also reports whether the element plays the loaded beat-grid file (Auto clock source):
 * the same file identity when the caller knows it, else a duration match within 0.25 s.
 */

import {
  crossRealmNowMs,
  sameFile,
  type BeatClockAnchor,
  type BeatGridFileIdentity,
} from '../../modulation/beatGrid';
import { modulationStore } from '../../modulation/store';
import { getRoutedMediaElement } from '../audioGraph';

export const BEAT_CLOCK_HEARTBEAT_MS = 750;
const TRANSPORT_EVENTS = ['play', 'playing', 'pause', 'seeked', 'ratechange', 'ended', 'loadedmetadata', 'emptied'] as const;

interface VideoFrameMeta {
  mediaTime: number;
  expectedDisplayTime: number;
}
type RvfcVideo = HTMLVideoElement & {
  requestVideoFrameCallback?: (cb: (now: number, meta: VideoFrameMeta) => void) => number;
  cancelVideoFrameCallback?: (handle: number) => void;
};

/** Output latency (s) of the shared context if `el` is routed through it, else 0. */
function outputLatencySec(el: HTMLMediaElement): number {
  const routed = getRoutedMediaElement();
  if (!routed || routed.element !== el) return 0;
  const ctx = routed.context;
  try {
    const ts = ctx.getOutputTimestamp?.();
    if (ts && typeof ts.contextTime === 'number' && Number.isFinite(ts.contextTime)) {
      return Math.max(0, Math.min(0.5, ctx.currentTime - ts.contextTime + (ctx.outputLatency || 0)));
    }
  } catch {
    // getOutputTimestamp can throw on a closed context: fall through.
  }
  return Math.max(0, Math.min(0.5, (ctx.outputLatency || 0) + (ctx.baseLatency || 0)));
}

export interface MediaBeatClockOptions {
  /** The file this element plays, when known (exact Auto-mode matching). */
  identity?: () => BeatGridFileIdentity | undefined;
  heartbeatMs?: number;
  now?: () => number;
}

/** Sample the element's media clock as an anchor. */
export function sampleMediaAnchor(
  el: HTMLMediaElement,
  now: () => number = crossRealmNowMs,
  frame: { mediaTime: number; wallMs: number } | null = null,
): BeatClockAnchor {
  const playing = !el.paused && !el.ended && el.readyState >= 2;
  const duration = Number.isFinite(el.duration) && el.duration > 0 ? el.duration : undefined;
  const rate = Number.isFinite(el.playbackRate) && el.playbackRate > 0 ? el.playbackRate : 1;
  const wallMs = now();
  let mediaTimeSec: number;
  // A video frame presented within the last 250 ms is the most exact anchor.
  if (playing && frame && wallMs - frame.wallMs < 250 && wallMs >= frame.wallMs - 100) {
    mediaTimeSec = frame.mediaTime + ((wallMs - frame.wallMs) / 1000) * rate;
  } else {
    mediaTimeSec = el.currentTime - (playing ? outputLatencySec(el) * rate : 0);
  }
  return {
    mediaTimeSec: Math.max(0, Number.isFinite(mediaTimeSec) ? mediaTimeSec : 0),
    wallMs,
    playbackRate: rate,
    playing,
    ...(duration !== undefined ? { durationSec: duration, loop: !!el.loop } : {}),
  };
}

/** Attach the beat clock to `el`. Returns the detach function. */
export function attachMediaBeatClock(el: HTMLMediaElement, options: MediaBeatClockOptions = {}): () => void {
  const now = options.now ?? crossRealmNowMs;
  let frame: { mediaTime: number; wallMs: number } | null = null;
  let lastMedia = -1;

  const updateIsSource = () => {
    const grid = modulationStore.getBeatSnapshot().fileGrid;
    const id = grid?.fileIdentity;
    let match = false;
    if (id) {
      const known = options.identity?.();
      match = known ? sameFile(known, id) : Number.isFinite(el.duration) && Math.abs(el.duration - id.durationSec) < 0.25;
    }
    modulationStore.setFileIsSource(match);
  };

  const send = () => {
    const anchor = sampleMediaAnchor(el, now, frame);
    lastMedia = anchor.mediaTimeSec;
    modulationStore.syncBeatClock(anchor);
  };
  const onTransport = () => {
    updateIsSource();
    send();
  };
  for (const type of TRANSPORT_EVENTS) el.addEventListener(type, onTransport);

  // Heartbeat: drift correction, and loop wraps (which fire no seeked in every browser).
  const timer = setInterval(() => {
    const prev = lastMedia;
    send();
    if (prev >= 0 && lastMedia + 0.05 < prev) updateIsSource();
  }, options.heartbeatMs ?? BEAT_CLOCK_HEARTBEAT_MS);

  const video = el as RvfcVideo;
  let rvfc: number | null = null;
  const onFrame = (_t: number, meta: VideoFrameMeta) => {
    frame = { mediaTime: meta.mediaTime, wallMs: (performance.timeOrigin || 0) + meta.expectedDisplayTime };
    rvfc = video.requestVideoFrameCallback?.(onFrame) ?? null;
  };
  if (typeof video.requestVideoFrameCallback === 'function') rvfc = video.requestVideoFrameCallback(onFrame);

  // A grid loaded later re-checks the identity.
  const offGrid = modulationStore.subscribeBeat(() => {
    const before = modulationStore.getBeatSnapshot().fileIsSource;
    updateIsSource();
    if (modulationStore.getBeatSnapshot().fileIsSource !== before) send();
  });

  updateIsSource();
  send();
  return () => {
    for (const type of TRANSPORT_EVENTS) el.removeEventListener(type, onTransport);
    clearInterval(timer);
    offGrid();
    if (rvfc !== null) video.cancelVideoFrameCallback?.(rvfc);
    modulationStore.setFileIsSource(false);
    modulationStore.syncBeatClock(null);
  };
}
