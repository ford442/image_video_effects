/**
 * Show mode (docs/SHOW_MODE.md) in a real browser: session snapshots in IndexedDB survive a reload
 * and a renderer crash, restoring brings effects and slider values back, and the page asks before
 * it closes. Snapshot rules (debounce, rotation, which one is offered) are unit-tested.
 *
 * Needs a production build: `npm run build && npm run test:engine2`.
 */
import { expect, test, type Page } from '@playwright/test';
import { startStaticServer, stopStaticServer, waitForBootDefaultShader } from './helpers/rendererHarness';

const PORT = 3471;
const EFFECT = { id: 'color-channel-weave', name: 'Color Channel Weave' };

test.beforeAll(async () => {
  await startStaticServer(PORT, { isolated: process.env.PX_ISOLATED === '1' });
});
test.afterAll(async () => {
  await stopStaticServer();
});

async function boot(page: Page): Promise<void> {
  await page.goto(`http://localhost:${PORT}/?testMode=1&renderQuality=battery`, { waitUntil: 'load' });
  await waitForBootDefaultShader(page);
  await expect(page.getByTestId('show-mode-panel')).toBeAttached({ timeout: 60_000 });
}

const slotShader = (page: Page) => page.evaluate(() => (window as any).__pixelocity__.getSlotState(0)?.shaderId);
const firstSlider = (page: Page) => page.locator('.params-grid input[type="range"]').first();

/** An effect and a slider value that are neither boot state nor the effect's defaults. */
async function change(page: Page): Promise<string> {
  const search = page.getByRole('searchbox', { name: 'Filter controls and effects' });
  await search.fill(EFFECT.name);
  await expect(page.getByRole('option', { name: EFFECT.name, exact: true })).toBeVisible({ timeout: 15_000 });
  await search.press('Enter');
  await search.fill('');
  await expect.poll(() => slotShader(page), { timeout: 60_000 }).toBe(EFFECT.id);
  const slider = firstSlider(page);
  await slider.fill((await slider.getAttribute('max')) ?? '1');
  return slider.inputValue();
}

/** Its session lock is the first thing autosave takes; IndexedDB opens right after. */
async function autosaveLoaded(page: Page): Promise<void> {
  await expect.poll(() => page.evaluate(async () => (await navigator.locks.query()).held?.length ?? 0)).toBeGreaterThan(0);
  await page.waitForTimeout(500);
}

const saved = (page: Page) => expect(page.getByTestId('session-snapshots')).toContainText('1 effect', { timeout: 60_000 });

async function restoreAndCheck(page: Page, value: string): Promise<void> {
  expect(await slotShader(page)).not.toBe(EFFECT.id); // never on its own
  await page.getByRole('button', { name: 'Restore last session' }).click();
  await expect(page.getByTestId('restore-result')).toContainText('Session restored', { timeout: 30_000 });
  await expect.poll(() => slotShader(page), { timeout: 60_000 }).toBe(EFFECT.id);
  await expect(firstSlider(page)).toHaveValue(value);
}

test('a reload offers the session back, with its slider values', async ({ page }) => {
  await boot(page);
  await expect(page.getByTestId('restore-session')).toHaveCount(0);
  const value = await change(page);
  await autosaveLoaded(page); // it may load after the change; the change still counts
  await page.reload({ waitUntil: 'load' }); // before the debounce: pagehide writes it
  await waitForBootDefaultShader(page);
  await expect(page.getByTestId('restore-session')).toContainText('closed without saving', { timeout: 60_000 });
  await restoreAndCheck(page, value);
});

test('a crashed page offers its last snapshot; turning it down is final', async ({ context }) => {
  test.setTimeout(240_000); // four page loads
  const page = await context.newPage();
  await boot(page);
  await change(page);
  await saved(page);

  // Off the canvas tab: a second renderer does not start while the first keeps the software GPU busy.
  await page.getByRole('button', { name: /Live Studio/ }).click();

  // A second tab while the first is still open: nothing to restore.
  const second = await context.newPage();
  await boot(second);
  await saved(second);
  await expect(second.getByTestId('restore-session')).toHaveCount(0);

  const cdp = await context.newCDPSession(page);
  const crashed = page.waitForEvent('crash');
  void cdp.send('Page.crash').catch(() => undefined);
  await crashed;

  await second.reload({ waitUntil: 'load' });
  await expect(second.getByTestId('restore-session')).toContainText('ended unexpectedly', { timeout: 60_000 });
  await second.getByRole('button', { name: 'Not now' }).click();
  await second.reload({ waitUntil: 'load' });
  await saved(second);
  await expect(second.getByTestId('restore-session')).toHaveCount(0);
});

test('show mode shows its pill and asks before the page closes', async ({ page }) => {
  await boot(page);
  await page.getByTestId('show-mode-toggle').check();
  const pill = page.getByTestId('show-mode-pill');
  await expect(pill).toContainText('GPU lost 0×');
  await expect(pill).toContainText(/[\d.]+ ms/, { timeout: 30_000 });

  const asked = new Promise<string>((resolve) => page.once('dialog', (d) => { resolve(d.type()); void d.dismiss(); }));
  await page.close({ runBeforeUnload: true });
  expect(await asked).toBe('beforeunload');

  expect(await page.evaluate(() => (window as any).__pixelocity__.simulateDeviceLoss())).toBe(true);
  await expect(pill).toContainText('GPU lost 1×', { timeout: 60_000 });

  await page.getByTestId('show-mode-toggle').uncheck();
  await expect(pill).toHaveCount(0);
});
