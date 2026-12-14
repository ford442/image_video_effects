/**
 * Unit tests for thumbnail generator CLI helpers (node --test).
 */
const { describe, it } = require('node:test');
const assert = require('node:assert/strict');
const {
  parseArgs,
  hasExistingThumbnail,
  classifyFailure,
  extractDefaultParams,
  warmupFramesForShader,
  SIM_WARMUP_FRAMES,
  HISTORY_RING_WARMUP_FRAMES,
  WARMUP_SHADER_IDS,
  applyAttractPriority,
  hasFourLiveParams,
  loadAttractPriorityIds,
  readShaderSource,
  chromiumArgs,
  launchOptions,
  captureHostFor,
  withListCategory,
  loadAllCatalogShaders,
  capturedOn,
} = require('./generate-shader-thumbnails');
const { SWIFTSHADER_WEBGPU_ARGS } = require('./lib/swiftshaderArgs');
const path = require('path');
const frameAnalysis = require('./lib/thumbnailFrameAnalysis');

describe('generate-shader-thumbnails', () => {
  it('parseArgs defaults to app engine and all-catalog', () => {
    const args = parseArgs([]);
    assert.equal(args.engine, 'app');
    assert.equal(args.category, 'all-catalog');
    assert.equal(args.frames, 60);
    assert.equal(args.size, 256);
    assert.equal(args.quality, 'battery');
  });

  it('parseArgs --priority=attract', () => {
    const args = parseArgs(['--priority=attract']);
    assert.equal(args.priority, 'attract');
  });

  it('parseArgs --missing sets skipExisting', () => {
    const args = parseArgs(['--missing']);
    assert.equal(args.missing, true);
    assert.equal(args.skipExisting, true);
  });

  it('parseArgs --force is distinct from missing', () => {
    const args = parseArgs(['--force', '--missing']);
    assert.equal(args.force, true);
    assert.equal(args.skipExisting, true);
  });

  it('parseArgs shard and engine', () => {
    const args = parseArgs(['--shard=1/4', '--engine=minimal', '--limit=10']);
    assert.equal(args.shardIndex, 1);
    assert.equal(args.shardCount, 4);
    assert.equal(args.engine, 'minimal');
    assert.equal(args.limit, 10);
  });

  it('minimal engine is documented and constrained to generative captures', () => {
    const source = require('fs').readFileSync(
      require('path').join(__dirname, 'generate-shader-thumbnails.js'),
      'utf8',
    );
    assert.match(source, /args\.engine === 'minimal'/);
    assert.match(source, /args\.category !== 'generative'/);
  });

  it('parseArgs accepts an explicit retry ID list', () => {
    const args = parseArgs(['--force', '--ids=alpha-hdr-bloom-chain, gen-barnsley-fern']);
    assert.equal(args.force, true);
    assert.deepEqual(args.ids, ['alpha-hdr-bloom-chain', 'gen-barnsley-fern']);
  });

  it('hasExistingThumbnail requires manifest and png', () => {
    const fs = require('fs');
    const path = require('path');
    const pngPath = path.join(__dirname, '..', 'public', 'thumbnails');
    const existing = fs.readdirSync(pngPath).find(f => f.endsWith('.png'));
    if (existing) {
      const id = existing.replace('.png', '');
      assert.equal(hasExistingThumbnail(id, { [id]: {} }), true);
    }
    assert.equal(hasExistingThumbnail('nonexistent-shader-id-xyz', { foo: {} }), false);
  });

  it('classifyFailure maps compile and error frame reasons', () => {
    assert.equal(classifyFailure('compile: line 1 error'), 'compile');
    assert.equal(classifyFailure('black_frame'), 'black_frame');
    assert.equal(classifyFailure('magenta_frame'), 'magenta_frame');
    assert.equal(classifyFailure('error_frame'), 'error_frame');
    assert.equal(classifyFailure('no GPU adapter'), 'gpu_unavailable');
  });

  it('warmupFramesForShader boosts simulation and multipass shaders', () => {
    assert.equal(warmupFramesForShader({ id: 'plasma', category: 'generative' }, 60), 60);
    assert.equal(warmupFramesForShader({ id: 'wave-tank', category: 'simulation' }, 60), 120);
    const multipassId = WARMUP_SHADER_IDS.size > 0 ? [...WARMUP_SHADER_IDS][0] : 'ripple-tank';
    assert.equal(warmupFramesForShader({ id: multipassId, category: 'distortion' }, 60), 120);
  });

  it('warmupFramesForShader covers sim, multipass and history-ring from the definition', () => {
    assert.equal(SIM_WARMUP_FRAMES, 120);
    assert.equal(HISTORY_RING_WARMUP_FRAMES, 60);
    // sim: category, or an opted-in sim ring
    assert.equal(warmupFramesForShader({ id: 'a', category: 'simulation' }, 60), 120);
    assert.equal(warmupFramesForShader({ id: 'a', category: 'artistic', simRing: { stateCount: 4096 } }, 60), 120);
    // multipass / graph: the registry parsed from multipassRegistry.ts, not a list in this file
    assert.ok(WARMUP_SHADER_IDS.size > 0, 'multipass registry parsed');
    for (const id of [...WARMUP_SHADER_IDS].slice(0, 5)) assert.equal(warmupFramesForShader({ id, category: 'image' }, 60), 120, id);
    // history ring: requiresHistoryRing in the definition → at least 60, however low --frames is
    assert.equal(warmupFramesForShader({ id: 'h', category: 'post-processing', requiresHistoryRing: true }, 60), 60);
    assert.equal(warmupFramesForShader({ id: 'h', category: 'post-processing', requiresHistoryRing: true }, 20), 60);
    assert.equal(warmupFramesForShader({ id: 'h', category: 'post-processing', requiresHistoryRing: true }, 90), 90);
    assert.equal(warmupFramesForShader({ id: 'h', requiresHistoryRing: true }, 20, { historyFrames: 45 }), 45);
    assert.equal(warmupFramesForShader({ id: 'p', category: 'image' }, 20), 20);
    // a shader that is both keeps the longer warm-up
    assert.equal(warmupFramesForShader({ id: 'b', category: 'simulation', requiresHistoryRing: true }, 60), 120);
    assert.equal(warmupFramesForShader({ id: 'b', category: 'simulation' }, 60, { simFrames: 200 }), 200);
  });

  it('warmupFramesForShader honours capture.warmupFrames, up or down, and ignores nonsense', () => {
    assert.equal(warmupFramesForShader({ id: 's', category: 'simulation', capture: { warmupFrames: 400 } }, 60), 400);
    assert.equal(warmupFramesForShader({ id: 's', category: 'simulation', capture: { warmupFrames: 30 } }, 60), 30);
    assert.equal(warmupFramesForShader({ id: 'h', requiresHistoryRing: true, capture: { warmupFrames: 24 } }, 60), 24);
    for (const bad of [0, -5, 2.5, '90', null]) {
      assert.equal(warmupFramesForShader({ id: 's', category: 'simulation', capture: { warmupFrames: bad } }, 60), 120, String(bad));
    }
  });

  it('isErrorFrame detects black and magenta frames', () => {
    assert.equal(frameAnalysis.isErrorFrame({ meanLuminance: 0, activePixelRatio: 0 }), true);
    assert.equal(
      frameAnalysis.isErrorFrame({ meanLuminance: 0.5, activePixelRatio: 0.5, magentaPixelRatio: 0.9 }),
      true,
    );
    assert.equal(
      frameAnalysis.isErrorFrame({ meanLuminance: 0.5, activePixelRatio: 0.5, magentaPixelRatio: 0.01 }),
      false,
    );
    assert.equal(
      frameAnalysis.isErrorFrame({ meanLuminance: 0.2, activePixelRatio: 0.4, magentaPixelRatio: 0.2 }),
      false,
      'intentional partial magenta palettes are not error frames',
    );
  });

  it('applyAttractPriority puts attract pool ids first', () => {
    const priority = loadAttractPriorityIds();
    assert.ok(priority.length > 0);
    const shaders = [
      { id: 'long-tail-z', category: 'image', params: [] },
      { id: priority[0], category: 'generative', params: [] },
      {
        id: 'gen-four-params-example',
        category: 'generative',
        params: [
          { mapping: 'zoom_params.x' },
          { mapping: 'zoom_params.y' },
          { mapping: 'zoom_params.z' },
          { mapping: 'zoom_params.w' },
        ],
      },
    ];
    const ordered = applyAttractPriority(shaders);
    assert.equal(ordered[0].id, priority[0]);
    assert.equal(ordered[1].id, 'gen-four-params-example');
    assert.equal(ordered[2].id, 'long-tail-z');
    assert.equal(hasFourLiveParams(shaders[2]), true);
  });

  it('extractDefaultParams reads zoom_params mappings', () => {
    const params = extractDefaultParams({
      params: [
        { mapping: 'zoom_params.x', default: 0.3 },
        { mapping: 'zoom_params.y', default: 0.7 },
      ],
    });
    assert.equal(params[0], 0.3);
    assert.equal(params[1], 0.7);
  });

  it('--adapter=swiftshader adds the SwiftShader flags, a 512 page and scale 0.25', () => {
    const args = parseArgs(['--adapter=swiftshader']);
    assert.equal(args.adapter, 'swiftshader');
    assert.equal(args.viewport, 512);
    assert.equal(args.renderScale, 0.25);
    for (const flag of SWIFTSHADER_WEBGPU_ARGS) assert.ok(chromiumArgs('swiftshader').includes(flag), flag);
    assert.ok(!chromiumArgs('default').includes('--use-webgpu-adapter=swiftshader'));
    assert.equal(parseArgs([]).viewport, null);
    assert.throws(() => parseArgs(['--adapter=llvmpipe']), /Unknown --adapter/);
  });

  it('captures are tagged with their host; --recapture-host selects them', () => {
    assert.equal(captureHostFor('swiftshader'), 'swiftshader');
    assert.equal(captureHostFor('default'), 'gpu');
    const manifest = { a: { capture_host: 'swiftshader' }, b: { capture_host: 'gpu' }, c: {} };
    assert.deepEqual(['a', 'b', 'c'].filter(id => capturedOn(id, manifest, 'swiftshader')), ['a']);
    assert.equal(parseArgs(['--recapture-host=swiftshader']).recaptureHost, 'swiftshader');
  });

  it('entries without a category take their list name (input source depends on it)', () => {
    assert.equal(withListCategory({ id: 'x' }, 'distortion').category, 'distortion');
    assert.equal(withListCategory({ id: 'x', category: 'image' }, 'distortion').category, 'image');
    const catalog = loadAllCatalogShaders();
    assert.ok(catalog.length > 1000);
    assert.deepEqual(catalog.filter(s => !s.category).map(s => s.id), []);
  });

  it('flat frames are errors; black wins over flat', () => {
    const flat = { meanLuminance: 0.5, activePixelRatio: 1, magentaPixelRatio: 0, maxChannelStd: 0.002 };
    assert.equal(frameAnalysis.classifyErrorFrame(flat), 'flat_frame');
    assert.equal(frameAnalysis.classifyErrorFrame({ ...flat, meanLuminance: 0, activePixelRatio: 0 }), 'black_frame');
    assert.equal(frameAnalysis.classifyErrorFrame({ ...flat, maxChannelStd: 0.2 }), null);
    assert.equal(classifyFailure('flat_frame'), 'flat_frame');
  });

  it('statsFromPngBuffer measures the committed PNG bytes', async () => {
    const sharp = require('sharp');
    const raw = Buffer.alloc(8 * 8 * 4);
    for (let i = 0; i < 64; i++) raw.set(i % 2 ? [250, 20, 20, 255] : [10, 10, 200, 255], i * 4);
    const png = await sharp(raw, { raw: { width: 8, height: 8, channels: 4 } }).png().toBuffer();
    const stats = await frameAnalysis.statsFromPngBuffer(png);
    assert.equal(stats.width, 8);
    assert.ok(stats.maxChannelStd > 0.3);
    assert.equal(frameAnalysis.classifyErrorFrame(stats), null);
  });

  it('harness: every non-generative category gets the image input; list urls resolve', async () => {
    const harness = await import('./lib/thumbnailHarness.mjs');
    assert.equal(harness.inputSourceForCategory('generative'), 'generative');
    for (const c of ['image', 'distortion', 'visual-effects', 'artistic', 'simulation']) {
      assert.equal(harness.inputSourceForCategory(c), 'image', c);
    }
    assert.equal(harness.localShaderUrl('ripple-tank', 'shaders/ripple-tank-step.wgsl'), './shaders/ripple-tank-step.wgsl');
    assert.equal(harness.localShaderUrl('x', '/shaders/x_y.wgsl'), './shaders/x_y.wgsl');
    assert.equal(harness.localShaderUrl('plasma'), './shaders/plasma.wgsl');
    assert.equal(harness.localShaderUrl('remote', 'https://cdn.example/remote.wgsl'), './shaders/remote.wgsl');
    assert.ok(require('fs').existsSync(path.join(__dirname, '..', 'public', harness.THUMBNAIL_FIXTURE)));
  });

  it('readShaderSource expands #include for the minimal engine', async () => {
    const shaders = path.join(__dirname, '..', 'public', 'shaders');
    const expanded = await readShaderSource(path.join(shaders, 'gray-scott-step.wgsl'));
    assert.match(expanded, /@group\(0\) @binding\(3\) var<uniform> u: Uniforms;/);
    assert.doesNotMatch(expanded, /^#include/m);

    const plainPath = path.join(shaders, '_hash_library.wgsl');
    assert.equal(await readShaderSource(plainPath), require('fs').readFileSync(plainPath, 'utf8'));
  });
});

describe('GPU capture pass flags (--gpu-pass)', () => {
  it('turns on the real-GPU defaults: headed, ultra, forced, deterministic, diff-gated, hardware required', () => {
    const a = parseArgs(['--gpu-pass']);
    assert.equal(a.gpuPass, true);
    assert.equal(a.headless, false);
    assert.equal(a.quality, 'ultra');
    assert.equal(a.force, true);
    assert.equal(a.deterministic, true);
    assert.equal(a.diffGate, true);
    assert.equal(a.requireHardware, true);
    assert.equal(a.allowSoftwareAdapter, false);
    assert.equal(a.seed, 1337);
    assert.equal(a.recycleEvery, 50);
  });

  it('explicit flags win over the pass defaults', () => {
    const a = parseArgs(['--gpu-pass', '--headless', '--quality=high', '--deterministic=false', '--diff-gate=false', '--recycle-every=0', '--seed=7', '--timeout=30']);
    assert.equal(a.headless, true);
    assert.equal(a.quality, 'high');
    assert.equal(a.deterministic, false);
    assert.equal(a.diffGate, false);
    assert.equal(a.recycleEvery, 0);
    assert.equal(a.seed, 7);
    assert.equal(a.timeoutSec, 30);
  });

  it('leaves the classic generator path alone without --gpu-pass', () => {
    const a = parseArgs([]);
    assert.equal(a.gpuPass, false);
    assert.equal(a.requireHardware, false);
    assert.equal(a.deterministic, false);
    assert.equal(a.diffGate, false);
    assert.equal(a.headless, true);
    assert.equal(a.quality, 'battery');
  });

  it('a software adapter needs --allow-software-adapter, and then the hardware assertion is off', () => {
    assert.throws(() => parseArgs(['--gpu-pass', '--adapter=swiftshader']), /--allow-software-adapter/);
    const a = parseArgs(['--gpu-pass', '--adapter=swiftshader', '--allow-software-adapter']);
    assert.equal(a.requireHardware, false);
    assert.equal(a.allowSoftwareAdapter, true);
  });

  it('takes its order from the worklist, so --priority is refused', () => {
    assert.throws(() => parseArgs(['--gpu-pass', '--priority=attract']), /--priority/);
  });

  it('rejects bad numeric flags', () => {
    assert.throws(() => parseArgs(['--history-frames=0']), /--history-frames/);
    assert.throws(() => parseArgs(['--sim-frames=abc']), /--sim-frames/);
    assert.throws(() => parseArgs(['--recycle-every=-1']), /--recycle-every/);
    assert.throws(() => parseArgs(['--timeout=0']), /--timeout/);
    assert.throws(() => parseArgs(['--seed=abc']), /--seed/);
  });

  it('chromiumArgs: real-GPU flags only for the pass, never a software adapter', () => {
    const linux = chromiumArgs('default', { gpuPass: true, platform: 'linux' });
    for (const f of ['--enable-unsafe-webgpu', '--use-angle=vulkan', '--ignore-gpu-blocklist']) assert.ok(linux.includes(f), f);
    assert.ok(linux.some(f => /^--enable-features=.*Vulkan/.test(f)));
    assert.ok(!linux.some(f => /swiftshader/i.test(f)));
    assert.ok(!chromiumArgs('default', { gpuPass: true, platform: 'win32' }).includes('--use-angle=vulkan'));
    assert.ok(!chromiumArgs('default', { gpuPass: false, platform: 'linux' }).includes('--use-angle=vulkan'));
    assert.ok(chromiumArgs('swiftshader', { gpuPass: true }).includes('--use-webgpu-adapter=swiftshader'));
  });

  it('launchOptions: the executable override comes from --chromium-path', () => {
    const saved = process.env.THUMBS_CHROMIUM_PATH;
    delete process.env.THUMBS_CHROMIUM_PATH;
    try {
      assert.equal('executablePath' in launchOptions(parseArgs(['--gpu-pass'])), false);
      const o = launchOptions(parseArgs(['--gpu-pass', '--chromium-path=/usr/bin/google-chrome']));
      assert.equal(o.executablePath, '/usr/bin/google-chrome');
      assert.equal(o.headless, false);
      assert.ok(o.args.includes('--enable-unsafe-webgpu'));
      // Headless GPU runs use the full browser (headless-shell disables GPU compositing)…
      assert.equal(launchOptions(parseArgs(['--gpu-pass', '--headless'])).channel, 'chromium');
      // …but not when an executable is named, nor for the classic software path.
      assert.equal('channel' in o, false);
      assert.equal('channel' in launchOptions(parseArgs(['--adapter=swiftshader'])), false);
    } finally {
      if (saved !== undefined) process.env.THUMBS_CHROMIUM_PATH = saved;
    }
  });
});
