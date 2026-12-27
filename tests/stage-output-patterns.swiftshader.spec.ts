/**
 * Stage test patterns (#1955): pixel probes of every pattern on two outputs at once, on a
 * software WebGPU device. docs/STAGE_OUTPUTS.md.
 *
 * As in stage-output-mapping: the product's OutputPresenter, bundled into a blank page, needs only
 * the sources. The last tests pick the patterns in the panel of the running app, in both render
 * threads, and need a production build: `npm run build && npm run test:engine2`.
 */
import { readFile } from 'node:fs/promises';
import { build } from 'esbuild';
import { expect, test, type Page } from '@playwright/test';
import {
  installGpuUncapturedErrorHook,
  readGpuUncapturedErrors,
  startStaticServer,
  stopStaticServer,
  waitForBootDefaultShader,
} from './helpers/rendererHarness';
import { applyMat3, squareToQuad, type Mat3, type Quad, type Vec2 } from '../src/output/homography';
import { defaultOutputConfig, TEST_PATTERNS, type OutputConfig, type TestPattern } from '../src/output/outputConfig';

const ORIGIN = 'http://localhost:3479';
const W = 640;
const H = 360;
type Rgb = [number, number, number];

/** The program is one flat colour that no pattern uses (linear light). */
const PROGRAM: Rgb = [0.5, 0.1, 0.4];
const LIFT = 0.1;
const RAMP = 0.4;

// ── Two overlapping outputs: a corner pin (full-screen pass) and a mesh (triangle pass) ──────────

const PINS: [Quad, Quad] = [
  [[0.06, 0.05], [0.97, 0.02], [0.94, 0.97], [0.03, 0.92]],
  [[0.02, 0.03], [0.95, 0.06], [0.98, 0.94], [0.05, 0.98]],
];
const blend = { ...defaultOutputConfig().blend, curve: 1, blackLift: LIFT };
const RIG: [OutputConfig, OutputConfig] = [
  { ...defaultOutputConfig(), corners: PINS[0], crop: { x: 0, y: 0, width: 0.625, height: 1 }, blend: { ...blend, right: RAMP } },
  {
    ...defaultOutputConfig(), corners: PINS[1], crop: { x: 0.375, y: 0, width: 0.625, height: 1 }, blend: { ...blend, left: RAMP },
    // A millionth of the output is no visible warp, but it takes the triangle path.
    mesh: { cols: 3, rows: 3, offsets: Array.from({ length: 9 }, (_, i): Vec2 => (i === 4 ? [1e-6, 0] : [0, 0])) },
  },
];

let bundle = '';
test.beforeAll(async () => {
  const result = await build({
    stdin: { contents: "export { OutputPresenter } from './src/renderer/webgpu/outputs';", resolveDir: process.cwd(), loader: 'ts' },
    bundle: true, write: false, format: 'iife', globalName: 'pxOutputs',
    plugins: [{
      name: 'raw',
      setup(b) {
        b.onResolve({ filter: /\?raw$/ }, (a) => ({ path: new URL(a.path.slice(0, -4), `file://${a.resolveDir}/`).pathname, namespace: 'raw' }));
        b.onLoad({ filter: /.*/, namespace: 'raw' }, async (a) => ({ contents: await readFile(a.path, 'utf8'), loader: 'text' }));
      },
    }],
  });
  bundle = result.outputFiles[0]?.text ?? '';
});

type Image = Uint8Array;

/**
 * Both outputs attached to one presenter; per entry of `frames`, both are configured, drawn in one
 * frame and read back. One device for all of them: setting one up is what takes the time.
 */
