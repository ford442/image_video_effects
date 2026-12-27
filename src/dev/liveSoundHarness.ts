/**
 * liveSoundHarness.ts — `?testMode=1`: does a live recording keep picture and sound together
 * (#1952)? A canvas that flashes and a sound that clicks one playback lead later, as the renderer
 * and its player would, through the app's own recorders. No GPU, so it runs in real time anywhere.
 */

import { loadGpuEncoder } from '../recording/gpuEncodeSupport';
import { openSoundCapture, startSoundRecorder } from '../recording/liveSound';
import { AUDIO_LEAD_MS } from '../renderer/webgpu/audioOutScheduler';
import { acquireSharedAudioContext, setShaderAudioInput } from '../services/audioGraph';

export interface LiveSyncRequest {
  /** Which of the two recorders. */
  gpuEncode: boolean;
  seconds: number;
}

/** Record `seconds` with a flash and its click every second; the WebM as base64. */
export async function recordLiveSync({ gpuEncode, seconds }: LiveSyncRequest): Promise<string> {
  const context = acquireSharedAudioContext();
  await context.resume();
  const canvas = document.createElement('canvas');
  canvas.width = 128;
  canvas.height = 128;
  const picture = canvas.getContext('2d');
  if (!picture) throw new Error('no 2D context');
  const sound = context.createGain();
  setShaderAudioInput(sound);

  let nextFlash = performance.now() + 700;
  const paint = () => {
    const flash = performance.now() >= nextFlash;
    picture.fillStyle = flash ? '#fff' : '#000';
    picture.fillRect(0, 0, 128, 128);
    if (flash) {
      nextFlash += 1000;
      const click = context.createConstantSource();
      click.offset.value = 0.8;
      click.connect(sound);
      click.start(context.currentTime + AUDIO_LEAD_MS / 1000);
      click.stop(context.currentTime + AUDIO_LEAD_MS / 1000 + 0.002);
    }
  };
  let frame = 0;

  try {
    let recorder: { stop(): Promise<Blob> } | null;
    if (gpuEncode) {
      const { canvasFrameSource, GpuEncodeRecorder } = await loadGpuEncoder();
      const source = canvasFrameSource(canvas);
      // Painted when it is taken: the recorder skips frames on a slow host, and the flash is only one.
      recorder = await GpuEncodeRecorder.start({ kind: 'canvas', grab: (t) => { paint(); return source.grab(t); } }, {
        width: 128, height: 128, fps: 60, bitrate: 1_000_000, sound: await openSoundCapture(),
      });
    } else {
      const loop = () => {
        paint();
        frame = requestAnimationFrame(loop);
      };
      loop();
      recorder = startSoundRecorder(canvas, 60, 1_000_000);
    }
    if (!recorder) throw new Error('this browser cannot encode the recording');
    await new Promise((resolve) => { setTimeout(resolve, seconds * 1000); });
    const bytes = new Uint8Array(await (await recorder.stop()).arrayBuffer());
    let binary = '';
    for (let i = 0; i < bytes.length; i += 0x8000) binary += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
    return btoa(binary);
  } finally {
    cancelAnimationFrame(frame);
    setShaderAudioInput(null);
  }
}
