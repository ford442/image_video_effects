/**
 * Chunk-load failure recovery: after a redeploy, an open tab's HTML points at hashed
 * chunks that no longer exist. Vite fires `vite:preloadError`; dynamic imports reject
 * with "Failed to fetch dynamically imported module". We show one reload prompt.
 */

const CHUNK_ERROR_RE =
  /Failed to fetch dynamically imported module|Importing a module script failed|error loading dynamically imported module|Unable to preload CSS|Loading chunk [\w-]+ failed/i;

export function isChunkLoadError(error: unknown): boolean {
  if (!error) return false;
  const message = error instanceof Error ? `${error.name} ${error.message}` : String(error);
  return CHUNK_ERROR_RE.test(message);
}

const PROMPT_ID = 'chunk-reload-prompt';

export function showChunkReloadPrompt(doc: Document = document): HTMLElement {
  const existing = doc.getElementById(PROMPT_ID);
  if (existing) return existing;
  const el = doc.createElement('div');
  el.id = PROMPT_ID;
  el.setAttribute('role', 'alert');
  el.style.cssText =
    'position:fixed;left:50%;bottom:24px;transform:translateX(-50%);z-index:10000;' +
    'background:#1b1b22;color:#fff;border:1px solid #00d4ff;border-radius:8px;' +
    'padding:10px 14px;font:14px system-ui,sans-serif;display:flex;gap:12px;align-items:center;';
  const text = doc.createElement('span');
  text.textContent = 'A new version is available. Reload to continue.';
  const btn = doc.createElement('button');
  btn.type = 'button';
  btn.textContent = 'Reload';
  btn.addEventListener('click', () => doc.defaultView?.location.reload());
  el.append(text, btn);
  doc.body.appendChild(el);
  return el;
}

/** Install once at startup. Returns an uninstall function (for tests). */
export function installChunkLoadRecovery(win: Window = window): () => void {
  const onPreload = (event: Event): void => {
    event.preventDefault(); // stop Vite from throwing; we prompt instead
    showChunkReloadPrompt(win.document);
  };
  const onRejection = (event: PromiseRejectionEvent): void => {
    if (isChunkLoadError(event.reason)) showChunkReloadPrompt(win.document);
  };
  win.addEventListener('vite:preloadError', onPreload);
  win.addEventListener('unhandledrejection', onRejection);
  return () => {
    win.removeEventListener('vite:preloadError', onPreload);
    win.removeEventListener('unhandledrejection', onRejection);
  };
}