async function render(page: Page, frames: OutputConfig[][]): Promise<Image[][]> {
  await page.route(`${ORIGIN}/**`, (route) => route.fulfill({ contentType: 'text/html', body: '<!doctype html><title>stage patterns</title>' }));
  await page.goto(`${ORIGIN}/`);
  await page.addScriptTag({ content: bundle });
  const result = await page.evaluate(async ({ frames, colour, W, H }) => {
    const adapter = await navigator.gpu.requestAdapter();
    if (!adapter) throw new Error('Software WebGPU adapter required');
    const device = await adapter.requestDevice();
    const errors: string[] = [];
    device.addEventListener('uncapturederror', (e) => errors.push(e.error.message));
    device.pushErrorScope('validation');
    const program = device.createTexture({ size: [4, 4], format: 'rgba32float', usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST });
    device.queue.writeTexture({ texture: program }, new Float32Array(Array.from({ length: 16 }, () => [...colour, 1]).flat()), { bytesPerRow: 64 }, [4, 4]);
    const presenter = new (window as any).pxOutputs.OutputPresenter();
    (frames[0] ?? []).forEach((config, i) => {
      const r = presenter.attach(device, `stage-${i + 1}`, new OffscreenCanvas(W, H), { width: W, height: H }, config, 'rgba8unorm');
      if (!r.ok) throw new Error(r.error);
    });
    // Pixels cross to the test as base64: millions of JSON numbers would be slow.
    const base64 = (bytes: Uint8Array) => {
      let text = '';
      for (let i = 0; i < bytes.length; i += 0x8000) text += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
      return btoa(text);
    };
    const images: string[][] = [];
    for (const configs of frames) {
      configs.forEach((config, i) => presenter.setConfig(`stage-${i + 1}`, config));
      const encoder = device.createCommandEncoder();
      presenter.encode(encoder, program, false);
      device.queue.submit([encoder.finish()]);
      const shots: string[] = [];
      for (let i = 0; i < configs.length; i++) {
        const r = await presenter.capture(`stage-${i + 1}`, program, false);
        if (!r.ok) throw new Error(r.error);
        shots.push(base64(r.rgba as Uint8Array));
      }
      images.push(shots);
    }
    const scope = await device.popErrorScope();
    return { images, errors: scope ? [...errors, scope.message] : errors };
  }, { frames, colour: PROGRAM, W, H });
  expect(result.errors).toEqual([]);
  return result.images.map((shots) => shots.map((text) => new Uint8Array(Buffer.from(text, 'base64'))));
}

// ── Probes, in surface UV ────────────────────────────────────────────────────

const encode = (linear: number) => Math.round(Math.min(1, Math.max(0, linear)) ** (1 / 2.2) * 255);

class Probe {
  private readonly forward: Mat3;
  constructor(private readonly image: Image, private readonly output: 0 | 1) {
    this.forward = squareToQuad(PINS[output]) as Mat3;
  }

  /** Program u → this output's surface u. */
  u(program: number): number {
    return (program - RIG[this.output].crop.x) / RIG[this.output].crop.width;
  }

  /** Surface u at `t` across the shared strip: 0 at this output's edge, 1 at the ramp's inner end. */
  strip(t: number): number {
    return this.output === 0 ? 1 - RAMP * t : RAMP * t;
  }

  private pixel(s: Vec2): Vec2 {
    const p = applyMat3(this.forward, s) as Vec2;
    return [Math.floor(p[0] * W), Math.floor(p[1] * H)];
  }

  private rgb(x: number, y: number): Rgb {
    const i = (y * W + x) * 4;
    return [...this.image.subarray(i, i + 3)] as Rgb;
  }

  at(s: Vec2): Rgb {
    return this.rgb(...this.pixel(s));
  }

  /** Linear light expected at `s`, through a straight ramp and the black lift unless `raw`. */
  expect(s: Vec2, linear: Rgb, options: { raw?: boolean; tol?: number } = {}): void {
    const t = (this.output === 0 ? 1 - s[0] : s[0]) / RAMP;
    const weight = options.raw ? 1 : Math.min(1, t);
    const lift = options.raw || t < 1 ? 0 : LIFT ** 2.2;
    const got = this.at(s);
    linear.forEach((c, k) => {
      const want = encode(lift + c * weight * (1 - lift));
      expect(Math.abs((got[k] as number) - want), `output ${this.output + 1} at ${s.join(', ')}: got ${got.join(' ')}, channel ${k} should be ${want}`)
        .toBeLessThanOrEqual(options.tol ?? 4);
    });
  }

  /** A thin line passes `s`: some pixel next to it satisfies `test`. */
  near(s: Vec2, test: (c: Rgb) => boolean): boolean {
    const [x, y] = this.pixel(s);
    return [-1, 0, 1].some((dy) => [-1, 0, 1].some((dx) => test(this.rgb(x + dx, y + dy))));
  }
}

const grey = (v: number): Rgb => [v, v, v];
/** The digits as a person would draw them; not the shader's bit masks. */
const DIGITS = [
  ['.#.', '##.', '.#.', '.#.', '###'],
  ['###', '..#', '###', '#..', '###'],
  ['###', '..#', '###', '..#', '###'],
  ['#.#', '#.#', '###', '..#', '..#'],
] as const;
const CORNER_COLOURS: Rgb[] = [[1, 0.05, 0.05], [0.05, 1, 0.05], [0.1, 0.2, 1], [1, 0.9, 0]];

