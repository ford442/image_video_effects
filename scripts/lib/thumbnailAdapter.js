/**
 * Software-adapter detection for the GPU capture pass. A "GPU pass" that quietly ran on SwiftShader
 * would stamp `capture_host: gpu` on software frames and replace good PNGs with them, so the pass
 * refuses to start unless the adapter is hardware.
 *
 * `info` is whatever the page could read: the renderer's adapter summary
 * ("Adapter attempt=<rung> | adapter: <vendor | architecture | device | description> type=<kind> | limits: …",
 * src/renderer/webgpuBootProbe.ts), or a GPUAdapterInfo-shaped object ({ vendor, architecture, device,
 * description, isFallbackAdapter }), or a list of those. Of a renderer summary only the identity, the
 * type and the attempt rung are read: the rest (limits, features) must not match a pattern by accident.
 */

/** [pattern, name] — name is what the error says it matched. */
const SOFTWARE_ADAPTERS = [
  [/swift\s*shader/i, 'SwiftShader'],
  [/llvmpipe/i, 'llvmpipe'],
  [/lavapipe/i, 'Lavapipe'],
  [/softpipe/i, 'softpipe'],
  [/\bwarp\b/i, 'WARP'],
  [/microsoft basic render/i, 'Microsoft Basic Render Driver'],
  [/\bsoftware\b/i, 'a software rasteriser'],
  [/\bcpu\b/i, 'a CPU device'],
  // The boot probe's last-but-one rung asks for the fallback adapter: reaching it means no hardware one.
  [/forceFallback/i, 'a forced fallback adapter'],
  // formatAdapterIdentity: "… fallback=yes" is GPUAdapterInfo.isFallbackAdapter.
  [/\bfallback=yes\b/i, 'a fallback adapter'],
];

const SUMMARY_RE = /^Adapter attempt=(\S+) \| adapter: (.*?) type=(\w+)(?: \||$)/;

const UNREPORTED_IDENTITY = /vendor=\? arch=\? device=\? desc=\?/;

/** "Adapter attempt=… | adapter: … type=… | limits: …" → "<identity> [type=…, attempt=…]"; anything else unchanged. */
function compactSummary(text) {
  const m = SUMMARY_RE.exec(text);
  return m ? `${m[2].trim()} [type=${m[3]}, attempt=${m[1]}]` : text;
}

class SoftwareAdapterError extends Error {
  constructor(adapter, matched) {
    super(
      `software adapter "${adapter}" (${matched}): a GPU capture pass needs a hardware GPU. ` +
      'Run it on the workstation (docs/THUMBNAIL_PIPELINE.md, "GPU capture pass"); ' +
      'pass --allow-software-adapter only to test the pipeline itself.',
    );
    this.name = 'SoftwareAdapterError';
    this.code = 'software_adapter';
    this.adapter = adapter;
    this.matched = matched;
  }
}

/** One printable line for any accepted `info` shape. */
function describeAdapter(info) {
  if (info == null) return '';
  if (typeof info === 'string') return compactSummary(info.trim());
  if (Array.isArray(info)) return info.map(describeAdapter).filter(Boolean).join(' | ');
  const parts = [info.vendor, info.architecture, info.device, info.description].filter(p => typeof p === 'string' && p.trim());
  if (info.isFallbackAdapter) parts.push('fallback adapter');
  return parts.join(' | ');
}

/** `{ software, matched, adapter }`. An adapter that reports nothing is not provably hardware: software = true. */
function classifyAdapter(info) {
  const adapter = describeAdapter(info);
  if (info && typeof info === 'object' && !Array.isArray(info) && info.isFallbackAdapter) {
    return { software: true, matched: 'a fallback adapter', adapter };
  }
  if (!adapter || UNREPORTED_IDENTITY.test(adapter)) return { software: true, matched: 'no adapter information reported', adapter: 'unreported' };
  for (const [re, name] of SOFTWARE_ADAPTERS) if (re.test(adapter)) return { software: true, matched: name, adapter };
  return { software: false, matched: null, adapter };
}

const isSoftwareAdapter = info => classifyAdapter(info).software;

/**
 * Short adapter name for manifests and failure notes: "NVIDIA GeForce RTX 4090 (nvidia ada)" from a
 * renderer summary, the joined fields otherwise, "none" when nothing was reported.
 */
function adapterLabel(info) {
  const text = describeAdapter(info);
  if (!text) return 'none';
  const field = name => {
    const m = new RegExp(`${name}=(.*?)(?= (?:vendor|arch|device|desc|fallback|type|attempt)=|\\]|$)`).exec(text);
    return m && m[1].trim() !== '?' ? m[1].trim() : '';
  };
  const desc = field('desc') || field('device');
  if (!desc && !/vendor=/.test(text)) return text;
  const maker = [field('vendor'), field('arch')].filter(Boolean).join(' ');
  return [desc || maker || 'unreported', desc && maker ? `(${maker})` : ''].filter(Boolean).join(' ');
}

/** Returns the adapter line, or throws SoftwareAdapterError. */
function assertHardwareAdapter(info) {
  const { software, matched, adapter } = classifyAdapter(info);
  if (software) throw new SoftwareAdapterError(adapter, matched);
  return adapter;
}

module.exports = { SOFTWARE_ADAPTERS, SoftwareAdapterError, compactSummary, describeAdapter, adapterLabel, classifyAdapter, isSoftwareAdapter, assertHardwareAdapter };
