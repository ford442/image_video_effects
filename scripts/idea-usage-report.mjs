#!/usr/bin/env node
/**
 * idea-usage-report.mjs: how often each upgrade formula already appears in the catalog.
 *
 * Reads the `Ideas:` header block of every public/shaders/*.wgsl and counts the files that
 * name each formula of docs/SHADER_UPGRADE_BATCH.md section 12.2 / 12.9. Run it before
 * choosing ideas for a batch: a formula that is already on dozens of files is a house style,
 * not an idea, and section 12.8 asks for something else.
 *
 *   node scripts/idea-usage-report.mjs                 # table, most used first
 *   node scripts/idea-usage-report.mjs --json          # machine readable
 *   node scripts/idea-usage-report.mjs --category generative
 *   node scripts/idea-usage-report.mjs --files cauchy  # list the files that use one formula
 *
 * Matching is by keyword in the header comment, so it is a floor, not an exact count.
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const SHADER_DIR = path.join(ROOT, 'public/shaders');
/** Files at or above this count are "saturated" (section 12.8). */
const SATURATED = 30;

/** [key, family, regex]: the regex runs on the lower-cased Ideas block. */
const FORMULAE = [
  // 12.2 A photographic
  ['wallis', 'A', /wallis|local contrast normali/],
  ['guided-filter', 'A', /guided.filter|guided base/],
  ['structure-tensor', 'A', /structure.tensor/],
  ['anti-halo', 'A', /anti.halo/],
  ['density-grain', 'A', /density.weighted grain|selwyn/],
  ['halation', 'A', /halation/],
  ['h&d-curve', 'A', /h&d|characteristic curve/],
  ['cos4-vignette', 'A', /cos.?4|cos⁴/],
  ['shot-noise', 'A', /shot noise/],
  ['cfa-zipper', 'A', /cfa|bayer zipper/],
  // B glitch
  ['schmitt-lock', 'B', /schmitt|latch/],
  ['sync-pulse', 'B', /sync.pulse|v.hold|vertical roll/],
  ['chroma-delay', 'B', /chroma delay/],
  ['brown-conrady', 'B', /brown.conrady/],
  ['block-dct', 'B', /dct/],
  ['macroblock-carry', 'B', /macroblock/],
  ['dropout', 'B', /dropout/],
  ['interlace', 'B', /interlace/],
  // C brush
  ['stroke-tangent', 'C', /stroke tangent|bristle/],
  ['speed-thinning', 'C', /speed.thinning/],
  ['dwell', 'C', /dwell/],
  ['wet-edge', 'C', /wet.edge/],
  ['drying', 'C', /drying/],
  ['smudge', 'C', /semi.lagrangian|smudge/],
  ['granulation', 'C', /granulation/],
  // D liquid
  ['vorticity', 'D', /vorticity/],
  ['maccormack', 'D', /maccormack/],
  ['lap9', 'D', /9.point/],
  ['damped-wave', 'D', /damped wave/],
  ['dispersion-water', 'D', /deep.water|wave dispersion/],
  ['surface-tension', 'D', /surface tension/],
  ['buoyancy', 'D', /buoyan|boussinesq/],
  ['shallow-water', 'D', /shallow.water/],
  // E generative
  ['orbit-trap', 'E', /orbit.?trap/],
  ['smooth-iteration', 'E', /smooth iter/],
  ['fold-count', 'E', /fold.count/],
  ['over-relaxed', 'E', /over.relax/],
  ['step-ao', 'E', /step.count|ambient occlusion|\bao\b/],
  ['sdf-curvature', 'E', /curvature/],
  ['domain-twist', 'E', /twist/],
  ['golden-angle', 'E', /golden.angle|phyllotaxis/],
  // F optical
  ['fresnel', 'F', /fresnel/],
  ['henyey-greenstein', 'F', /henyey/],
  ['beer-lambert', 'F', /beer.{0,3}lambert/],
  ['cauchy', 'F', /cauchy/],
  ['thin-film', 'F', /thin.?film/],
  ['airy', 'F', /airy/],
  ['flare-ghosts', 'F', /ghost/],
  ['snell', 'F', /snell/],
  ['inverse-square', 'F', /inverse.square/],
  ['energy-bloom', 'F', /energy.conserv/],
  ['rayleigh', 'F', /rayleigh/],
  ['blackbody', 'F', /blackbody/],
  // 12.9 second wave: G pattern, H stylize, I feedback, J agents, K audio, L tiling, M emissive
  ['voronoi-border', 'G', /border distance|voronoi edge distance/],
  ['noise-derivative', 'G', /analytic derivative|erosion fbm|eroded fbm/],
  ['gabor-phasor', 'G', /gabor|phasor/],
  ['fractal-de', 'G', /distance estimat/],
  ['log-polar', 'G', /log.polar|droste/],
  ['flow-noise', 'G', /flow noise/],
  ['soft-shadow', 'G', /penumbra|soft shadow/],
  ['kuwahara', 'H', /kuwahara/],
  ['xdog', 'H', /xdog|difference of gaussians/],
  ['lic', 'H', /line integral convolution|flow.aligned smooth/],
  ['halftone-screens', 'H', /screen angle|rosette|dot gain/],
  ['ordered-dither', 'H', /bayer matrix|ordered dither|interleaved gradient/],
  ['kubelka-munk', 'H', /kubelka/],
  ['oklab', 'H', /oklab|oklch/],
  ['history-clamp', 'I', /neighbou?rhood clamp|history clamp/],
  ['motion-mask', 'I', /motion mask|moving variance/],
  ['optical-flow', 'I', /optical flow|lucas/],
  ['loop-unsharp', 'I', /unsharp in the loop|feedback sharpen/],
  ['density-sensing', 'J', /sensor angle|sensor distance|density.scaled sens/],
  ['kuramoto', 'J', /kuramoto/],
  ['lenia', 'J', /lenia/],
  ['feed-kill-map', 'J', /feed.kill|pearson/],
  ['anisotropic-diffusion', 'J', /anisotropic diffusion|diffusion tensor/],
  ['bounded-offset-drive', 'K', /bounded offset|bounded.offset/],
  ['log-frequency', 'K', /log.frequency|octave band/],
  ['band-whitening', 'K', /whiten/],
  ['spectral-centroid', 'K', /centroid/],
  ['history-envelope', 'K', /envelope in history|envelope follower|attack.release/],
  ['wallpaper-group', 'L', /wallpaper|p6m|p4m|p3m1/],
  ['hyperbolic', 'L', /hyperbolic|poincar/],
  ['quasicrystal', 'L', /quasicrystal|penrose/],
  ['michel-levy', 'L', /michel|retardation/],
  ['weave-parity', 'L', /over.under/],
  ['emission-lines', 'M', /emission line|557\.7|630\.0/],
  ['dielectric-breakdown', 'M', /dielectric breakdown|\bdbm\b/],
  ['grating', 'M', /grating equation|diffraction grating/],
  // The overlay motifs section 4 warns about, counted so drift is visible.
  ['(overlay) spring', '!', /spring/],
  ['(overlay) ripple-front', '!', /ripple|shockwave/],
  ['(overlay) cosine-palette', '!', /cosine palette|iq palette/],
];

