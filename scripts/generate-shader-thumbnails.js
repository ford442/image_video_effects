#!/usr/bin/env node
/**
 * generate-shader-thumbnails.js
 *
 * Batch-render shader thumbnails via Playwright + WebGPU.
 *
 * Default engine (`app`): production build + __pixelocity__ test harness (multipass-safe).
 * Legacy engine (`minimal`): inline WebGPU compute (fast, generative-only).
 *
 * Usage:
 *   npm run thumbs:generate -- --missing
 *   npm run thumbs:generate -- --stale        # missing + changed since capture
 *   npm run thumbs:generate -- --category=generative --limit=50
 *   npm run thumbs:generate -- --shard=0/4 --force
 *   npm run thumbs:generate:minimal -- --category=generative --limit=10
 *   npm run thumbs:generate -- --adapter=swiftshader --missing   # GPU-less host
 *   npm run thumbs:generate -- --recapture-host=swiftshader      # redo software captures on a GPU
 *   npm run thumbs:gpu-pass                                      # the GPU worklist, in batches (scripts/thumbs-gpu-pass.js)
 *
 * Needs a WebGPU adapter: a real GPU, or SwiftShader (--adapter=swiftshader; slow,
 * captures are tagged capture_host=swiftshader). See docs/THUMBNAIL_PIPELINE.md.
 *
 * --gpu-pass (set by scripts/thumbs-gpu-pass.js, one batch per process) is the real-GPU mode: it refuses a
 * software adapter (exit 3), renders every frame on the app's stepped virtual clock over the fixed input
 * image (deterministic), keeps the old PNG when a recapture is within the perceptual-diff thresholds,
 * times out and recycles the page per shader, and records each outcome in --checkpoint.
 */

const { chromium } = require('@playwright/test');
const fs = require('fs');
const path = require('path');
const { pathToFileURL } = require('url');

const ROOT = path.join(__dirname, '..');
const SHADERS_DIR = path.join(ROOT, 'public', 'shaders');
const LISTS_DIR = path.join(ROOT, 'public', 'shader-lists');
const OUT_DIR = path.join(ROOT, 'public', 'thumbnails');
const MANIFEST_PATH = path.join(OUT_DIR, 'manifest.json');
const BUILD_DIR = path.join(ROOT, 'build');
const DEFAULT_REPORT = path.join(ROOT, 'reports', 'thumbnail-failures.json');
const MULTIPASS_REGISTRY_PATH = path.join(ROOT, 'src', 'renderer', 'multipassRegistry.ts');
const { loadThumbnailSkipIds } = require('./lib/thumbnailSkipAllowlist');
const { withListCategory, loadAllCatalogShaders } = require('./lib/thumbnailCatalog');
const { SWIFTSHADER_WEBGPU_ARGS } = require('./lib/swiftshaderArgs');
const frameAnalysis = require('./lib/thumbnailFrameAnalysis');
const { checkCapturedPng, formatCaptureStats } = require('./lib/thumbnailCaptureGate');
const { SoftwareAdapterError, assertHardwareAdapter, adapterLabel, classifyAdapter } = require('./lib/thumbnailAdapter');
const { DEFAULT_THRESHOLDS: DIFF_DEFAULTS, comparePng } = require('./lib/thumbnailPerceptualDiff');
const gpuPass = require('./lib/thumbnailGpuPass');
const { createHashContext, computeSourceHash, thumbnailFreshness } = require('./lib/shaderSourceHash');

let HASH_CTX = null;
function currentSourceHash(id) {
  if (!HASH_CTX) HASH_CTX = createHashContext();
  return computeSourceHash(id, HASH_CTX);
}

const DEFAULT_SIZE = 256;
const DEFAULT_FRAMES = 60;
const SIM_WARMUP_FRAMES = 120;
/** A history-ring shader reads up to 7 frames back (HISTORY_DEPTH 8): the ring must be full and the effect settled. */
const HISTORY_RING_WARMUP_FRAMES = 60;
const DEFAULT_TIME = 1.5;
const DEFAULT_QUALITY = 'battery';
const BASE_CHROMIUM_ARGS = ['--enable-unsafe-webgpu', '--no-sandbox', '--disable-gpu-sandbox'];
const ADAPTERS = new Set(['default', 'swiftshader']);

// ── CLI args ────────────────────────────────────────────────────────────────

