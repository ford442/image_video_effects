#!/usr/bin/env node
/**
 * verify-shader-audio.mjs: render a few seconds of every sound shader and listen for faults.
 *
 *   npm run verify:shader-audio                      # every definition with audioOutput + the template
 *   npm run verify:shader-audio -- my-shader         # by id, or a path to a .wgsl file
 *   npm run verify:shader-audio -- my-shader --wav=out/   # also write WAV files to listen to
 *
 * Fails on NaN, silence at the default sliders, DC offset, clipping and jumps at block boundaries
 * (limits: scripts/lib/audioChecks.mjs). Runs on software WebGPU in headless Chromium, so it needs
 * no GPU and no build. It says nothing about speed: dropouts need real hardware. docs/AUDIO_OUT.md.
 */
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { audioProblems, measure, wavFile } from './lib/audioChecks.mjs';
import { renderShaderAudio } from './lib/audiorenderCore.mjs';
import { expandIncludes } from './lib/minirenderCore.mjs';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const { SWIFTSHADER_WEBGPU_ARGS } = require('./lib/swiftshaderArgs.js');
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const SHADERS = path.join(ROOT, 'public/shaders');
const TEMPLATE = path.join(SHADERS, '_template_sound.wgsl');
const contract = (name) => JSON.parse(fs.readFileSync(path.join(ROOT, 'src/contracts', name), 'utf8'));

const FLAGS = new Set(['wav']);
const args = process.argv.slice(2);
const wanted = args.filter((a) => !a.startsWith('--'));
const flags = Object.fromEntries(args.filter((a) => a.startsWith('--')).map((a) => {
  const [name, value = ''] = a.slice(2).split('=');
  if (!FLAGS.has(name) || !value) { console.error(`unknown or empty option ${a}`); process.exit(2); }
  return [name, value];
}));

const MIDDLE = { defaults: [0.5, 0.5, 0.5, 0.5], min: [0, 0, 0, 0], max: [1, 1, 1, 1] };

/** Every sound shader: [{ name, file, sliders: { defaults, min, max }, unsupported? }]. */
function soundShaders() {
  const dir = path.join(ROOT, 'shader_definitions');
  const found = [];
  for (const entry of fs.readdirSync(dir, { recursive: true })) {
    if (!entry.endsWith('.json')) continue;
    const def = JSON.parse(fs.readFileSync(path.join(dir, entry), 'utf8'));
    if (def.audioOutput !== true) continue;
    const sliders = structuredClone(MIDDLE);
    (def.params ?? []).forEach((p, i) => {
      const lane = p.mapping ? 'xyzw'.indexOf(p.mapping.slice(-1)) : i;
      if (lane < 0 || lane > 3) return;
      sliders.defaults[lane] = p.default;
      sliders.min[lane] = p.min;
      sliders.max[lane] = p.max;
    });
    found.push({
      name: def.id,
      file: path.join(ROOT, 'public', def.url),
      sliders,
      unsupported: def.simRing ? 'simRing' : def.multipass ? 'multipass' : null,
    });
  }
  return [...found, { name: '_template_sound', file: TEMPLATE, sliders: MIDDLE }];
}

function select() {
  const all = soundShaders();
  if (wanted.length === 0) return all;
  return wanted.map((w) => {
    const hit = all.find((s) => s.name === w || path.resolve(w) === s.file);
    if (hit) return hit;
    if (w.endsWith('.wgsl') && fs.existsSync(w)) return { name: path.basename(w, '.wgsl'), file: path.resolve(w), sliders: MIDDLE };
    console.error(`${w}: not a .wgsl file, and no definition with that id sets audioOutput`);
    return process.exit(2);
  });
}

