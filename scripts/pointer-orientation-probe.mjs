#!/usr/bin/env node
/**
 * pointer-orientation-probe.mjs: does a generative shader react under the pointer, or at the
 * vertically mirrored spot?
 *
 * The rule (docs/BINDING_CONTRACT.md#pointer-and-ripple-orientation): the pointer and click
 * ripples arrive in canvas uv with y = 0 at the TOP, and in Generative input mode the present pass
 * shows storage row 0 at the BOTTOM. So a gen-* shader that is right reacts near storage
 * v = 1 - mouse.y, and one that uses the raw pointer reacts near storage v = mouse.y.
 *
 * Method, per shader, on the shared minirender core (scripts/lib/minirenderCore.mjs):
 *   pointer: hold the pointer (pressed) near the top, then near the bottom of the canvas, and once
 *            at a control spot on the centre row (x = 0.8, y = 0.5, which no flip moves). Each
 *            probe frame minus the control frame is the change the pointer caused.
 *   ripple:  the same with one click ripple instead of the pointer.
 * For each probe it measures the mean change in a disc around the correct spot (x, 1 - y) and
 * around the mirrored spot (x, y), and the mean change elsewhere (control disc excluded).
 *   no response    the change is below NOISE everywhere
 *   global         neither disc stands out from the rest of the frame (LOCALITY): the pointer
 *                  drives something frame-wide (zoom, speed, hue) and position says nothing
 *   correct        the correct disc holds >= SPLIT of the two discs' change
 *   mirrored       the mirrored disc does
 *   inconclusive   anything else
 * The top and bottom probes must agree for a correct / mirrored verdict; otherwise the shader is
 * inconclusive. vCentroid is the row centroid of the change in the probe's column band (storage v,
 * 0 = row 0), printed so a reader can check a verdict by eye.
 *
 *   node scripts/pointer-orientation-probe.mjs [options] <file.wgsl | shader-id> ...
 *   node scripts/pointer-orientation-probe.mjs --calibrate [options]
 *
 * Options:
 *   --gpu=swiftshader  (default) Playwright Chromium with the SwiftShader flags, as minirender
 *   --gpu=node         the `webgpu` npm package (Dawn) in Node; not a repo dependency. Point
 *                      MINIRENDER_WEBGPU_MODULE at it if it is not resolvable. On a GPU-less Linux
 *                      host it needs a software Vulkan driver (mesa lavapipe:
 *                      VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json).
 *   --size=128 --frames=16 --t0=20 --tend=1.0   (size: a multiple of 16)
 *   --json=<path>      write every measurement as JSON
 *   --md=<path>        write a markdown table
 *   --calibrate        probe the known-bad parents and the fixed versions listed in
 *                      scripts/fixtures/pointer_orientation/calibration.json (read with git show;
 *                      fetch a missing commit with `git fetch --depth=1 origin <sha>`) and exit 1
 *                      if any expectation fails. Any run also exits 1 when a shader cannot be
 *                      probed (missing file, compile or validation error).
 *
 * Limits: the target is square and the source black (no image input), so a shader whose pointer
 * effect needs an image or a longer warm-up can read "no response". The probe tests storage
 * orientation only; it says nothing about how the shader looks.
 */
import { execFileSync } from 'node:child_process';
import { createRequire } from 'node:module';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { expandIncludes, renderComputeFrames } from './lib/minirenderCore.mjs';

const ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const SHADER_DIR = path.join(ROOT, 'public', 'shaders');
const CALIBRATION = path.join(ROOT, 'scripts', 'fixtures', 'pointer_orientation', 'calibration.json');

// Probe geometry, in canvas uv (y = 0 at the top). The control spot sits on the centre row, so
// it lands on the same storage row with or without a flip and cannot favour either verdict.
export const PROBES = [
  { name: 'top', x: 0.25, y: 0.2 },
  { name: 'bottom', x: 0.25, y: 0.8 },
];
export const CONTROL = { x: 0.8, y: 0.5 };
export const DISC_R = 0.15; // disc radius, uv
export const CONTROL_R = 0.2; // excluded around the control spot
export const NOISE = 1e-3; // max |change| (rgb sum) below this is no response
export const LOCALITY = 2.0; // a disc must be this many times denser than the rest of the frame
export const SPLIT = 0.7; // share of the two discs' change that decides a probe