function parseArgs(argv) {
  const out = {
    category: 'all-catalog',
    limit: null,
    ids: null,
    headless: true,
    skipExisting: false,
    missing: false,
    stale: false,
    force: false,
    shardIndex: null,
    shardCount: null,
    engine: 'app',
    frames: DEFAULT_FRAMES,
    size: DEFAULT_SIZE,
    quality: DEFAULT_QUALITY,
    report: DEFAULT_REPORT,
    time: DEFAULT_TIME,
    priority: null,
    adapter: process.env.THUMBS_ADAPTER || 'default',
    viewport: null,
    renderScale: null,
    port: null,
    recaptureHost: null,
    // GPU capture pass (see the header). Defaults that depend on --gpu-pass are resolved after the loop.
    gpuPass: false,
    requireHardware: false,
    allowSoftwareAdapter: false,
    deterministic: null,
    seed: gpuPass.DEFAULT_SEED,
    timeoutSec: null,
    recycleEvery: gpuPass.DEFAULT_RECYCLE_EVERY,
    checkpoint: null,
    diffGate: null,
    diffMean: DIFF_DEFAULTS.meanDeltaE,
    diffP95: DIFF_DEFAULTS.p95DeltaE,
    historyFrames: HISTORY_RING_WARMUP_FRAMES,
    simFrames: SIM_WARMUP_FRAMES,
    determinismCheck: 0,
    // A Chromium / Chrome binary to launch instead of Playwright's own (a workstation's system Chrome,
    // or a pre-installed build when the pinned Playwright expects another revision).
    chromiumPath: process.env.THUMBS_CHROMIUM_PATH || null,
  };
  const given = new Set();
  for (const arg of argv) {
    const eq = arg.indexOf('=');
    const key = eq >= 0 ? arg.slice(2, eq) : arg.replace(/^--/, '');
    const val = eq >= 0 ? arg.slice(eq + 1) : 'true';
    given.add(key);
    if (key === 'category') out.category = val;
    else if (key === 'limit') out.limit = parseInt(val, 10);
    else if (key === 'ids') out.ids = val.split(',').map(s => s.trim()).filter(Boolean);
    else if (key === 'headless') out.headless = val !== 'false';
    else if (key === 'skip-existing') out.skipExisting = val !== 'false';
    else if (key === 'missing') out.missing = val !== 'false';
    else if (key === 'stale') out.stale = val !== 'false';
    else if (key === 'force') out.force = val !== 'false';
    else if (key === 'engine') out.engine = val;
    else if (key === 'frames') out.frames = parseInt(val, 10);
    else if (key === 'size') out.size = parseInt(val, 10);
    else if (key === 'quality') out.quality = val;
    else if (key === 'report') out.report = val;
    else if (key === 'time') out.time = parseFloat(val);
    else if (key === 'priority') out.priority = val;
    else if (key === 'adapter') out.adapter = val;
    else if (key === 'viewport') out.viewport = parseInt(val, 10);
    else if (key === 'render-scale') out.renderScale = parseFloat(val);
    else if (key === 'port') out.port = parseInt(val, 10);
    else if (key === 'recapture-host') out.recaptureHost = val;
    else if (key === 'gpu-pass') out.gpuPass = val !== 'false';
    else if (key === 'require-hardware') out.requireHardware = val !== 'false';
    else if (key === 'allow-software-adapter') out.allowSoftwareAdapter = val !== 'false';
    else if (key === 'deterministic') out.deterministic = val !== 'false';
    else if (key === 'seed') out.seed = parseInt(val, 10);
    else if (key === 'timeout') out.timeoutSec = parseFloat(val);
    else if (key === 'recycle-every') out.recycleEvery = parseInt(val, 10);
    else if (key === 'checkpoint') out.checkpoint = path.resolve(val);
    else if (key === 'diff-gate') out.diffGate = val !== 'false';
    else if (key === 'diff-mean') out.diffMean = parseFloat(val);
    else if (key === 'diff-p95') out.diffP95 = parseFloat(val);
    else if (key === 'history-frames') out.historyFrames = parseInt(val, 10);
    else if (key === 'sim-frames') out.simFrames = parseInt(val, 10);
    else if (key === 'determinism-check') out.determinismCheck = parseInt(val, 10);
    else if (key === 'chromium-path') out.chromiumPath = val;
    else if (key === 'shard') {
      const [idx, count] = val.split('/').map(s => parseInt(s, 10));
      out.shardIndex = idx;
      out.shardCount = count;
    }
  }
  if (out.missing) out.skipExisting = true;
  if (!ADAPTERS.has(out.adapter)) {
    throw new Error(`Unknown --adapter "${out.adapter}" (use ${[...ADAPTERS].join(' or ')})`);
  }
  for (const [name, value] of [['frames', out.frames], ['history-frames', out.historyFrames], ['sim-frames', out.simFrames]]) {
    if (!Number.isInteger(value) || value < 1) throw new Error(`--${name} must be a positive integer`);
  }
  if (!Number.isInteger(out.recycleEvery) || out.recycleEvery < 0) throw new Error('--recycle-every must be 0 (never) or a positive integer');
  if (!Number.isInteger(out.determinismCheck) || out.determinismCheck < 0) throw new Error('--determinism-check must be a non-negative integer');
  if (!Number.isInteger(out.seed)) throw new Error('--seed must be an integer');
  if (out.timeoutSec !== null && !(out.timeoutSec > 0)) throw new Error('--timeout must be a positive number of seconds');
  if (out.gpuPass) {
    if (out.priority) throw new Error('--gpu-pass takes its order from the worklist: drop --priority');
    if (out.adapter === 'swiftshader' && !out.allowSoftwareAdapter) {
      throw new Error('--gpu-pass with --adapter=swiftshader is a software capture: add --allow-software-adapter to test the pipeline on a GPU-less host');
    }
    if (!given.has('headless')) out.headless = false;
    if (!given.has('quality')) out.quality = 'ultra';
    out.force = true;
    out.requireHardware = !out.allowSoftwareAdapter;
    if (out.deterministic === null) out.deterministic = true;
    if (out.diffGate === null) out.diffGate = true;
  } else {
    out.deterministic = Boolean(out.deterministic);
    out.diffGate = Boolean(out.diffGate);
  }
  if (out.requireHardware && out.allowSoftwareAdapter) out.requireHardware = false;
  // Software rendering is slow (~2 fps): render 512² (scale 0.25 of 2048). The PNG is read
  // from the working texture; pages narrower than ~512 px never start the renderer.
  if (out.adapter === 'swiftshader') {
    if (out.viewport == null) out.viewport = 512;
    if (out.renderScale == null) out.renderScale = 0.25;
  }
  return out;
}

/** chromium.launch() options: headed/headless, flags, and the optional executable override. */
function launchOptions(args) {
  const options = { headless: args.headless, args: chromiumArgs(args.adapter, { gpuPass: args.gpuPass }) };
  if (args.chromiumPath) options.executablePath = args.chromiumPath;
  // headless-shell disables GPU compositing; the full browser in new-headless mode (what the repo's
  // gpu-golden project uses) does not. A headed GPU pass (the default) needs neither.
  else if (args.gpuPass && args.headless) options.channel = 'chromium';
  return options;
}

function chromiumArgs(adapter, { gpuPass: realGpu = false, platform = process.platform } = {}) {
  if (adapter === 'swiftshader') return [...new Set([...SWIFTSHADER_WEBGPU_ARGS, '--no-sandbox', '--disable-gpu-sandbox'])];
  return realGpu ? gpuPass.gpuChromiumArgs(platform) : BASE_CHROMIUM_ARGS;
}

/** Manifest provenance: software captures are real renders, but a GPU farm should redo them. */
function captureHostFor(adapter) {
  return adapter === 'swiftshader' ? 'swiftshader' : 'gpu';
}

function loadShaderList(category) {
  if (category === 'all-catalog') return loadAllCatalogShaders();
  if (category === 'all') {
    const generative = JSON.parse(fs.readFileSync(path.join(LISTS_DIR, 'generative.json'), 'utf8'));
    const visualEffects = JSON.parse(fs.readFileSync(path.join(LISTS_DIR, 'visual-effects.json'), 'utf8'));
    return [...generative, ...visualEffects];
  }
  const file = path.join(LISTS_DIR, `${category}.json`);
  if (!fs.existsSync(file)) {
    throw new Error(`No shader list found for category "${category}" (expected ${file})`);
  }
  return JSON.parse(fs.readFileSync(file, 'utf8')).map(e => withListCategory(e, category));
}