function parseArgs(argv) {
  const out = { json: false, category: null, files: null };
  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (a === '--json') out.json = true;
    else if (a === '--category') out.category = argv[++i] ?? null;
    else if (a === '--files') out.files = argv[++i] ?? null;
  }
  return out;
}

/** The `Ideas:` line plus its comment continuation lines, lower-cased. */
function ideasBlock(source) {
  const lines = source.split('\n');
  const start = lines.findIndex((l) => /^\/\/\s+Ideas:/.test(l));
  if (start < 0) return null;
  const block = [];
  for (let i = start; i < lines.length && i < start + 12; i += 1) {
    const line = lines[i] ?? '';
    if (!line.startsWith('//')) break;
    if (i > start && /^\/\/\s+(A packing|Upgraded|Features|Category|Complexity):|^\/\/\s*═/.test(line)) break;
    block.push(line);
  }
  return block.join(' ').toLowerCase();
}

const args = parseArgs(process.argv.slice(2));
const files = fs.readdirSync(SHADER_DIR).filter((f) => f.endsWith('.wgsl') && !f.startsWith('_')).sort();
const counts = new Map(FORMULAE.map(([key]) => [key, []]));
let scanned = 0;
let withIdeas = 0;
let secondPass = 0;

for (const file of files) {
  const source = fs.readFileSync(path.join(SHADER_DIR, file), 'utf8');
  if (args.category) {
    const cat = /^\/\/\s+Category:\s*(\S+)/m.exec(source)?.[1];
    if (cat !== args.category) continue;
  }
  scanned += 1;
  if (/^\/\/\s+Upgraded:.*,/m.test(source)) secondPass += 1;
  const block = ideasBlock(source);
  if (block === null) continue;
  withIdeas += 1;
  for (const [key, , re] of FORMULAE) {
    if (re.test(block)) counts.get(key)?.push(file.replace(/\.wgsl$/, ''));
  }
}

if (args.files) {
  const hit = FORMULAE.find(([key]) => key.includes(args.files));
  if (!hit) {
    console.error(`no formula key contains "${args.files}"`);
    process.exit(1);
  }
  console.log((counts.get(hit[0]) ?? []).join('\n'));
  process.exit(0);
}

const rows = FORMULAE.map(([key, family]) => ({ key, family, files: counts.get(key)?.length ?? 0 }))
  .sort((a, b) => b.files - a.files || a.key.localeCompare(b.key));

if (args.json) {
  console.log(JSON.stringify({ scanned, withIdeas, secondPass, saturatedAt: SATURATED, rows }, null, 2));
} else {
  console.log(`${scanned} shaders${args.category ? ` in ${args.category}` : ''}; ${withIdeas} with an Ideas: line; ${secondPass} upgraded more than once`);
  console.log(`saturated = named on ${SATURATED}+ files (docs/SHADER_UPGRADE_BATCH.md section 12.8)\n`);
  console.log('files  family  formula');
  for (const r of rows) {
    const flag = r.files >= SATURATED ? '  SATURATED' : r.files === 0 ? '  unused' : '';
    console.log(`${String(r.files).padStart(5)}  ${r.family.padEnd(6)}  ${r.key}${flag}`);
  }
}
