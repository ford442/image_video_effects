#!/usr/bin/env node
/**
 * shader-minirender.mjs: render ONE catalog compute shader on SwiftShader and print picture stats.
 *
 * The cloud VM has no GPU, but Playwright's Chromium with the six SwiftShader flags runs WebGPU
 * compute (see AGENTS.md). This script compiles a shader against the same bind group layout the
 * app uses (src/renderer/webgpu/pipeline.ts), runs N frames with the A -> C feedback copy, reads
 * writeTexture back and writes a three-panel PNG: rgb | rgb over white by alpha | alpha.
 * It is the proof tool for upgrade batches (docs/SHADER_UPGRADE_BATCH.md section 3b): render HEAD,
 * render your edit, compare the numbers and LOOK at both PNGs. It is not a performance reference
 * and not a substitute for real-GPU QA or thumbnails.
 *
 *   node scripts/shader-minirender.mjs <file.wgsl> <out.png> [size=160] [frames=20] [tEnd=1.5]
 *        [p1,p2,p3,p4] [mouseX,mouseY,down] [bass,mid,treble]
 *
 * Prints one JSON line: compileMs, frameMs, nan (non-finite pixels), meanL, stdL, meanA, verr
 * (WebGPU validation error or null). A compile error prints ERRORS and exits 1.
 *
 * Environment switches:
 *   SRC=img | SRC=tex   synthetic source photo (smooth | gratings, steps, speckle) plus a synthetic
 *                       depth map. Without SRC the source is black: fine for generative shaders,
 *                       useless for image effects.
 *   SRCFLAT=0.5         flat grey source rgb (needs SRC)
 *   T0=600              start time in seconds; frames span (T0, T0 + tEnd]. Render a late time
 *                       too: drifts that grow without bound only show there.
 *   RIPPLES="x,y,age;x,y,age"   click ripples (uv, seconds before each frame's time)
 *   MPATH='[[x,y,down],[x,y,down]]'  pointer path, interpolated across the frames
 *   SEEDC=r,g,b,a       constant initial dataTextureC;  CPROC=1 seeds C from a blurred source
 *   NOFB=1              skip the A -> C copy (C stays as seeded)
 *   A16=1               bind A/B/C as rgba16float
 *   RAW=<path>          also dump the float32 RGBA frame
 *
 * Facts that differ from what you see in the app:
 *   - PNG rows are storage rows. In Generative input mode the app presents storage row 0 at the
 *     BOTTOM, so flip a gen-* PNG vertically before judging it. Pointer and clicks: see
 *     docs/BINDING_CONTRACT.md#pointer-and-ripple-orientation; scripts/pointer-orientation-probe.mjs
 *     checks a shader against it.
 *   - The app's present blit applies pow(rgb, 1/2.2) and ignores alpha; the PNG is linear, so the
 *     app looks brighter.
 *   - extraBuffer is rewritten in full every frame, as in the app: [0..2] audio, [5..132] zero
 *     FFT, [133..255] zero. State a shader writes there does not survive a frame.
 *   - Square target, 16x16 dispatch, no history ring (binding 13 is a 1-layer dummy).
 *
 * Needs `playwright` (repo devDependency, or the preinstalled global one) and python3 with Pillow.
 */
import { createRequire } from 'module';
const { chromium } = createRequire(import.meta.url)('playwright');
import fs from 'fs';
import http from 'http';
import path from 'path';
import { renderComputeFrames } from './lib/minirenderCore.mjs';