function loadAttractPriorityIds() {
  const attractPath = path.join(ROOT, 'src', 'app', 'constants', 'attractShowcasePool.ts');
  if (!fs.existsSync(attractPath)) return [];
  const source = fs.readFileSync(attractPath, 'utf8');
  const ids = [];
  for (const block of source.matchAll(/export const ATTRACT_(?:SHOWCASE|PHYSICS_LAB)_IDS[^[]*\[([\s\S]*?)\];/g)) {
    for (const match of block[1].matchAll(/'([^']+)'/g)) ids.push(match[1]);
  }
  return [...new Set(ids)];
}

function hasFourLiveParams(shader) {
  const params = shader.params || [];
  if (params.length < 4) return false;
  const mappings = ['zoom_params.x', 'zoom_params.y', 'zoom_params.z', 'zoom_params.w'];
  return mappings.every((m, i) => params[i]?.mapping === m);
}

function applyAttractPriority(shaders) {
  const byId = new Map(shaders.map(s => [s.id, s]));
  const used = new Set();
  const ordered = [];
  for (const id of loadAttractPriorityIds()) {
    const shader = byId.get(id);
    if (shader) {
      ordered.push(shader);
      used.add(id);
    }
  }
  const rest = shaders.filter(s => !used.has(s.id));
  const genFour = rest.filter(s => s.category === 'generative' && hasFourLiveParams(s));
  const genFourIds = new Set(genFour.map(s => s.id));
  const tail = rest.filter(s => !genFourIds.has(s.id));
  return [...ordered, ...genFour, ...tail];
}

function extractDefaultParams(shader) {
  const zoomParams = [0.5, 0.5, 0.5, 0.5];
  const slotMap = { x: 0, y: 1, z: 2, w: 3 };
  for (const p of shader.params || []) {
    const m = /^zoom_params\.([xyzw])$/.exec(p.mapping || '');
    if (m) {
      const idx = slotMap[m[1]];
      if (typeof p.default === 'number') zoomParams[idx] = p.default;
    }
  }
  return zoomParams;
}

function hasExistingThumbnail(id, manifest) {
  return !!(manifest[id] && fs.existsSync(path.join(OUT_DIR, `${id}.png`)));
}

function classifyFailure(error) {
  const msg = String(error || '');
  if (msg.startsWith('compile:')) return 'compile';
  if (msg.startsWith('pipeline:')) return 'pipeline';
  if (['black_frame', 'magenta_frame', 'error_frame', 'flat_frame', 'transparent_frame'].includes(msg)) return msg;
  if (msg.startsWith('software adapter')) return 'software-adapter';
  if (msg.startsWith('nondeterministic')) return 'nondeterministic';
  if (msg.startsWith('capture_failed')) return 'capture_failed';
  if (msg.includes('no GPU') || msg.includes('navigator.gpu')) return 'gpu_unavailable';
  if (/loadShader failed|failed to load/.test(msg)) return 'load_failed';
  if (msg.includes('Timeout')) return 'timeout';
  if (/device[-_ ]?lost/i.test(msg)) return 'device_lost';
  return 'unknown';
}

function emptySummary() {
  return {
    success: 0, failed: 0, skipped: 0, kept: 0, black_frame: 0, magenta_frame: 0, error_frame: 0, flat_frame: 0, transparent_frame: 0, compile: 0,
  };
}

function bumpErrorSummary(summary, reason) {
  if (reason === 'black_frame') summary.black_frame++;
  else if (reason === 'magenta_frame') summary.magenta_frame++;
  else if (reason === 'error_frame') summary.error_frame++;
  else if (reason === 'flat_frame') summary.flat_frame++;
  else if (reason === 'transparent_frame') summary.transparent_frame++;
}

/** Parse multipass + graph registry ids from generated TS for warmup heuristics. */
function loadWarmupShaderIds() {
  const ids = new Set();
  if (!fs.existsSync(MULTIPASS_REGISTRY_PATH)) return ids;
  const src = fs.readFileSync(MULTIPASS_REGISTRY_PATH, 'utf8');
  const multipassBlock = src.match(/export const MULTIPASS_REGISTRY[^=]*=\s*\{([\s\S]*?)\n\};/);
  if (multipassBlock) {
    const passRe = /"([^"]+)":\s*\{[^}]*"pass":\s*(\d+)/g;
    let m;
    while ((m = passRe.exec(multipassBlock[1])) !== null) {
      ids.add(m[1]);
    }
  }
  const graphBlock = src.match(/export const GRAPH_REGISTRY[^=]*=\s*\{([\s\S]*?)\n\};/);
  if (graphBlock) {
    const graphRe = /"([^"]+)":\s*\{/g;
    let m;
    while ((m = graphRe.exec(graphBlock[1])) !== null) {
      ids.add(m[1]);
    }
  }
  return ids;
}

const WARMUP_SHADER_IDS = loadWarmupShaderIds();

/**
 * Rendered frames to wait before the readback, from the shader's own definition (list entry), never a
 * hand-kept id list:
 *   capture.warmupFrames   per-shader override in the definition; replaces the policy, up or down
 *   simulation category, multipass / graph registry, simRing   → at least simFrames (120)
 *   requiresHistoryRing                                         → at least historyFrames (60)
 *   anything else                                               → defaultFrames (--frames, 60)
 */
function warmupFramesForShader(shader, defaultFrames, { simFrames = SIM_WARMUP_FRAMES, historyFrames = HISTORY_RING_WARMUP_FRAMES } = {}) {
  const override = shader.capture && shader.capture.warmupFrames;
  if (Number.isInteger(override) && override > 0) return override;
  const category = shader.category || '';
  if (category === 'simulation' || WARMUP_SHADER_IDS.has(shader.id) || shader.simRing) {
    return Math.max(defaultFrames, simFrames);
  }
  if (shader.requiresHistoryRing) return Math.max(defaultFrames, historyFrames);
  return defaultFrames;
}

/**
 * Who captured, for failure notes and the manifest. Set once the adapter is known; until then a
 * failure says the host is "none" (nothing rendered).
 */
const captureContext = { host: 'gpu', adapter: 'none' };

/**
 * Every failure carries `failure_note` `{ category, message, adapter, timestamp }` (the shape a deferral
 * stores, scripts/lib/thumbnailDeferrals.js) and the host it came from: the worklist treats a failure of
 * a real GPU differently from one of a software run.
 */
function pushFailure(failures, record) {
  const failure = {
    ...record,
    capture_host: captureContext.host,
    failure_note: gpuPass.failureNoteFor(record, captureContext.adapter),
  };
  failures.push(failure);
  return failure;
}

function recordErrorFrameFailure(failures, summary, shaderId, stats, reason) {
  bumpErrorSummary(summary, reason);
  summary.failed++;
  const detail = formatCaptureStats(stats);
  pushFailure(failures, { id: shaderId, reason, detail, stats });
  return { reason, detail };
}

/**
 * Health of the bytes that will be committed (scripts/lib/thumbnailCaptureGate.js: black, magenta,
 * flat, transparent). The PNG comes from a GPU readback; the compositor canvas is blank on
 * SwiftShader and transferred in worker mode.
 */
async function classifyPng(png) {
  const { stats, reason } = await checkCapturedPng(png);
  return { stats, reason };
}