/** Program points in both crops' unblended or blended parts, at the middle of a grid cell. */
const cells = (p: Probe): Vec2[] => [0.2, 0.5, 0.8].map((s) => [p.u((Math.floor((RIG[0].crop.width * s + (p.u(0) < 0 ? 0.375 : 0)) * 16) + 0.5) / 16), 3.5 / 16]);

const CHECKS: Record<TestPattern, (p: Probe) => void> = {
  none: (p) => {
    for (const s of [[0.2, 0.3], [0.5, 0.5], [0.8, 0.7]] as Vec2[]) p.expect(s, PROGRAM);
  },
  grid: (p) => {
    for (const s of cells(p)) p.expect(s, grey(0.08));
    expect(p.near([p.strip(0.9), 0.25], (c) => c[1] > 200)).toBe(true); // a bold line, 1/4 of the program
    // Not a crosshatch: nothing on the diagonal.
    const d = p.u(0) < 0 ? 12.5 / 16 : 3.5 / 16;
    p.expect([p.u(d), d], grey(0.08));
  },
  crosshatch: (p) => {
    const d = p.u(0) < 0 ? 12.5 / 16 : 3.5 / 16;
    expect(p.near([p.u(d), d], (c) => c[1] > 200)).toBe(true);
    p.expect([p.u(d), 5.5 / 16], grey(0.08));
  },
  bars: (p) => {
    const colours: Rgb[] = [[1, 1, 1], [1, 1, 0], [0, 1, 1], [0, 1, 0], [1, 0, 1], [1, 0, 0], [0, 0, 1]];
    colours.forEach((c, i) => {
      const s = p.u((i + 0.5) / 7);
      if (s > 0.02 && s < 0.98) p.expect([s, 0.4], c.map((v) => (v * 0.75) ** 2.2) as Rgb);
    });
  },
  white: (p) => {
    for (const x of [0.05, 0.3, 0.5, 0.7, 0.95]) p.expect([x, 0.5], grey(1));
  },
  black: (p) => {
    // Black in the overlap, lifted to one projector's floor outside it.
    expect(p.at([p.strip(0.5), 0.5])).toEqual([0, 0, 0]);
    p.expect([p.strip(2), 0.5], grey(0), { tol: 1 });
    expect(p.at([p.strip(2), 0.5])[0]).toBeGreaterThan(20);
  },
  align: (p) => {
    expect(p.near([p.strip(1), 3.5 / 16], ([r, , b]) => r < 90 && b > 230)).toBe(true); // cyan: ramp's inner end
    expect(p.near([p.strip(0.004), 3.5 / 16], ([r, , b]) => r > 230 && b < 60)).toBe(true); // orange: crop edge
  },
  blend: (p) => {
    for (const t of [0.15, 0.3, 0.7, 0.9]) p.expect([p.strip(t), 0.5], grey(1));
    for (const t of [1.2, 2]) p.expect([p.strip(t), 0.5], grey(0.02));
    expect(p.near([p.strip(0.5), 0.5], ([r, g, b]) => r > 160 && g < 40 && b < 40)).toBe(true);
  },
  corners: (p) => {
    DIGITS.forEach((rows, i) => {
      const right = i === 1 || i === 2;
      const low = i >= 2;
      rows.forEach((row, y) => [...row].forEach((cell, x) => {
        const s: Vec2 = [(right ? 0.87 : 0.04) + ((x + 0.5) / 3) * 0.09, (low ? 0.67 : 0.08) + ((y + 0.5) / 5) * 0.25];
        p.expect(s, cell === '#' ? (CORNER_COLOURS[i] as Rgb) : grey(0.02), { raw: true });
      }));
      // The bracket along the surface edge.
      p.expect([right ? 0.85 : 0.15, low ? 0.992 : 0.008], CORNER_COLOURS[i] as Rgb, { raw: true });
    });
    p.expect([0.5, 0.5], grey(0.02), { raw: true });
  },
};

test('every pattern renders on each output, whatever the other one shows', async ({ page }) => {
  // Frame i: pattern i on the first output, pattern i + 1 on the second. Each output shows all of them.
  const pairs = TEST_PATTERNS.map((p, i) => [p, TEST_PATTERNS[(i + 1) % TEST_PATTERNS.length] as TestPattern] as const);
  const frames = await render(page, pairs.map((pair) => RIG.map((c, k) => ({ ...c, testPattern: pair[k] as TestPattern }))));
  for (const [i, pair] of pairs.entries()) {
    for (const k of [0, 1] as const) {
      await test.step(`${pair[k]} on output ${k + 1}`, () => CHECKS[pair[k]](new Probe(frames[i]![k]!, k)));
    }
  }
});

