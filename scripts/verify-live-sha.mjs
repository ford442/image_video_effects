#!/usr/bin/env node
// Usage: node scripts/verify-live-sha.mjs <app-url> [git-ref=HEAD]
// Fetches <app-url>/version.json and fails unless its sha equals `git rev-parse <ref>^{commit}`.
import { execSync } from 'node:child_process';

const [url, ref = 'HEAD'] = process.argv.slice(2);
if (!url) {
  console.error('usage: verify-live-sha.mjs <app-url> [git-ref]');
  process.exit(2);
}
const expected = execSync(`git rev-parse ${JSON.stringify(`${ref}^{commit}`)}`).toString().trim();
const res = await fetch(new URL('version.json', url.endsWith('/') ? url : `${url}/`), { cache: 'no-store' });
if (!res.ok) {
  console.error(`version.json: HTTP ${res.status}`);
  process.exit(1);
}
const live = await res.json();
console.log(JSON.stringify({ url, ref, expected, live }, null, 2));
if (live.sha !== expected) {
  console.error(`MISMATCH: live ${live.sha} != ${ref} ${expected}`);
  process.exit(1);
}
console.log('OK: live SHA matches');