/** Measure one probe frame against its control frame. Pure; exported for tests. */
export function measureProbe(probe, control, W, H, at) {
  const D = new Float32Array(W * H);
  let maxD = 0;
  let nonFinite = 0;
  for (let i = 0; i < W * H; i++) {
    let d = 0;
    for (let c = 0; c < 3; c++) {
      const a = probe[i * 4 + c];
      const b = control[i * 4 + c];
      if (!Number.isFinite(a) || !Number.isFinite(b)) { nonFinite++; continue; }
      d += Math.abs(a - b);
    }
    D[i] = d;
    if (d > maxD) maxD = d;
  }
  const correct = { x: at.x, v: 1 - at.y };
  const mirrored = { x: at.x, v: at.y };
  let sC = 0, nC = 0, sM = 0, nM = 0, sR = 0, nR = 0, wV = 0, wS = 0;
  for (let y = 0; y < H; y++) {
    const v = (y + 0.5) / H;
    for (let x = 0; x < W; x++) {
      const u = (x + 0.5) / W;
      const d = D[y * W + x];
      const inControl = Math.hypot(u - CONTROL.x, v - CONTROL.y) < CONTROL_R;
      if (Math.hypot(u - correct.x, v - correct.v) < DISC_R) { sC += d; nC++; }
      else if (Math.hypot(u - mirrored.x, v - mirrored.v) < DISC_R) { sM += d; nM++; }
      else if (!inControl) { sR += d; nR++; }
      if (!inControl && Math.abs(u - at.x) < 0.2) { wV += d * v; wS += d; }
    }
  }
  const densC = sC / Math.max(nC, 1);
  const densM = sM / Math.max(nM, 1);
  const densRest = sR / Math.max(nR, 1);
  const locality = Math.max(densC, densM) / (densRest + 1e-6);
  const share = densC + densM > 0 ? densC / (densC + densM) : 0.5;
  let label;
  if (maxD < NOISE) label = 'no response';
  else if (locality < LOCALITY) label = 'global';
  else if (share >= SPLIT) label = 'correct';
  else if (share <= 1 - SPLIT) label = 'mirrored';
  else label = 'inconclusive';
  const r = (n) => +n.toFixed(4);
  return {
    label,
    share: r(share),
    locality: +locality.toFixed(2),
    maxD: r(maxD),
    vCentroid: wS > 0 ? r(wV / wS) : null,
    expectV: { correct: r(correct.v), mirrored: r(mirrored.v) },
    nonFinite,
  };
}

/**
 * Combine the top and bottom probes into one verdict. Pure; exported for tests.
 *
 * strong: both probes are local (LOCALITY) and land in the same disc (SPLIT).
 * weak:   the response is frame-wide (a field source, a growth attractor), so neither disc stands
 *         out, but both probes lean the same way (|share - 0.5| >= WEAK_SHARE) and the row
 *         centroid moves with the probe (top minus bottom >= WEAK_SHIFT, sign by orientation).
 *         Moving the pointer from top to bottom cancels whatever does not depend on its y.
 */
export const WEAK_SHARE = 0.15;
export const WEAK_SHIFT = 0.1;
export function combine([top, bottom]) {
  const labels = [top.label, bottom.label];
  if (top.label === bottom.label && (top.label === 'correct' || top.label === 'mirrored')) {
    return { verdict: top.label, strength: 'strong' };
  }
  const answered = labels.every((l) => l !== 'no response');
  if (answered && top.vCentroid != null && bottom.vCentroid != null) {
    const shift = top.vCentroid - bottom.vCentroid; // correct: top probe reacts at v = 0.8, bottom at 0.2
    const lean = [top.share, bottom.share].map((x) => x - 0.5);
    for (const [verdict, sign] of [['correct', 1], ['mirrored', -1]]) {
      if (lean.every((l) => sign * l >= WEAK_SHARE) && sign * shift >= WEAK_SHIFT) {
        return { verdict, strength: labels.every((l) => l === verdict) ? 'strong' : 'weak' };
      }
    }
  }
  if (labels.every((l) => l === 'no response' || l === 'global')) return { verdict: 'no local response', strength: null };
  return { verdict: 'inconclusive', strength: null };
}

