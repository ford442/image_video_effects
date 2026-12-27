import { createAudioChannel, type AudioChannelKind, type AudioChannelWriter } from '../../renderer/audioChannel/channel';
import { createAudioChannelReader, createAudioChannelWriter } from '../../renderer/audioChannel/transports';
import { RESUME_LEAD_MS, StreamPlayer } from './streamPlayer';

const RATE = 48_000;
const QUANTUM = 128;
const BLOCK = 512;
const LEVEL = 0.5;
const STEP = (2 * Math.PI * 440) / RATE;
/** The largest step the tone itself takes from one sample to the next, with room for a fade. */
const MAX_STEP = LEVEL * STEP * 1.1;
const RESUME_BLOCKS = Math.ceil((RESUME_LEAD_MS / 1000) * RATE / BLOCK);

class Rig {
  readonly player = new StreamPlayer(RATE);
  readonly out: number[] = [];
  private readonly left = new Float32Array(QUANTUM);
  private readonly right = new Float32Array(QUANTUM);

  stream(): Tone {
    const ends = createAudioChannel(true);
    this.player.connect(createAudioChannelReader(ends.player));
    return new Tone(createAudioChannelWriter(ends.producer));
  }

  /** Run `quanta` render quanta; false when the player says it is finished. */
  run(quanta: number): boolean {
    let alive = true;
    for (let q = 0; q < quanta; q++) {
      this.left.fill(9); // whatever was there must not leak through
      this.right.fill(9);
      alive = this.player.process(this.left, this.right);
      for (let i = 0; i < QUANTUM; i++) {
        expect(this.right[i]).toBeCloseTo(-(this.left[i] ?? NaN), 6);
        this.out.push(this.left[i] ?? NaN);
      }
    }
    return alive;
  }

  worstStep(): number {
    return this.out.reduce((worst, x, i) => Math.max(worst, Math.abs(x - (i ? this.out[i - 1]! : 0))), 0);
  }

  peak(from: number, to = this.out.length): number {
    return Math.max(0, ...this.out.slice(from, to).map(Math.abs));
  }
}

/** Writes a 440 Hz sine; the right channel is inverted. */
class Tone {
  frame = 0;
  constructor(readonly writer: AudioChannelWriter) {}
  write(blocks: number): void {
    for (let b = 0; b < blocks; b++) {
      const pcm = new Float32Array(BLOCK * 2);
      for (let i = 0; i < BLOCK; i++) {
        pcm[i * 2] = LEVEL * Math.sin(STEP * (this.frame + i));
        pcm[i * 2 + 1] = -(pcm[i * 2] ?? 0);
      }
      expect(this.writer.write(pcm)).toBe(true);
      this.frame += BLOCK;
    }
  }
}

