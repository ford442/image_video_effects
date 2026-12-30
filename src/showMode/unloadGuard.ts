/**
 * unloadGuard.ts — "Leave site?" on reload or close, only while it is on. The listener is removed
 * the rest of the time: having one at all disables the browser's back/forward cache.
 */
const ask = (event: BeforeUnloadEvent): void => {
  event.preventDefault();
};

export function setUnloadGuard(on: boolean, win: Window = window): void {
  if (on) win.addEventListener('beforeunload', ask);
  else win.removeEventListener('beforeunload', ask);
}