test('two lined-up blend patterns add up to an even white strip with one red line', async ({ page }) => {
  // No keystone and no lift: one output pixel is one wall pixel (256 of 640 columns are shared).
  const flat = RIG.map((c) => ({ ...defaultOutputConfig(), crop: c.crop, blend: { ...c.blend, blackLift: 0 }, testPattern: 'blend' as const }));
  const [[a, b]] = await render(page, [flat]) as [[Image, Image]];
  const shared = W * RAMP;
  const y = H / 2;
  const sum = (x: number, k: number) => {
    const linear = (image: Image, column: number) => ((image[(y * W + column) * 4 + k] as number) / 255) ** 2.2;
    return linear(a, W - shared + x) + linear(b, x);
  };
  for (let x = 2; x < shared - 2; x++) {
    expect(sum(x, 0)).toBeCloseTo(1, 1);
    if (Math.abs(x + 0.5 - shared / 2) > 3) expect(sum(x, 1)).toBeCloseTo(1, 1);
  }
  expect(sum(shared / 2, 1)).toBeLessThan(0.3);
});

// ── Through the app ──────────────────────────────────────────────────────────

const APP_PORT = 3480;

test.describe('patterns in the running app', () => {
  test.beforeAll(async () => { await startStaticServer(APP_PORT, { isolated: process.env.PX_ISOLATED === '1' }); });
  test.afterAll(async () => { await stopStaticServer(); });

  for (const mode of ['worker', 'main'] as const) {
    test(`a pattern picked in the panel shows on that output only (${mode})`, async ({ page, context }) => {
      test.setTimeout(180_000);
      await installGpuUncapturedErrorHook(page);
      await page.goto(`http://localhost:${APP_PORT}/?renderer=${mode}&testMode=1`, { waitUntil: 'load' });
      await page.waitForFunction(() => (window as any).__pixelocity__?.renderer != null, null, { timeout: 60_000 });
      await waitForBootDefaultShader(page);
      const frames = () => page.evaluate(() => ((window as any).__pixelocity__.renderer.getOutputBackend()?.getOutputStatus() ?? []).map((s: any) => s.framesPresented as number));
      const settled = async (count: number) => {
        const before = await frames();
        await expect.poll(async () => {
          const now = await frames();
          return now.length === count && now.every((n: number, i: number) => n > (before[i] ?? 0) + 2);
        }, { timeout: 60_000 }).toBe(true);
      };
      await page.getByRole('button', { name: /Stage/ }).first().click();
      for (const count of [1, 2]) {
        const popup = context.waitForEvent('page');
        await page.getByRole('button', { name: 'Open stage window' }).click();
        await (await popup).waitForLoadState('load');
        await settled(count);
      }
      const capture = (id: string) => page.evaluate(async (output) => {
        const r = await (window as any).__pixelocity__.renderer.getOutputBackend().captureOutputFrame(output, { width: 320, height: 180 });
        return r.ok ? { rgba: Array.from(r.rgba as Uint8Array), error: null } : { rgba: [] as number[], error: r.error as string };
      }, id);
      const pick = (output: 0 | 1, pattern: TestPattern) => page.getByLabel('Test pattern').nth(output).selectOption(pattern);
      const at = (rgba: number[], x: number, y: number) => rgba.slice((y * 320 + x) * 4, (y * 320 + x) * 4 + 3);

      await pick(0, 'corners');
      await pick(1, 'black');
      await settled(2);
      const [first, second] = [await capture('stage-1'), await capture('stage-2')];
      expect(await readGpuUncapturedErrors(page)).toEqual([]);
      // As in stage-output-b2: some software WebGPU builds cannot map a buffer on the renderer's device.
      test.skip(/external Instance/i.test(first.error ?? ''), `renderer device cannot map buffers here: ${first.error}`);
      expect([first.error, second.error]).toEqual([null, null]);
      expect(at(first.rgba, 1, 1)).toEqual([255, encode(0.05), encode(0.05)]); // corner 1's bracket
      expect(at(first.rgba, 318, 178)).toEqual([encode(0.1), encode(0.2), 255]); // corner 3's
      expect(second.rgba.every((v, i) => v === (i % 4 === 3 ? 255 : 0))).toBe(true);

      await pick(0, 'white');
      await pick(1, 'blend');
      await settled(2);
      expect((await capture('stage-1')).rgba.every((v) => v === 255)).toBe(true);
      expect(at((await capture('stage-2')).rgba, 160, 90)).toEqual([encode(0.02), encode(0.02), encode(0.02)]); // no ramps set
    });
  }
});