describe('StreamPlayer', () => {
  test('waits for the lead, fades in, then passes samples through unchanged', () => {
    const rig = new Rig();
    const tone = rig.stream();
    tone.write(RESUME_BLOCKS - 1);
    rig.run(10);
    expect(rig.peak(0)).toBe(0);
    expect(tone.writer.playedFrames()).toBe(0); // nothing used up while waiting

    tone.write(1);
    const start = rig.out.length;
    rig.run(RESUME_BLOCKS * 4);
    expect(rig.worstStep()).toBeLessThan(MAX_STEP);
    for (let i = 600; i < RESUME_BLOCKS * BLOCK; i++) {
      expect(rig.out[start + i]).toBeCloseTo(LEVEL * Math.sin(STEP * i), 5);
    }
    expect(tone.writer.underruns()).toBe(0);
  });

  test('an underrun ramps to silence, repeats nothing, and resumes where the stream stopped', () => {
    const rig = new Rig();
    const tone = rig.stream();
    tone.write(RESUME_BLOCKS);
    rig.run(RESUME_BLOCKS * 4);
    const dry = rig.out.length;
    rig.run(20);
    expect(tone.writer.underruns()).toBe(1);
    expect(rig.peak(dry + 0.005 * RATE + 1)).toBe(0);

    // One late block is not enough to start again, and the gap stays one underrun.
    tone.write(1);
    rig.run(20);
    expect(rig.peak(dry + 0.005 * RATE + 1)).toBe(0);
    expect(tone.writer.underruns()).toBe(1);

    tone.write(RESUME_BLOCKS - 1);
    const again = rig.out.length;
    rig.run(RESUME_BLOCKS * 4);
    expect(rig.worstStep()).toBeLessThan(MAX_STEP);
    const at = 700;
    expect(rig.out[again + at]).toBeCloseTo(LEVEL * Math.sin(STEP * (RESUME_BLOCKS * BLOCK + at)), 4);
  });

  test('running dry in the middle of a quantum does not step either', () => {
    for (let cut = 1; cut < 60; cut += 7) {
      const rig = new Rig();
      const tone = rig.stream();
      tone.write(RESUME_BLOCKS);
      const odd = new Float32Array(cut * 2);
      for (let i = 0; i < cut; i++) {
        odd[i * 2] = LEVEL * Math.sin(STEP * (tone.frame + i));
        odd[i * 2 + 1] = -(odd[i * 2] ?? 0);
      }
      tone.writer.write(odd);
      rig.run(RESUME_BLOCKS * 4 + 10);
      expect(rig.worstStep()).toBeLessThan(MAX_STEP);
      expect(rig.peak(rig.out.length - QUANTUM)).toBe(0);
    }
  });

  test('stop fades out over real samples, then reports that it is done', () => {
    const rig = new Rig();
    const tone = rig.stream();
    tone.write(RESUME_BLOCKS * 2);
    rig.run(RESUME_BLOCKS * 4);
    rig.player.stop();
    const stop = rig.out.length;
    expect(rig.run(2)).toBe(true);
    expect(rig.peak(stop)).toBeGreaterThan(0.1);
    expect(rig.run(20)).toBe(false);
    expect(rig.peak(stop + 0.02 * RATE + QUANTUM)).toBe(0);
    expect(rig.worstStep()).toBeLessThan(MAX_STEP);
    // Never started at all: done at once.
    const idle = new Rig();
    idle.player.stop();
    expect(idle.run(1)).toBe(false);
  });

  test('a new stream (rebuilt renderer) takes over once the old one is drained, without a click', () => {
    const rig = new Rig();
    const old = rig.stream();
    old.write(RESUME_BLOCKS);
    rig.run(4);
    const next = rig.stream(); // the old renderer died without ending its stream
    next.write(RESUME_BLOCKS);
    rig.run(RESUME_BLOCKS * 8 + 10);
    expect(old.writer.playedFrames()).toBe(old.frame);
    expect(next.writer.playedFrames()).toBe(next.frame);
    expect(rig.worstStep()).toBeLessThan(MAX_STEP);
  });

  test('the late end of a stream, shorter than the lead, is used up unheard', () => {
    const rig = new Rig();
    const tone = rig.stream();
    tone.write(1);
    rig.run(4);
    expect(tone.writer.playedFrames()).toBe(0);
    tone.writer.end();
    rig.run(6);
    expect(tone.writer.playedFrames()).toBe(BLOCK);
    expect(tone.writer.underruns()).toBe(0);
    expect(rig.peak(0)).toBe(0);

    // The same stream can go on (another sound shader), at the position it had.
    tone.write(RESUME_BLOCKS);
    const again = rig.out.length;
    rig.run(8);
    expect(rig.out[again + 700]).toBeCloseTo(LEVEL * Math.sin(STEP * (BLOCK + 700)), 4);
  });

  test('works the same over a MessagePort', async () => {
    const ends = createAudioChannel(false);
    const kind: AudioChannelKind = ends.player.kind;
    expect(kind).toBe('port');
    const rig = new Rig();
    rig.player.connect(createAudioChannelReader(ends.player));
    const tone = new Tone(createAudioChannelWriter(ends.producer));
    tone.write(RESUME_BLOCKS);
    await vi.waitFor(() => {
      rig.run(1);
      expect(rig.peak(0)).toBeGreaterThan(0);
    });
    rig.run(RESUME_BLOCKS * 4 + 10);
    await vi.waitFor(() => expect(tone.writer.underruns()).toBe(1));
    expect(rig.worstStep()).toBeLessThan(MAX_STEP);
    rig.player.close();
    tone.writer.close();
  });
});