/**
 * Static hint: lines that look like a y flip (`1.0 - uv.y`, `1.0 - u.zoom_config.z`,
 * `0.5 - mouse.y`, `genPointerUv()`). A shader can be right with or without one, and a flip can
 * sit on the uv side instead of the pointer side, so this never decides a verdict. It marks a
 * "mirrored" verdict that needs a code read before anyone changes the file: a pointer that
 * scatters things (a flock that flees a pressed pointer) can push the change to the far side.
 */
const FLIP_RE = /(?:1(?:\.0)?\s*-\s*[A-Za-z_][\w.]*\.(?:y|z)\b)|(?:0\.5\s*-\s*[A-Za-z_]*[Mm]ouse\w*\.y\b)|\bgen(?:Pointer|Ripple)Uv\s*\(/;
export function staticFlipLines(src) {
  const hits = [];
  src.split('\n').forEach((line, i) => {
    const code = line.replace(/\/\/.*$/, '');
    if (FLIP_RE.test(code)) hits.push(i + 1);
  });
  return hits;
}

function parseArgs(argv) {
  const opts = { gpu: 'swiftshader', press: 1, window: 0, size: 128, frames: 16, t0: 20, tEnd: 1.0, json: null, md: null, calibrate: false, targets: [] };
  for (const a of argv) {
    const m = /^--([a-z0-9]+)(?:=(.*))?$/.exec(a);
    if (!m) { opts.targets.push(a); continue; }
    const [, k, v] = m;
    if (k === 'gpu') opts.gpu = v;
    else if (k === 'press') opts.press = +v;
    else if (k === 'window') opts.window = +v;
    else if (k === 'size') opts.size = +v;
    else if (k === 'frames') opts.frames = +v;
    else if (k === 't0') opts.t0 = +v;
    else if (k === 'tend') opts.tEnd = +v;
    else if (k === 'json') opts.json = v;
    else if (k === 'md') opts.md = v;
    else if (k === 'calibrate') opts.calibrate = true;
    else throw new Error(`unknown option --${k}`);
  }
  if (!['swiftshader', 'node'].includes(opts.gpu)) throw new Error(`--gpu must be swiftshader or node, not ${opts.gpu}`);
  // The readback copies rgba32float rows (16 bytes a pixel) and WebGPU needs 256-byte rows.
  if (!(opts.size > 0 && opts.size % 16 === 0)) throw new Error(`--size must be a positive multiple of 16, not ${opts.size}`);
  return opts;
}

const readLib = (dir, name) => {
  const p = path.join(dir, name);
  return fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : null;
};

function loadSource(target) {
  const file = target.endsWith('.wgsl') ? path.resolve(target) : path.join(SHADER_DIR, `${target}.wgsl`);
  const text = fs.readFileSync(file, 'utf8');
  return { id: path.basename(file, '.wgsl'), src: expandIncludes(text, [path.dirname(file), SHADER_DIR], readLib) };
}

function gitShow(sha, rel) {
  try {
    return execFileSync('git', ['-C', ROOT, 'show', `${sha}:${rel}`], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });
  } catch {
    throw new Error(`git show ${sha}:${rel} failed; fetch it first: git fetch --depth=1 origin ${sha}`);
  }
}

