/**
 * audioOutWgsl.ts — static checks for shaders that make sound (@group(2), audio_main).
 *
 * Import-free and erasable-syntax only: scripts/verify-device-policy-sync.js loads this file
 * directly in Node, so the CI gate and the renderer apply the same rules. The contract
 * (src/contracts/bind_group2.json) is passed in.
 *
 * All functions take WGSL with its #includes expanded.
 */

export interface AudioOutContract {
  entryPoint: string;
  bindings: readonly { binding: number; name: string; wgsl: string; fields?: readonly string[] }[];
  dispatch: { parallelWorkgroupSize: readonly number[]; serialWorkgroupSize: readonly number[] };
}

/** WGSL without comments. Block comments nest; every newline stays, so line numbers do too. */
export function stripComments(wgsl: string): string {
  let out = '';
  let depth = 0;
  for (let i = 0; i < wgsl.length; i++) {
    const pair = wgsl.slice(i, i + 2);
    if (pair === '/*') {
      depth++;
      i++;
    } else if (depth > 0) {
      if (pair === '*/') {
        i++;
        if (--depth === 0) out += ' ';
      } else if (wgsl[i] === '\n') out += '\n';
    } else if (pair === '//') {
      const end = wgsl.indexOf('\n', i);
      if (end < 0) break;
      i = end - 1;
    } else out += wgsl[i];
  }
  return out;
}

const squash = (s: string) => s.replace(/\s+/g, '').replace(/,>/g, '>');

/** True when the WGSL declares any @group(2) binding. Including _audio_out.wgsl is enough. */
export function declaresAudioOut(wgsl: string): boolean {
  const group2 = /@group\(\s*2\s*\)/;
  return group2.test(wgsl) && group2.test(stripComments(wgsl));
}

/** `entry`'s workgroup size as three numbers, NaN for one that is not a literal; null without any. */
function workgroupSize(src: string, entry: string): number[] | null {
  const args = src.match(
    new RegExp(`@workgroup_size\\(([^)]*)\\)\\s*(?:@compute\\s*)?fn\\s+${entry}\\b`),
  )?.[1];
  if (args === undefined) return null;
  const size = squash(args).split(',').filter(Boolean).map((n) => Number(n.replace(/[iu]$/, '')));
  return [size[0] ?? NaN, size[1] ?? 1, size[2] ?? 1];
}

/** Samples per workgroup of a valid sound shader: 1 when one invocation loops over the block. */
export function audioWorkgroupSizeX(wgsl: string, contract: AudioOutContract): number {
  return workgroupSize(stripComments(wgsl), contract.entryPoint)?.[0] ?? NaN;
}

/** Bodies of every function in comment-free WGSL, by name. */
function functionBodies(src: string): Map<string, string> {
  const out = new Map<string, string>();
  for (const m of src.matchAll(/\bfn\s+([A-Za-z_]\w*)\s*\(/g)) {
    const open = src.indexOf('{', m.index);
    if (open < 0) continue;
    let depth = 0;
    let end = open;
    for (; end < src.length; end++) {
      if (src[end] === '{') depth++;
      else if (src[end] === '}' && --depth === 0) break;
    }
    out.set(m[1] ?? '', src.slice(open, end + 1));
  }
  return out;
}

/** The bodies of `entry` and of every function it can call, joined. */
function reachableCode(bodies: Map<string, string>, entry: string): string {
  const seen = new Set<string>();
  const queue = [entry];
  let code = '';
  for (let name = queue.pop(); name !== undefined; name = queue.pop()) {
    const body = bodies.get(name);
    if (body === undefined || seen.has(name)) continue;
    seen.add(name);
    code += body;
    for (const call of body.matchAll(/\b([A-Za-z_]\w*)\s*\(/g)) queue.push(call[1] ?? '');
  }
  return code;
}

/** A member called `name` (`voice.audioOut`) does not count. */
const uses = (code: string, name: string) => new RegExp(`(?<![.\\w])${name}\\b`).test(code);

/** The code assigns to the buffer `name`, or takes a pointer to it other than for arrayLength. */
function writes(code: string, name: string): boolean {
  if (new RegExp(`(?<!&)(?<!\\barrayLength\\s*\\(\\s*)&\\s*${name}\\b`).test(code)) return true;
  const target = new RegExp(`^\\s*${name}\\b.*(?:=|\\+\\+|--)`, 's');
  return code.split(/[;{}]/).some((statement) =>
    // Comparisons inside an index are not assignments.
    target.test(statement.replace(/<<=|>>=/g, '=').replace(/[=!<>]=/g, ' ')));
}

/** Everything wrong with a sound shader's WGSL; empty when it follows the contract. */
export function validateAudioOutWgsl(wgsl: string, contract: AudioOutContract): string[] {
  const src = stripComments(wgsl);
  const errors: string[] = [];
  const { entryPoint } = contract;

  const seen = new Set<number>();
  for (const m of src.matchAll(/@group\(\s*2\s*\)\s*@binding\(\s*(\d+)\s*\)\s*([^;]*);/g)) {
    const spec = contract.bindings.find((b) => b.binding === Number(m[1]));
    if (!spec) errors.push(`@group(2) @binding(${m[1]}) is outside the audio-output contract`);
    else if (squash(m[2] ?? '') !== squash(spec.wgsl)) {
      errors.push(`@group(2) @binding(${m[1]}) must be \`${spec.wgsl}\``);
    }
    seen.add(Number(m[1]));
  }
  if (/@binding\(\s*\d+\s*\)\s*@group\(\s*2\s*\)/.test(src)) {
    errors.push('@group(2) declarations must be written as `@group(2) @binding(N)`');
  }

  const params = contract.bindings.find((b) => b.fields);
  if (params?.fields && seen.has(params.binding)) {
    const body = src.match(/\bstruct\s+AudioParams\s*\{([^}]*)\}/)?.[1];
    const want = params.fields.map((f) => `${f}:u32`).join(',');
    if (body === undefined || squash(body).replace(/,$/, '') !== want) {
      errors.push(`struct AudioParams must be { ${params.fields.map((f) => `${f}: u32`).join(', ')} }`);
    }
  }

  const bodies = functionBodies(src);
  if (!bodies.has(entryPoint)) {
    errors.push(`declares @group(2) but has no \`fn ${entryPoint}\``);
  } else {
    const size = workgroupSize(src, entryPoint)?.join(',');
    const allowed = [contract.dispatch.parallelWorkgroupSize, contract.dispatch.serialWorkgroupSize];
    if (!allowed.some((a) => a.join(',') === size)) {
      errors.push(`${entryPoint} must be @compute @workgroup_size(${allowed.map((a) => a.join(', ')).join(') or (')})`);
    }
    const audio = reachableCode(bodies, entryPoint);
    if (!writes(audio, 'audioOut')) errors.push(`${entryPoint} never writes audioOut`);
    if (/\btextureStore\s*\(/.test(audio)) errors.push(`${entryPoint} must not textureStore: main owns the picture`);
    if (writes(audio, 'extraBuffer')) {
      errors.push(`${entryPoint} must not write extraBuffer: keep state in audioState`);
    }
    if (uses(audio, 'simHash')) errors.push(`${entryPoint} cannot use simHash (only the base sim ring is bound)`);
  }

  if (!bodies.has('main')) errors.push('a sound shader still needs a visual `fn main`');
  const visual = reachableCode(bodies, 'main');
  for (const b of contract.bindings) {
    if (uses(visual, b.name)) errors.push(`main must not use ${b.name}: @group(2) is bound for ${entryPoint} only`);
  }
  return errors;
}
