import { execSync } from 'node:child_process';
import type { Plugin } from 'vite';

export interface BuildVersion {
  sha: string;
  tag: string | null;
  dirty: boolean;
  builtAt: string;
}

function git(args: string): string | null {
  try {
    return execSync(`git ${args}`, { stdio: ['ignore', 'pipe', 'ignore'] }).toString().trim() || null;
  } catch {
    return null;
  }
}

/** Commit identity of the build. CI/deploy can override with GIT_SHA / GIT_TAG. */
export function readBuildVersion(): BuildVersion {
  const sha = process.env.GIT_SHA || git('rev-parse HEAD') || 'unknown';
  const tag = process.env.GIT_TAG || git('describe --tags --exact-match HEAD');
  const dirty = !process.env.GIT_SHA && (git('status --porcelain --untracked-files=no') ?? '') !== '';
  return { sha, tag, dirty, builtAt: new Date().toISOString() };
}

/**
 * Emits `build/version.json` and a `<meta name="pixelocity-commit">` tag so the SHA
 * served by production can be compared with the release tag
 * (`node scripts/verify-live-sha.mjs <url> <ref>`).
 */
export function buildVersionPlugin(): Plugin {
  let version: BuildVersion | undefined;
  const get = () => (version ??= readBuildVersion());
  return {
    name: 'pixelocity:build-version',
    apply: 'build',
    transformIndexHtml() {
      return [{ tag: 'meta', attrs: { name: 'pixelocity-commit', content: get().sha }, injectTo: 'head' }];
    },
    generateBundle() {
      this.emitFile({ type: 'asset', fileName: 'version.json', source: `${JSON.stringify(get(), null, 2)}\n` });
    },
  };
}