/** A renderer: (opts) => Promise<{data, W, H} | {errs}>, plus close(). */
async function openRenderer(kind) {
  if (kind === 'node') {
    const spec = process.env.MINIRENDER_WEBGPU_MODULE || 'webgpu';
    let mod;
    try {
      mod = spec.startsWith('/') || spec.startsWith('.') ? await import(pathToFileURL(path.resolve(spec)).href) : await import(spec);
    } catch {
      mod = await import(pathToFileURL(createRequire(path.join(process.cwd(), 'x.js')).resolve(spec)).href);
    }
    Object.assign(globalThis, mod.globals);
    globalThis.__minirenderGpu = mod.create([]);
    return { render: (o) => renderComputeFrames(o), close: async () => { delete globalThis.__minirenderGpu; } };
  }
  const { chromium } = createRequire(import.meta.url)('playwright');
  const { SWIFTSHADER_WEBGPU_ARGS } = createRequire(import.meta.url)('./lib/swiftshaderArgs.js');
  const server = http.createServer((q, r) => { r.writeHead(200, { 'content-type': 'text/html' }); r.end('<!doctype html><html><body></body></html>'); });
  await new Promise((res) => server.listen(0, '127.0.0.1', res));
  const browser = await chromium.launch({ headless: true, args: [...SWIFTSHADER_WEBGPU_ARGS, '--no-sandbox'] });
  const page = await browser.newPage();
  await page.goto(`http://127.0.0.1:${server.address().port}/`);
  return {
    render: (o) => page.evaluate(renderComputeFrames, o),
    close: async () => { await browser.close(); server.close(); },
  };
}

async function probeShader(renderer, src, opts) {
  const base = {
    src, size: opts.size, frames: opts.frames, tEnd: opts.tEnd, T0: opts.t0,
    params: [0.5, 0.5, 0.5, 0.5], audio: [0, 0, 0], RIPS: [],
  };
  const frame = async (extra) => {
    const r = await renderer.render({ ...base, ...extra });
    if (r.errs) throw new Error(r.errs.join('; '));
    if (r.verr) throw new Error(`validation: ${r.verr}`);
    return r;
  };
  // Late click: an expanding ring is still near its origin when the last frame is read.
  const clickAt = opts.t0 + opts.tEnd * 0.7;
  const result = { pointer: {}, ripple: {} };
  // Pointer: pressed and held for every frame; the ripple list stays empty.
  const pc = await frame({ mouse: [CONTROL.x, CONTROL.y, opts.press] });
  for (const p of PROBES) {
    const r = opts.window > 0
      ? await frame({ mouse: [CONTROL.x, CONTROL.y, opts.press], MOUSE_AFTER: [opts.frames - opts.window, p.x, p.y, opts.press] })
      : await frame({ mouse: [p.x, p.y, opts.press] });
    result.pointer[p.name] = measureProbe(r.data, pc.data, r.W, r.H, p);
  }
  // Ripple: one click, the pointer parked (not pressed) on the control spot in every frame.
  const rc = await frame({ mouse: [CONTROL.x, CONTROL.y, 0], RIPS_ABS: [[CONTROL.x, CONTROL.y, clickAt]] });
  for (const p of PROBES) {
    const r = await frame({ mouse: [CONTROL.x, CONTROL.y, 0], RIPS_ABS: [[p.x, p.y, clickAt]] });
    result.ripple[p.name] = measureProbe(r.data, rc.data, r.W, r.H, p);
  }
  for (const kind of ['pointer', 'ripple']) Object.assign(result[kind], combine(PROBES.map((p) => result[kind][p.name])));
  return result;
}

const tagV = (r) => (r.strength === 'weak' ? `${r.verdict} (weak)` : r.verdict);