function writeFailureReport(reportPath, payload) {
  fs.mkdirSync(path.dirname(reportPath), { recursive: true });
  fs.writeFileSync(reportPath, JSON.stringify(payload, null, 2));
}

function updateManifestEntry(manifest, id, zoomParams, capture = null) {
  manifest[id] = {
    thumbnail_url: `thumbnails/${id}.png`,
    generated_at: new Date().toISOString(),
    params_snapshot: zoomParams,
    source_hash: currentSourceHash(id),
    ...(capture ? { capture_host: capture.host } : {}),
    ...(capture && capture.adapter ? { capture_adapter: capture.adapter } : {}),
  };
  capturedEntries.set(id, manifest[id]);
}

/** A recapture within the perceptual thresholds of the PNG on disk: only the manifest's source_hash moves. */
function keepExistingThumbnail(manifest, id) {
  manifest[id] = { ...manifest[id], source_hash: currentSourceHash(id) };
  capturedEntries.set(id, manifest[id]);
}

/** --recapture-host=swiftshader: thumbnails captured on that host (for a GPU farm to redo). */
function capturedOn(id, manifest, host) {
  return manifest[id]?.capture_host === host;
}

/** Smaller PNGs for the repo; pixels are unchanged. */
async function compressPng(png) {
  const sharp = require('sharp');
  const out = await sharp(png).png({ compressionLevel: 9, adaptiveFiltering: true }).toBuffer();
  return out.length < png.length ? out : png;
}

/** --stale: keep shaders whose thumbnail is missing, unstamped, or older than their source. */
function isStaleThumbnail(id, manifest) {
  if (!fs.existsSync(path.join(OUT_DIR, `${id}.png`))) return true;
  return thumbnailFreshness(id, currentSourceHash(id), manifest) !== 'fresh';
}

// ── Minimal engine: inline WebGPU ─────────────────────────────────────────────