/** Between them: both usual sample rates, both colour formats, every slider at its ends, loud input. */
function cases({ defaults, min, max }) {
  const ends = [0, 1, 2, 3].flatMap((lane) => [min, max].map((end) => defaults.map((d, i) => (i === lane ? end[i] : d))));
  return [
    { name: 'defaults', sampleRate: 48_000, format: 'rgba16float', mustSound: true, steps: [{ seconds: 4, params: defaults }] },
    { name: 'defaults at 44.1 kHz', sampleRate: 44_100, format: 'rgba32float', mustSound: true, steps: [{ seconds: 3, params: defaults }] },
    {
      name: 'sliders jumping', sampleRate: 48_000, format: 'rgba16float', mustSound: false,
      steps: [...ends, min, max, defaults].map((params) => ({ seconds: 0.3, params })),
    },
    {
      name: 'loud input, pointer held', sampleRate: 48_000, format: 'rgba16float', mustSound: false,
      steps: [
        { seconds: 1, params: defaults, bands: [1, 1, 1] },
        { seconds: 1, params: defaults, bands: [1, 1, 1], mouse: [0.2, 0.3, 1] },
        { seconds: 1, params: defaults, mouse: [0.8, 0.7, 1] },
      ],
    },
  ];
}

const readLibrary = (dir, name) => {
  const file = path.join(dir, name);
  return fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : null;
};

async function main() {
  const shaders = select();
  const [group0, group2] = [contract('bind_group0.json'), contract('bind_group2.json')];
  // WebGPU needs a secure context; localhost is one, about:blank is not.
  const server = http.createServer((_q, r) => { r.setHeader('content-type', 'text/html'); r.end('<!doctype html>'); });
  await new Promise((r) => { server.listen(0, '127.0.0.1', r); });
  const preinstalled = '/opt/pw-browsers/chromium';
  const executablePath = !fs.existsSync(chromium.executablePath()) && fs.existsSync(preinstalled) ? preinstalled : undefined;
  const browser = await chromium.launch({ args: [...SWIFTSHADER_WEBGPU_ARGS, '--no-sandbox'], executablePath });
  let failed = 0;
  try {
    const page = await browser.newPage();
    await page.goto(`http://localhost:${server.address().port}/`);
    for (const shader of shaders) {
      if (shader.unsupported) {
        console.error(`FAIL ${shader.name}: this test cannot render ${shader.unsupported} shaders yet (scripts/lib/audiorenderCore.mjs)`);
        failed++;
        continue;
      }
      const source = expandIncludes(fs.readFileSync(shader.file, 'utf8'), [SHADERS], readLibrary);
      for (const c of cases(shader.sliders)) {
        const label = `${shader.name} [${c.name}]`;
        const src = c.format === 'rgba16float' ? source.replace(/\brgba32float\b/g, 'rgba16float') : source;
        const result = await page.evaluate(renderShaderAudio, {
          src, group0, group2, format: c.format, sampleRate: c.sampleRate, steps: c.steps, size: 128, fps: 60, startTime: 100,
        });
        if (result.error) {
          console.error(`FAIL ${label}: ${result.error}`);
          failed++;
          continue;
        }
        const bytes = Uint8Array.from(Buffer.from(result.pcm, 'base64'));
        const samples = new Float32Array(bytes.buffer);
        const left = samples.filter((_, i) => i % 2 === 0);
        const right = samples.filter((_, i) => i % 2 === 1);
        if (flags.wav) {
          fs.mkdirSync(flags.wav, { recursive: true });
          const file = path.join(flags.wav, `${label.replace(/[^\w.-]+/g, '-').replace(/-$/, '')}.wav`);
          fs.writeFileSync(file, wavFile(left, right, c.sampleRate));
        }
        const problems = audioProblems({ left, right, blockFrames: result.blockFrames, mustSound: c.mustSound });
        const [l, r] = [measure(left), measure(right)];
        const db = (x) => (x > 0 ? (20 * Math.log10(x)).toFixed(1) : '-inf');
        console.log(`${problems.length ? 'FAIL' : 'ok  '} ${label}: peak ${db(Math.max(l.peak, r.peak))} dB, RMS ${db(Math.max(l.rms, r.rms))} dB`);
        for (const p of problems) console.error(`       ${p}`);
        if (problems.length) failed++;
      }
    }
  } finally {
    await browser.close();
    server.close();
  }
  console.log(failed ? `\nshader audio: ${failed} failures` : `\nshader audio: ${shaders.length} shaders pass`);
  process.exitCode = failed ? 1 : 0;
}

await main();
