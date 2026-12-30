# Show mode: running Pixelocity live

What keeps a set going when something goes wrong: the session is saved as you work, the display
stays awake, and the page asks before it closes.

**Sidebar → Output → Show Mode.** The *Show mode* switch turns on the wake lock, the close guard and
a status pill, and stays on across reloads. Session autosave always runs, switch or not.

## Session autosave and restore

- Every change to what a project file stores (slots, slider values, layers, modulation routes, tempo,
  stage outputs, MIDI / key mappings, a recorded set) is written to IndexedDB (`pixelocity-session`)
  about 2 s after changes pause, at the latest every 8 s while they keep coming, and when the page is
  hidden or closed or the GPU device is lost. The format is the project file (`src/services/project/`).
- Three snapshots are kept. The running session updates its own; every five minutes it starts a new
  one, so an effect that takes the page down is not the only thing left.
- On the next start, a banner offers the last session. Nothing is restored without a click. There is no
  offer when the last session was only opened and not changed, when its state was exported to a project
  file, when it was already restored or turned down, or while it is still open in another tab.
- A restored snapshot has 15 s to prove itself. If the page crashes in that time, the next start says so
  and offers the one before. All three are listed in the Show Mode panel and can be restored from there.
- Each snapshot goes through the project validator; one that fails is deleted.

What a snapshot does not have:

- **Local files.** An image or video opened from disk has to be opened again.
- **A set recording in progress.** It is in the snapshot once the recording is stopped.
- **Stage windows.** Their calibration comes back; the windows need a click (📽 Stage → *Reopen outputs*).
- **Live Studio.** Nothing is saved while that tab is showing.

A lost GPU device does not need any of this: the renderer rebuilds itself from the app's live state.

## Keeping the display awake

*Keep display awake* uses the Screen Wake Lock API while the canvas renders:

| Setting | Holds the lock |
|---|---|
| While on stage or full screen (default) | a stage window is open, or the canvas is full screen (browser full screen, or controls hidden) |
| Always | whenever the canvas renders |
| Never | never, unless show mode is on |

Each stage window also takes its own lock. The browser drops the lock while a page is hidden; it is
taken again when the page is back, and retried every 10 s if the browser refuses (battery saver). The
API needs HTTPS or localhost. Set the system's own sleep timer too for an unattended installation.

## The close guard

The browser asks before a reload or close while a clip or a set is recording, an export is running, a
stage output is open, or show mode is on. Browsers only ask once the page has been clicked.

## The status pill

`Display awake` · frame time · `GPU lost n×` since the page loaded · last autosave. Orange needs a look;
hover *Autosave failed* for the reason.

## Limits: the network

**There is no offline support yet.** A page that is already open keeps running without a network, but an
effect that has not been used in it cannot load, and a reload needs the server. Before a show, load every
effect of the set once and do not reload. Images and videos on other hosts always need the network.

## Code

| Part | Where |
|---|---|
| Autosave, snapshots, restore choice | `src/services/session/` |
| Wake lock, close guard, settings | `src/showMode/` |
| Runtime (lazy chunk `show-mode`), banner, pill | `src/components/showMode/` |
| Panel (lazy chunk `show-mode-panel`) | `src/components/controls/panels/ShowModePanel.tsx` |
| Browser test | `tests/show-mode.swiftshader.spec.ts` |