async function renderThumbnailInPage({ wgsl, zoomParams, size, time, id }) {
  try {
    if (!navigator.gpu) return { ok: false, error: 'navigator.gpu unavailable' };

    let ctx = window.__thumbCtx;
    if (!ctx) {
      const adapter = await navigator.gpu.requestAdapter({ powerPreference: 'high-performance' });
      if (!adapter) return { ok: false, error: 'no GPU adapter' };

      const hasF32Filt = adapter.features.has('float32-filterable');
      const device = await adapter.requestDevice({
        requiredFeatures: hasF32Filt ? ['float32-filterable'] : [],
      });

      const fST = hasF32Filt ? 'float' : 'unfilterable-float';
      const V = GPUShaderStage.COMPUTE;

      const bindGroupLayout = device.createBindGroupLayout({
        label: 'thumbBGL',
        entries: [
          { binding: 0, visibility: V, sampler: { type: 'filtering' } },
          { binding: 1, visibility: V, texture: { sampleType: fST } },
          { binding: 2, visibility: V, storageTexture: { access: 'write-only', format: 'rgba32float' } },
          { binding: 3, visibility: V, buffer: { type: 'uniform' } },
          { binding: 4, visibility: V, texture: { sampleType: 'unfilterable-float' } },
          { binding: 5, visibility: V, sampler: { type: 'non-filtering' } },
          { binding: 6, visibility: V, storageTexture: { access: 'write-only', format: 'r32float' } },
          { binding: 7, visibility: V, storageTexture: { access: 'write-only', format: 'rgba32float' } },
          { binding: 8, visibility: V, storageTexture: { access: 'write-only', format: 'rgba32float' } },
          { binding: 9, visibility: V, texture: { sampleType: fST } },
          { binding: 10, visibility: V, buffer: { type: 'storage' } },
          { binding: 11, visibility: V, sampler: { type: 'comparison' } },
          { binding: 12, visibility: V, buffer: { type: 'read-only-storage' } },
          { binding: 13, visibility: V, texture: { sampleType: fST, viewDimension: '2d-array' } },
        ],
      });
      const pipelineLayout = device.createPipelineLayout({ bindGroupLayouts: [bindGroupLayout] });

      const HISTORY_DEPTH = 8;
      const USAGE_STANDARD = GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.STORAGE_BINDING |
        GPUTextureUsage.COPY_DST | GPUTextureUsage.COPY_SRC;
      const USAGE_SOURCE = GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST |
        GPUTextureUsage.COPY_SRC | GPUTextureUsage.RENDER_ATTACHMENT;

      const readTex = device.createTexture({ size: [size, size], format: 'rgba32float', usage: USAGE_STANDARD });
      const writeTex = device.createTexture({ size: [size, size], format: 'rgba32float', usage: USAGE_STANDARD });
      const dataTexA = device.createTexture({ size: [size, size], format: 'rgba32float', usage: USAGE_STANDARD });
      const dataTexB = device.createTexture({ size: [size, size], format: 'rgba32float', usage: USAGE_STANDARD });
      const dataTexC = device.createTexture({ size: [size, size], format: 'rgba32float', usage: USAGE_STANDARD });
      const depthRead = device.createTexture({ size: [size, size], format: 'r32float', usage: USAGE_SOURCE });
      const depthWrite = device.createTexture({ size: [size, size], format: 'r32float', usage: USAGE_STANDARD });
      const historyTex = device.createTexture({
        size: { width: size, height: size, depthOrArrayLayers: HISTORY_DEPTH },
        format: 'rgba32float',
        usage: USAGE_STANDARD,
      });

      const filterSampler = device.createSampler({
        magFilter: 'linear', minFilter: 'linear', mipmapFilter: 'linear',
        addressModeU: 'repeat', addressModeV: 'repeat',
      });
      const nearestSampler = device.createSampler({
        magFilter: 'nearest', minFilter: 'nearest',
        addressModeU: 'clamp-to-edge', addressModeV: 'clamp-to-edge',
      });
      const compSampler = device.createSampler({ compare: 'less' });

      const UNIFORM_FLOATS = 12 + 50 * 4;
      const uniformBuf = device.createBuffer({ size: UNIFORM_FLOATS * 4, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST });
      const extraBuf = device.createBuffer({ size: 256 * 4, usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST });
      const plasmaBuf = device.createBuffer({ size: Math.max(50 * 48, 16), usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST });

      const bindGroup = device.createBindGroup({
        layout: bindGroupLayout,
        entries: [
          { binding: 0, resource: filterSampler },
          { binding: 1, resource: readTex.createView() },
          { binding: 2, resource: writeTex.createView() },
          { binding: 3, resource: { buffer: uniformBuf } },
          { binding: 4, resource: depthRead.createView() },
          { binding: 5, resource: nearestSampler },
          { binding: 6, resource: depthWrite.createView() },
          { binding: 7, resource: dataTexA.createView() },
          { binding: 8, resource: dataTexB.createView() },
          { binding: 9, resource: dataTexC.createView() },
          { binding: 10, resource: { buffer: extraBuf } },
          { binding: 11, resource: compSampler },
          { binding: 12, resource: { buffer: plasmaBuf } },
          { binding: 13, resource: historyTex.createView({ dimension: '2d-array', baseArrayLayer: 0, arrayLayerCount: HISTORY_DEPTH }) },
        ],
      });

      device.queue.writeBuffer(extraBuf, 0, new Float32Array(256));

      const readbackBuf = device.createBuffer({
        size: size * size * 16,
        usage: GPUBufferUsage.MAP_READ | GPUBufferUsage.COPY_DST,
      });

      ctx = {
        device, pipelineLayout, bindGroup, uniformBuf, writeTex, readbackBuf,
        pipelineCache: new Map(),
      };
      window.__thumbCtx = ctx;
    }

    const { device, pipelineLayout, bindGroup, uniformBuf, writeTex, readbackBuf, pipelineCache } = ctx;

    let pipeline = pipelineCache.get(id);
    let wgSize = { x: 8, y: 8 };
    if (!pipeline) {
      const wgMatch = wgsl.match(/@compute\s+@workgroup_size\(\s*(\d+)\s*,\s*(\d+)/);
      if (wgMatch) wgSize = { x: parseInt(wgMatch[1], 10), y: parseInt(wgMatch[2], 10) };

      const module = device.createShaderModule({ label: id, code: wgsl });
      const info = await module.getCompilationInfo();
      const errors = info.messages.filter(m => m.type === 'error');
      if (errors.length > 0) {
        return { ok: false, error: 'compile: ' + errors.map(m => `${m.lineNum}:${m.linePos} ${m.message}`).join(' | ') };
      }
      try {
        pipeline = device.createComputePipeline({ label: id, layout: pipelineLayout, compute: { module, entryPoint: 'main' } });
      } catch (e) {
        return { ok: false, error: 'pipeline: ' + e.message };
      }
      pipelineCache.set(id, pipeline);
      pipelineCache.set(id + ':wg', wgSize);
    } else {
      wgSize = pipelineCache.get(id + ':wg');
    }

    const UNIFORM_FLOATS = 12 + 50 * 4;
    const u = new Float32Array(UNIFORM_FLOATS);
    u[0] = time; u[1] = 0; u[2] = size; u[3] = size;
    u[4] = time; u[5] = 0.5; u[6] = 0.5; u[7] = 0;
    u[8] = zoomParams[0]; u[9] = zoomParams[1]; u[10] = zoomParams[2]; u[11] = zoomParams[3];
    device.queue.writeBuffer(uniformBuf, 0, u);

    const encoder = device.createCommandEncoder({ label: 'thumb' });
    const pass = encoder.beginComputePass({ label: `thumb-${id}` });
    pass.setPipeline(pipeline);
    pass.setBindGroup(0, bindGroup);
    pass.dispatchWorkgroups(Math.ceil(size / wgSize.x), Math.ceil(size / wgSize.y), 1);
    pass.end();
    encoder.copyTextureToBuffer(
      { texture: writeTex },
      { buffer: readbackBuf, bytesPerRow: size * 16, rowsPerImage: size },
      [size, size, 1],
    );
    device.queue.submit([encoder.finish()]);

    await readbackBuf.mapAsync(GPUMapMode.READ);
    const floats = new Float32Array(readbackBuf.getMappedRange().slice(0));
    readbackBuf.unmap();

    const rgba8 = new Uint8ClampedArray(size * size * 4);
    for (let i = 0; i < size * size; i++) {
      const r = floats[i * 4], g = floats[i * 4 + 1], b = floats[i * 4 + 2], a = floats[i * 4 + 3];
      rgba8[i * 4]     = Math.pow(Math.min(Math.max(r, 0), 1), 1 / 2.2) * 255;
      rgba8[i * 4 + 1] = Math.pow(Math.min(Math.max(g, 0), 1), 1 / 2.2) * 255;
      rgba8[i * 4 + 2] = Math.pow(Math.min(Math.max(b, 0), 1), 1 / 2.2) * 255;
      rgba8[i * 4 + 3] = Math.min(Math.max(a, 0), 1) * 255;
    }

    const canvas = document.createElement('canvas');
    canvas.width = size; canvas.height = size;
    const ctx2d = canvas.getContext('2d');
    ctx2d.putImageData(new ImageData(rgba8, size, size), 0, 0);
    const dataUrl = canvas.toDataURL('image/png');
    return { ok: true, png: dataUrl.replace(/^data:image\/png;base64,/, '') };
  } catch (e) {
    return { ok: false, error: e.message || String(e) };
  }
}

async function runMinimalEngine(args, shaders, manifest) {
  const summary = emptySummary();
  const failures = [];

  captureContext.host = captureHostFor(args.adapter);
  const browser = await chromium.launch(launchOptions(args));
  const page = await browser.newPage();
  await page.setContent('<html><body></body></html>');
  let hasGpu = await page.evaluate(() => !!navigator.gpu);
  if (!hasGpu) {
    await page.goto('chrome://gpu');
    await page.waitForTimeout(500);
    hasGpu = await page.evaluate(() => !!navigator.gpu);
  }
  if (!hasGpu) {
    await browser.close();
    throw new Error('gpu_unavailable: WebGPU is unavailable in this browser/environment');
  }

  for (let i = 0; i < shaders.length; i++) {
    const shader = shaders[i];
    const progress = `[${i + 1}/${shaders.length}]`;
    const wgslPath = path.join(SHADERS_DIR, `${shader.id}.wgsl`);
    if (!fs.existsSync(wgslPath)) {
      console.log(`${progress} ${shader.id}: SKIP (no .wgsl file)`);
      summary.skipped++;
      pushFailure(failures, { id: shader.id, reason: 'no_wgsl', detail: 'missing .wgsl file' });
      continue;
    }
    let wgsl;
    try {
      wgsl = await readShaderSource(wgslPath);
    } catch (e) {
      console.log(`${progress} ${shader.id}: FAIL (${e.message})`);
      pushFailure(failures, { id: shader.id, reason: classifyFailure(e.message), detail: e.message });
      summary.failed++;
      continue;
    }
    const zoomParams = extractDefaultParams(shader);
    const result = await page.evaluate(renderThumbnailInPage, {
      wgsl, zoomParams, size: args.size, time: args.time, id: shader.id,
    });

    if (result.ok) {
      // Same hard check as the app engine: a black / flat / magenta / transparent frame is a failure, never a PNG.
      const png = Buffer.from(result.png, 'base64');
      const { stats, reason: frameError } = await classifyPng(png);
      if (frameError) {
        const { detail } = recordErrorFrameFailure(failures, summary, shader.id, stats, frameError);
        console.log(`${progress} ${shader.id}: FAIL (${frameError} ${detail})`);
        continue;
      }
      const outPath = path.join(OUT_DIR, `${shader.id}.png`);
      fs.writeFileSync(outPath, png);
      updateManifestEntry(manifest, shader.id, zoomParams, { host: captureHostFor(args.adapter) });
      console.log(`${progress} ${shader.id}: OK`);
      summary.success++;
    } else {
      const reason = classifyFailure(result.error);
      if (reason === 'compile') summary.compile++;
      console.log(`${progress} ${shader.id}: FAIL (${result.error})`);
      pushFailure(failures, { id: shader.id, reason, detail: result.error });
      summary.failed++;
    }
  }

  await browser.close();
  return { summary, failures };
}

// ── App engine: production build + test harness ─────────────────────────────

async function runAppEngine(args, shaders, manifest) {
  const harness = await import('./lib/thumbnailHarness.mjs');
  const summary = emptySummary();
  const failures = [];

  if (!fs.existsSync(path.join(BUILD_DIR, 'index.html'))) {
    throw new Error(
      `Missing ${path.join(BUILD_DIR, 'index.html')}. Run "npm run build" first.`,
    );
  }

  await harness.startStaticServer(BUILD_DIR, args.port || harness.DEFAULT_PORT);

  let browser = null;
  try {
    browser = await chromium.launch(launchOptions(args));
    await captureAll(harness, browser, args, shaders, manifest, summary, failures);
  } finally {
    if (browser) await browser.close();
    await harness.stopStaticServer();
  }
  return { summary, failures };
}

async function captureAll(harness, browser, args, shaders, manifest, summary, failures) {
  const criticalErrors = [];
  const appUrl = harness.buildAppUrl({
    renderer: 'webgpu',
    renderQuality: args.quality,
    // On the page: one fewer hop for readback, and SwiftShader gains nothing from the worker.
    extraParams: args.adapter === 'swiftshader' ? { renderer: 'main' } : {},
  });

  let page = null;
  const newPage = async () => {
    if (page) await page.close().catch(() => {});
    page = await browser.newPage(
      args.viewport ? { viewport: { width: args.viewport, height: args.viewport } } : {},
    );
    harness.attachConsoleCollector(page, criticalErrors);
    // Same-origin only: the app fetches a random remote image at boot, which can land
    // mid-capture and replace the fixture. Offline also means reproducible.
    await harness.blockExternalRequests(page);
    if (args.deterministic) await harness.installSeed(page, args.seed);
  };
  // 'load', not 'networkidle': remote media hosts can keep retrying on sandboxed hosts.
  // A page wedged by a runaway shader may not even navigate: then start a fresh page.
  const openApp = async () => {
    try {
      if (!page) await newPage();
      await page.goto(appUrl, { waitUntil: 'load', timeout: 120000 });
      await harness.waitForTestApi(page, 120000);
    } catch (err) {
      console.log(`[thumbnails] app did not load (${String(err.message || err).split('\n')[0]}); new page`);
      await newPage();
      await page.goto(appUrl, { waitUntil: 'load', timeout: 120000 });
      await harness.waitForTestApi(page, 120000);
    }
  };
  await openApp();

  const backend = await harness.getActiveBackend(page);
  if (backend !== 'webgpu') {
    throw new Error(`gpu_unavailable: expected webgpu backend, got "${backend}"`);
  }

  // Which adapter renders? A GPU pass stops here when it is software; any other run only says so.
  const adapterReport = await harness.readAdapter(page);
  const adapterInfo = adapterReport.summary || adapterReport.direct;
  const verdict = classifyAdapter(adapterInfo);
  captureContext.adapter = adapterLabel(adapterInfo);
  if (args.requireHardware) {
    assertHardwareAdapter(adapterInfo);
  } else if (verdict.software && args.adapter !== 'swiftshader') {
    console.warn(`[thumbnails] WARNING: the adapter looks like software (${verdict.matched}) but --adapter=default tags captures capture_host=gpu`);
  }
  // A software adapter is never a GPU capture, however it got there.
  captureContext.host = verdict.software ? 'swiftshader' : captureHostFor(args.adapter);

  const imageUrl = harness.imageFixtureUrl();
  const capture = { host: captureContext.host, ...(args.gpuPass ? { adapter: captureContext.adapter } : {}) };
  console.log(
    `[thumbnails] capture_host=${capture.host} adapter: ${captureContext.adapter}` +
    (args.deterministic ? ` (deterministic: ${gpuPass.DETERMINISTIC_FPS} fps virtual clock, seed ${args.seed}, ${gpuPass.DETERMINISTIC_RENDER_SIZE}² render → ${args.size}²)` : ''),
  );
  const perShaderTimeout = (args.timeoutSec ? args.timeoutSec * 1000 : args.adapter === 'swiftshader' ? 300000 : 120000);
  let currentSource = null;
  const retried = new Set();
  let sinceOpen = 0;
  const warmupOptions = { simFrames: args.simFrames, historyFrames: args.historyFrames };
  const thresholds = { meanDeltaE: args.diffMean, p95DeltaE: args.diffP95 };
  const sharp = args.deterministic ? require('sharp') : null;

  const checkpoint = (id, outcome, extra = {}) => {
    if (args.checkpoint) gpuPass.recordOutcome(args.checkpoint, id, outcome, extra);
  };
  const recycle = async (why) => {
    console.log(`[thumbnails] new page (${why})`);
    await newPage();
    await openApp();
    currentSource = null;
    sinceOpen = 0;
    criticalErrors.length = 0;
  };

  /** One shader's PNG bytes (uncompressed, `--size` square) from the live renderer or the stepped clock. */
  const renderPng = async (shader, shaderUrl, zoomParams, inputSource, frameCount) => {
    if (args.deterministic) {
      const frame = await harness.renderDeterministicFrame(page, {
        shaderId: shader.id,
        url: shaderUrl,
        renderSize: gpuPass.DETERMINISTIC_RENDER_SIZE,
        frames: frameCount,
        fps: gpuPass.DETERMINISTIC_FPS,
        inputSource,
        imageUrl: inputSource === 'image' ? imageUrl : null,
        params: zoomParams,
      });
      return sharp(frame.png).resize(args.size, args.size, { fit: 'fill', kernel: 'lanczos3' }).png().toBuffer();
    }
    // Data textures are not cleared on a shader switch: reallocate them so every
    // capture starts from zero feedback state, as it does in a fresh session.
    await harness.resetFeedbackState(page, args.renderScale);
    await harness.loadShaderOnSlot(
      page,
      { id: shader.id, url: shaderUrl, slot: 0 },
      inputSource,
      inputSource === 'image' && currentSource !== 'image' ? imageUrl : null,
    );
    currentSource = inputSource;
    await harness.applySlotParams(page, zoomParams);
    await harness.applyTestState(page, {
      time: args.time,
      mouseX: 0.5,
      mouseY: 0.5,
      mouseDown: 0,
    });
    await harness.waitRenderedFrames(page, frameCount, perShaderTimeout);

    // gpu-chores downsample_2d readback when WebGPU is live; canvas fallback otherwise.
    const pngB64 = await harness.captureThumbnailPng(page, args.size);
    return pngB64 ? Buffer.from(pngB64, 'base64') : null;
  };

  for (let i = 0; i < shaders.length; i++) {
    // Fresh page every N shaders, and straight away after a device loss: a long wave on one page
    // accumulates state and a lost device never comes back on its own.
    if (gpuPass.isDeviceLost(criticalErrors)) await recycle('device lost');
    else if (gpuPass.shouldRecycle(sinceOpen, args.recycleEvery)) await recycle(`${sinceOpen} shaders on this page`);
    sinceOpen++;

    const shader = shaders[i];
    const progress = `[${i + 1}/${shaders.length}]`;
    const shaderUrl = harness.localShaderUrl(shader.id, shader.url);
    if (!fs.existsSync(path.join(BUILD_DIR, shaderUrl))) {
      console.log(`${progress} ${shader.id}: SKIP (no .wgsl at ${shaderUrl})`);
      summary.skipped++;
      pushFailure(failures, { id: shader.id, reason: 'no_wgsl', detail: `missing ${shaderUrl}` });
      checkpoint(shader.id, 'failed', { reason: 'no_wgsl' });
      continue;
    }

    const zoomParams = extractDefaultParams(shader);
    const inputSource = harness.inputSourceForCategory(shader.category || '');

    try {
      const frameCount = warmupFramesForShader(shader, args.frames, warmupOptions);
      const probe = i < args.determinismCheck;
      const render = () => renderPng(shader, shaderUrl, zoomParams, inputSource, frameCount);
      const png = await gpuPass.withTimeout(render(), perShaderTimeout + 15000, shader.id);
      if (!png) {
        summary.failed++;
        console.log(`${progress} ${shader.id}: FAIL (capture failed)`);
        pushFailure(failures, { id: shader.id, reason: 'capture_failed', detail: 'captureThumbnailPng returned null' });
        checkpoint(shader.id, 'failed', { reason: 'capture_failed' });
        continue;
      }

      // A lost device mid-capture means the frame is not to be trusted: fresh page, one more try.
      if (gpuPass.isDeviceLost(criticalErrors) && !retried.has(shader.id)) {
        retried.add(shader.id);
        await recycle('device lost');
        i--;
        continue;
      }

      const { stats, reason } = await classifyPng(png);
      if (reason) {
        const { detail } = recordErrorFrameFailure(failures, summary, shader.id, stats, reason);
        console.log(`${progress} ${shader.id}: FAIL (${reason} ${detail})`);
        checkpoint(shader.id, 'failed', { reason });
        continue;
      }

      // Self-check of the pipeline: the same shader twice must give the same picture on this machine.
      if (probe) {
        const again = await gpuPass.withTimeout(render(), perShaderTimeout + 15000, `${shader.id} (determinism check)`);
        const same = again ? await comparePng(png, again, { meanDeltaE: 0.25, p95DeltaE: 1 }) : null;
        const shown = same ? `mean ΔE ${same.stats.mean.toFixed(3)} p95 ${same.stats.p95.toFixed(3)}` : 'second capture failed';
        console.log(`${progress} ${shader.id}: determinism check ${same && same.within ? 'ok' : 'FAILED'} (${shown})`);
        if (!same || !same.within) {
          summary.failed++;
          pushFailure(failures, { id: shader.id, reason: 'nondeterministic', detail: `two captures on one machine differ: ${shown}` });
          checkpoint(shader.id, 'failed', { reason: 'nondeterministic' });
          continue;
        }
      }

      const outPath = path.join(OUT_DIR, `${shader.id}.png`);
      let kept = false;
      if (args.diffGate && manifest[shader.id] && fs.existsSync(outPath)) {
        try {
          const diff = await comparePng(fs.readFileSync(outPath), png, thresholds);
          kept = diff.within;
          console.log(
            `${progress} ${shader.id}: vs committed PNG mean ΔE ${diff.stats.mean.toFixed(2)} p95 ${diff.stats.p95.toFixed(2)}` +
            ` → ${kept ? 'unchanged, keeping the PNG' : 'changed, replacing it'}`,
          );
        } catch (err) {
          console.log(`${progress} ${shader.id}: committed PNG unreadable (${String(err.message).split('\n')[0]}); replacing it`);
        }
      }
      if (kept) {
        keepExistingThumbnail(manifest, shader.id);
        summary.kept++;
        checkpoint(shader.id, 'kept');
      } else {
        fs.writeFileSync(outPath, await compressPng(png));
        updateManifestEntry(manifest, shader.id, zoomParams, capture);
        summary.success++;
        checkpoint(shader.id, 'captured', { adapter: captureContext.adapter });
      }
      console.log(`${progress} ${shader.id}: OK${kept ? ' (kept)' : ''}`);
      // Persist every capture: a software wave runs for hours and may be interrupted.
      writeManifest(manifest);
    } catch (err) {
      const detail = err.message || String(err);
      const reason = classifyFailure(detail);
      if (reason === 'compile') summary.compile++;
      let recorded;
      if (criticalErrors.length > 0 && reason === 'unknown') {
        recorded = { id: shader.id, reason: 'pipeline', detail: criticalErrors.join(' | ') };
      } else {
        recorded = { id: shader.id, reason, detail };
      }
      criticalErrors.length = 0;
      // A shader that times out can leave the device wedged: every later load then fails.
      // Reload the app; retry a failed load once on the fresh page before recording it.
      const wedged = /Timeout|loadShader failed|failed to load|Target (page|crashed)|closed/i.test(detail);
      if (wedged) {
        console.log(`${progress} ${shader.id}: reloading the app after: ${detail.split('\n')[0]}`);
        await openApp();
        currentSource = null;
        sinceOpen = 0;
        if (/loadShader failed|failed to load/.test(detail) && !retried.has(shader.id)) {
          retried.add(shader.id);
          i--;
          continue;
        }
      }
      pushFailure(failures, recorded);
      checkpoint(shader.id, 'failed', { reason: recorded.reason });
      summary.failed++;
      console.log(`${progress} ${shader.id}: FAIL (${detail})`);
    }

  }
}

// ── Main ────────────────────────────────────────────────────────────────────

/** Entries this process captured; merged into the on-disk manifest so parallel shards don't clobber it. */
const capturedEntries = new Map();

function writeManifest(manifest) {
  const onDisk = fs.existsSync(MANIFEST_PATH) ? JSON.parse(fs.readFileSync(MANIFEST_PATH, 'utf8')) : manifest;
  for (const [id, entry] of capturedEntries) onDisk[id] = entry;
  const tmp = `${MANIFEST_PATH}.${process.pid}.tmp`;
  fs.writeFileSync(tmp, JSON.stringify(onDisk, null, 2) + '\n');
  fs.renameSync(tmp, MANIFEST_PATH);
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  if (args.engine === 'minimal' && args.category !== 'generative') {
    throw new Error(
      `The minimal engine supports only the generative category; got "${args.category}". ` +
      'Use --engine=app for the full catalog.',
    );
  }
  let shaders = loadShaderList(args.category);
  if (args.priority === 'attract') {
    shaders = applyAttractPriority(shaders);
  }
  const skipIds = loadThumbnailSkipIds();
  shaders = shaders.filter(s => !skipIds.has(s.id));
  if (args.ids) shaders = shaders.filter(s => args.ids.includes(s.id));
  if (args.shardIndex !== null && args.shardCount !== null) {
    shaders = shaders.filter((_, i) => i % args.shardCount === args.shardIndex);
  }

  fs.mkdirSync(OUT_DIR, { recursive: true });
  const manifest = fs.existsSync(MANIFEST_PATH)
    ? JSON.parse(fs.readFileSync(MANIFEST_PATH, 'utf8'))
    : {};

  if (args.recaptureHost) {
    shaders = shaders.filter(s => capturedOn(s.id, manifest, args.recaptureHost));
  } else if (args.stale && !args.force) {
    shaders = shaders.filter(s => isStaleThumbnail(s.id, manifest));
  } else if (args.skipExisting && !args.force) {
    shaders = shaders.filter(s => !hasExistingThumbnail(s.id, manifest));
  }

  if (args.limit) shaders = shaders.slice(0, args.limit);

  if (shaders.length === 0) {
    console.log('No shaders to process.');
    return;
  }

  if (skipIds.size > 0) {
    console.log(`[thumbnails] Skipping ${skipIds.size} allowlisted shader(s)`);
  }

  console.log(
    `[thumbnails] Generating ${shaders.length} thumbnail(s) ` +
    `(engine=${args.engine}, adapter=${args.adapter}, category=${args.category}, size=${args.size}, ` +
    `frames=${args.frames}, t=${args.time}${args.gpuPass ? ', gpu-pass' : ''})`,
  );

  let summary;
  let failures;
  try {
    if (args.engine === 'minimal') {
      ({ summary, failures } = await runMinimalEngine(args, shaders, manifest));
    } else if (args.engine === 'app') {
      ({ summary, failures } = await runAppEngine(args, shaders, manifest));
    } else {
      throw new Error(`Unknown engine "${args.engine}" — use app or minimal`);
    }
  } catch (err) {
    const reason = classifyFailure(err.message);
    const runFailures = [];
    pushFailure(runFailures, { id: '*', reason, detail: err.message });
    const payload = {
      generated_at: new Date().toISOString(),
      engine: args.engine,
      summary: emptySummary(),
      failures: runFailures,
    };
    writeFailureReport(args.report, payload);
    throw err;
  }

  writeManifest(manifest);

  const payload = {
    generated_at: new Date().toISOString(),
    engine: args.engine,
    summary,
    failures,
  };
  if (failures.length > 0) {
    writeFailureReport(args.report, payload);
  }

  console.log('');
  console.log(`[thumbnails] Done. success=${summary.success} failed=${summary.failed} skipped=${summary.skipped}`);
  if (summary.black_frame > 0) console.log(`[thumbnails] black_frame=${summary.black_frame}`);
  if (summary.magenta_frame > 0) console.log(`[thumbnails] magenta_frame=${summary.magenta_frame}`);
  if (summary.error_frame > 0) console.log(`[thumbnails] error_frame=${summary.error_frame}`);
  if (summary.flat_frame > 0) console.log(`[thumbnails] flat_frame=${summary.flat_frame}`);
  if (summary.transparent_frame > 0) console.log(`[thumbnails] transparent_frame=${summary.transparent_frame}`);
  if (summary.kept > 0) console.log(`[thumbnails] kept=${summary.kept} (recapture matched the committed PNG; only source_hash moved)`);
  if (summary.compile > 0) console.log(`[thumbnails] compile=${summary.compile}`);
  console.log(`[thumbnails] Manifest: ${MANIFEST_PATH}`);
  if (failures.length > 0) console.log(`[thumbnails] Failures: ${args.report}`);
  if (args.gpuPass && summary.failed > 0) process.exitCode = gpuPass.EXIT.FAILURES;
}

/**
 * Read a shader the way the app compiles it: `#include` expanded by the same
 * expander the runtime ships (public/wasm/bridge/wgslInclude.js). The minimal
 * engine hands the source straight to createShaderModule, which has no
 * preprocessor, so a shader that includes _prelude.wgsl must be expanded here.
 */
async function readShaderSource(wgslPath) {
  const source = fs.readFileSync(wgslPath, 'utf8');
  const { expandWgslIncludes } = await import(
    pathToFileURL(path.join(__dirname, '..', 'public', 'wasm', 'bridge', 'wgslInclude.js')).href
  );
  const libraryDir = path.dirname(wgslPath);
  return expandWgslIncludes(
    source,
    async (name) => {
      const file = path.join(libraryDir, name);
      return fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : null;
    },
    path.basename(wgslPath),
  );
}

if (require.main === module) {
  main().catch(e => {
    console.error('[thumbnails] Fatal error:', e.message || e);
    process.exit(e instanceof SoftwareAdapterError ? gpuPass.EXIT.SOFTWARE_ADAPTER : gpuPass.EXIT.FATAL);
  });
}

module.exports = {
  parseArgs,
  chromiumArgs,
  launchOptions,
  pushFailure,
  captureContext,
  keepExistingThumbnail,
  captureHostFor,
  withListCategory,
  loadAllCatalogShaders,
  capturedOn,
  hasExistingThumbnail,
  isStaleThumbnail,
  classifyFailure,
  extractDefaultParams,
  warmupFramesForShader,
  SIM_WARMUP_FRAMES,
  HISTORY_RING_WARMUP_FRAMES,
  emptySummary,
  WARMUP_SHADER_IDS,
  applyAttractPriority,
  hasFourLiveParams,
  loadAttractPriorityIds,
  readShaderSource,
};