const T0 = +(process.env.T0 || 0);
const SRCTEX = process.env.SRC === 'tex'; const RIPS = process.env.RIPPLES ? process.env.RIPPLES.split(';').map(r=>r.split(',').map(Number)) : []; const SRCIMG = process.env.SRC === 'img' || SRCTEX; const A16 = process.env.A16 === '1'; const MPATH = process.env.MPATH ? JSON.parse(process.env.MPATH) : null; const SRCFLAT = process.env.SRCFLAT ? +process.env.SRCFLAT : null; const SEEDC = process.env.SEEDC ? process.env.SEEDC.split(',').map(Number) : null; const CPROC = process.env.CPROC === '1'; const NOFB = process.env.NOFB === '1'; const MULT = process.env.MULT ? +process.env.MULT : 1; // optional start time: frames span [T0, T0 + tEnd]
const [wgslPath, outPng, sizeS = '160', framesS = '20', tEndS = '1.5', paramsS = '', mouseS = '0.5,0.5,0', audioS = '0,0,0'] = process.argv.slice(2);
const shaderDir = path.dirname(wgslPath);
let src = fs.readFileSync(wgslPath, 'utf8');
src = src.replace(/#include\s+"([^"]+)"/g, (_, f) => fs.readFileSync(path.join(shaderDir, f), 'utf8'));
if (process.env.A16 === '1') { src = src.replace(/(dataTexture[AB]: texture_storage_2d<)rgba32float/g, '$1rgba16float'); }
const params = paramsS ? paramsS.split(',').map(Number) : [1, 1, 1, 1];
const mouse = mouseS.split(',').map(Number);
const audio = audioS.split(',').map(Number);

const html = '<!doctype html><html><body></body></html>';
const server = http.createServer((q, r) => { r.writeHead(200, { 'content-type': 'text/html' }); r.end(html); });
await new Promise(res => server.listen(0, '127.0.0.1', res));
const port = server.address().port;
const browser = await chromium.launch({ headless: true, args: ['--enable-unsafe-webgpu', '--enable-features=Vulkan', '--use-vulkan=swiftshader', '--use-webgpu-adapter=swiftshader', '--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--no-sandbox'] });
const page = await browser.newPage();
await page.goto(`http://127.0.0.1:${port}/`);
const t0 = Date.now();
const result = await page.evaluate(renderComputeFrames, { src, size: +sizeS, frames: +framesS, tEnd: +tEndS, params, mouse, audio, T0, SRCIMG, SRCTEX, RIPS, A16, MPATH, SRCFLAT, SEEDC, CPROC, NOFB });
await browser.close(); server.close();
if (result.errs) { console.log('ERRORS', result.errs.join('\n')); process.exit(1); }
const { W, H, data } = result;
// raw rgb | composite over white with alpha | alpha
const out = Buffer.alloc(W * 3 * H * 3);
let nan = 0, sum = 0, sum2 = 0, asum = 0;
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
  const i = (y * W + x) * 4;
  let [r, g, b, a] = data.slice(i, i + 4);
  if (![r, g, b, a].every(Number.isFinite)) { nan++; r = 1; g = 0; b = 1; a = 1; }
  const cl = v => Math.max(0, Math.min(255, Math.round(v * 255)));
  const L = (r + g + b) / 3; sum += L; sum2 += L * L; asum += a;
  const o = (y * W * 3 + x) * 3;
  out.set([cl(r), cl(g), cl(b)], o);
  const ac = Math.max(0, Math.min(1, a));
  out.set([cl(r * ac + 1 - ac), cl(g * ac + 1 - ac), cl(b * ac + 1 - ac)], o + W * 3);
  out.set([cl(a), cl(a), cl(a)], o + W * 6);
}
const n = W * H;
fs.writeFileSync(outPng + '.rgb', out);
const { execFileSync } = await import('child_process');
execFileSync('python3', ['-c', `import sys;from PIL import Image;d=open(sys.argv[1],'rb').read();Image.frombytes('RGB',(${W * 3},${H}),d).save(sys.argv[2])`, outPng + '.rgb', outPng]);
fs.unlinkSync(outPng + '.rgb');
if (process.env.RAW) fs.writeFileSync(process.env.RAW, Buffer.from(new Float32Array(data).buffer));
console.log(JSON.stringify({ compileMs: Math.round(result.compileMs), frameMs: Math.round(result.frameMs), nan, meanL: +(sum / n).toFixed(3), stdL: +Math.sqrt(sum2 / n - (sum / n) ** 2).toFixed(3), meanA: +(asum / n).toFixed(3), verr: result.verr, wall: Date.now() - t0 }));