function row(name, res) {
  if (res.error) return `| ${name} | error | error | - | ${res.error.replace(/\|/g, '/').slice(0, 120)} |`;
  const fmt = (kind) => PROBES.map((p) => {
    const m = res[kind][p.name];
    return `${p.name} ${m.label} (share ${m.share}, loc ${m.locality}, v ${m.vCentroid ?? '-'})`;
  }).join('; ');
  return `| ${name} | ${tagV(res.pointer)} | ${tagV(res.ripple)} | ${res.flipLines} | pointer: ${fmt('pointer')}<br>ripple: ${fmt('ripple')} |`;
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  const jobs = [];
  let cases = null;
  if (opts.calibrate) {
    cases = JSON.parse(fs.readFileSync(CALIBRATION, 'utf8')).cases;
    const fixtureDir = path.dirname(CALIBRATION);
    for (const c of cases) {
      const rel = `public/shaders/${c.id}.wgsl`;
      for (const which of ['parent', 'fixed']) {
        const file = c[`${which}File`];
        jobs.push(file
          ? { name: `${c.id} @ ${which} ${file}`, c, which, src: () => expandIncludes(fs.readFileSync(path.join(fixtureDir, file), 'utf8'), [fixtureDir, SHADER_DIR], readLib) }
          : { name: `${c.id} @ ${which} ${c[which].slice(0, 8)}`, c, which, src: () => expandIncludes(gitShow(c[which], rel), [SHADER_DIR], readLib) });
      }
    }
  } else {
    if (!opts.targets.length) throw new Error('name at least one shader file or id, or pass --calibrate');
    for (const t of opts.targets) jobs.push({ name: path.basename(t, '.wgsl'), src: () => loadSource(t).src });
  }
  const renderer = await openRenderer(opts.gpu);
  const out = [];
  let failures = 0;
  let errors = 0;
  try {
    for (const j of jobs) {
      const t = Date.now();
      let res;
      try {
        const src = j.src();
        res = await probeShader(renderer, src, opts);
        res.flipLines = staticFlipLines(src).length;
      } catch (e) {
        res = { error: String(e.message || e) };
      }
      const entry = { name: j.name, ms: Date.now() - t, ...res };
      if (res.error) errors++;
      if (j.c) {
        const want = j.c.expect[j.which];
        entry.expect = want;
        entry.ok = Object.entries(want).every(([kind, label]) => res[kind] && res[kind].verdict === label);
        if (!entry.ok) failures++;
      }
      out.push(entry);
      const tag = j.c ? (entry.ok ? 'PASS' : 'FAIL') : '';
      console.log([tag, j.name, res.error ? `error ${res.error}` : `pointer=${tagV(res.pointer)} ripple=${tagV(res.ripple)}`, `${entry.ms}ms`].filter(Boolean).join('  '));
    }
  } finally {
    await renderer.close();
  }
  const meta = { gpu: opts.gpu, size: opts.size, frames: opts.frames, t0: opts.t0, tEnd: opts.tEnd, probes: PROBES, control: CONTROL, discR: DISC_R, noise: NOISE, locality: LOCALITY, split: SPLIT, weakShare: WEAK_SHARE, weakShift: WEAK_SHIFT };
  if (opts.json) fs.writeFileSync(opts.json, `${JSON.stringify({ meta, results: out }, null, 2)}\n`);
  if (opts.md) {
    const lines = [
      '| Shader | Pointer | Ripple | Flip-like lines | Probes (share = correct disc / both discs; loc = disc vs rest of frame; v = row centroid) |',
      '|---|---|---|---|---|',
      ...out.map((e) => row(e.expect ? `${e.name} (expect pointer ${e.expect.pointer ?? '-'}, ripple ${e.expect.ripple ?? '-'}: ${e.ok ? 'pass' : 'FAIL'})` : e.name, e)),
    ];
    fs.writeFileSync(opts.md, `${lines.join('\n')}\n`);
  }
  if (cases) console.log(failures ? `${failures} calibration expectation(s) failed` : 'calibration: every expectation met');
  if (errors) console.log(`${errors} shader(s) could not be probed (load, compile or validation error)`);
  // 1: a calibration expectation failed or a shader could not be probed. A measured verdict
  // (mirrored, inconclusive) is a result, not an error, and leaves the exit status at 0.
  process.exitCode = failures || errors ? 1 : 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) {
  main().catch((e) => { console.error(e.message || e); process.exit(2); });
}
