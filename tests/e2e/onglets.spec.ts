import { expect, test, type Page } from '@playwright/test';

// Barre du bas dans WebKit (Safari, app iPhone) : le contenu de l'onglet s'affiche au toucher, avant que la vraie page n'arrive (src/scripts/tab-ahead.ts).
test.use({ viewport: { width: 390, height: 844 } });

const tab = (p: Page, name: string) => p.locator('[data-tabbar] .tab', { hasText: name });
const ahead = (p: Page) => p.evaluate(() => 'ahead' in document.documentElement.dataset);
/** La vraie page met `ms` à arriver ; les copies préparées, elles, passent tout de suite. */
const slowPages = (p: Page, ms: number) => p.route(/\/fr\/(explore|carte|passport|profil)\/$/, async (r) => {
  if (r.request().isNavigationRequest()) await new Promise((ok) => setTimeout(ok, ms));
  await r.continue().catch(() => {}); // page déjà partie
});
/** Les trois autres onglets ont été lus. */
const prepared = async (p: Page, go: () => Promise<unknown>) => {
  const seen = new Set<string>();
  const all = p.waitForResponse((r) => { if (r.request().headers()['x-wc-ahead']) seen.add(r.url()); return seen.size >= 3; }, { timeout: 45_000 });
  await go(); await all; await p.waitForTimeout(700); // lecture de la dernière et de ses styles
};

test('au toucher, le contenu de l’onglet est là avant sa page ; elle prend ensuite sa place', async ({ page }) => {
  await prepared(page, () => page.goto('/fr/explore/'));
  await slowPages(page, 2500);
  await tab(page, 'Moi').click({ noWaitAfter: true });
  await expect(page.locator('main')).toContainText(/profil|passeport/i, { timeout: 1000 });
  expect(await ahead(page)).toBe(true);
  await expect(page).toHaveURL(/\/fr\/explore\/$/); // la vraie page n'est pas encore arrivée
  await expect(page.locator('main')).toHaveCount(1);
  await page.waitForURL('**/fr/profil/');
  expect(await ahead(page)).toBe(false);
  await expect(page.locator('main')).toHaveCount(1);
  await page.goBack();
  await expect(page.getByRole('heading', { level: 1 })).toHaveText('Explorer');
  expect(await ahead(page)).toBe(false);
});

test('après une action (cookie wc_rev changé), la copie périmée n’est pas montrée', async ({ page }) => {
  await prepared(page, () => page.goto('/fr/explore/'));
  await page.evaluate(() => { document.cookie = 'wc_rev=nouveau; path=/'; });
  await slowPages(page, 1200);
  await tab(page, 'Moi').click({ noWaitAfter: true });
  await page.waitForTimeout(500);
  expect(await ahead(page)).toBe(false);
  await page.waitForURL('**/fr/profil/');
});

test('carte rouverte : sa dernière image est là tout de suite, puis la vraie carte la remplace', async ({ page }) => {
  await page.goto('/fr/carte/');
  await expect(page.locator('[data-carte][data-ready="true"]')).toBeAttached({ timeout: 30_000 });
  await expect.poll(() => page.evaluate(() => !!sessionStorage.getItem('wc:carte-image')), { timeout: 20_000 }).toBe(true);
  await page.goto('/fr/explore/');
  await page.goto('/fr/carte/', { waitUntil: 'commit' });
  await expect(page.locator('[data-map][data-image]')).toBeAttached();
  await expect(page.locator('[data-map][data-image]')).toHaveCount(0, { timeout: 30_000 });
  await expect(page.locator('.maplibregl-canvas')).toHaveCSS('opacity', '1');
});
