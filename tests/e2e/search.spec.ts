import { test, expect, type Page } from '@playwright/test';

// Kit V8 §3 : champ unique en combobox, suggestions réelles sans accents, effacement, aucun recadrage de carte.
const visible = (page: Page) => page.locator('[data-results] > li:not([hidden])');
const box = (page: Page, id = 'ex-q') => page.locator(`#${id}`);
const opts = (page: Page, id = 'ex-q') => page.locator(`#${id}-list [role="option"]`);

test('combobox : focus ouvre villes et quartiers, flèches, Entrée, Échap', async ({ page }) => {
  await page.goto('/fr/explore/');
  const q = box(page);
  await expect(q).toHaveAttribute('role', 'combobox');
  await expect(q).toHaveAttribute('aria-controls', 'ex-q-list');
  await expect(q).toHaveAttribute('autocapitalize', 'none');
  await expect(q).toHaveAttribute('spellcheck', 'false');
  await q.focus();
  await expect(q).toHaveAttribute('aria-expanded', 'true');
  await expect(opts(page).first()).toContainText('Liège');
  await expect(opts(page).filter({ hasText: 'Quartier ·' }).first()).toBeVisible();
  await page.keyboard.press('ArrowDown');
  await expect(q).toHaveAttribute('aria-activedescendant', 'ex-q-list-0');
  await expect(opts(page).first()).toHaveAttribute('aria-selected', 'true');
  await page.keyboard.press('ArrowUp');
  await expect(q).toHaveAttribute('aria-activedescendant', /ex-q-list-\d+/);
  await page.keyboard.press('Escape');
  await expect(q).toHaveAttribute('aria-expanded', 'false');
  await expect(page.locator('#ex-q-list')).toBeHidden();

  // Un quartier choisi au clavier filtre la liste et ferme la liste.
  await q.fill('outremeuse');
  await expect(opts(page).first()).toContainText('Outremeuse');
  await page.keyboard.press('ArrowDown');
  await page.keyboard.press('Enter');
  await expect(q).toHaveValue('Outremeuse');
  await expect(page).toHaveURL(/q=Outremeuse/);
  await expect(page.locator('#ex-q-list')).toBeHidden();
  const n = await visible(page).count();
  expect(n).toBeGreaterThan(0);
  expect(n).toBeLessThan(35);
});

test('accents ignorés, choisir un café ouvre sa fiche', async ({ page }) => {
  await page.goto('/fr/explore/');
  await box(page).fill('BALIO');
  const o = opts(page).filter({ hasText: 'Baliô' });
  await expect(o).toHaveCount(1);
  await o.click();
  await expect(page).toHaveURL(/\/fr\/belgique\/liege\/balio-cafe\/$/);
});

test('clic extérieur ferme la liste', async ({ page }) => {
  await page.goto('/fr/explore/');
  await box(page).focus();
  await expect(page.locator('#ex-q-list')).toBeVisible();
  await page.locator('h1').click();
  await expect(page.locator('#ex-q-list')).toBeHidden();
});

test('aucun résultat puis effacement par la croix', async ({ page }) => {
  await page.goto('/fr/explore/');
  const q = box(page);
  await q.fill('zzzz-introuvable');
  await expect(page.locator('#ex-q-list')).toBeHidden();
  await expect(page.locator('[data-empty]')).toBeVisible();
  await expect(visible(page)).toHaveCount(0);
  const clear = page.getByRole('button', { name: 'Effacer la recherche' });
  await clear.click();
  await expect(q).toHaveValue('');
  await expect(clear).toBeHidden();
  await expect(visible(page)).toHaveCount(35);
  await expect(page).not.toHaveURL(/q=/);
});

test('« Effacer les filtres » de l’état vide vide aussi la recherche', async ({ page }) => {
  await page.goto('/fr/explore/?q=zzzz');
  await expect(page.locator('[data-empty]')).toBeVisible();
  await page.locator('[data-empty] [data-clear-all]').click();
  await expect(box(page)).toHaveValue('');
  await expect(visible(page)).toHaveCount(35);
});

test('carte : la recherche ne recadre pas et ferme le clavier', async ({ page }) => {
  await page.goto('/fr/carte/');
  await expect(page.locator('[data-carte][data-ready="true"]')).toBeAttached({ timeout: 20_000 });
  const view = () => page.evaluate(() => { const m = (window as unknown as { __carte: import('maplibre-gl').Map }).__carte; const c = m.getCenter(); return { lng: c.lng, lat: c.lat, z: m.getZoom() }; });
  await page.evaluate(() => (window as unknown as { __carte: import('maplibre-gl').Map }).__carte.jumpTo({ center: [5.6, 50.62], zoom: 14 }));
  const a = await view();
  const q = box(page, 'carte-q');
  await expect(q).toBeVisible(); // aussi sur mobile
  await q.fill('cathedrale');
  await expect(opts(page, 'carte-q').first()).toBeVisible();
  await q.press('Enter');
  await expect(q).not.toBeFocused();
  await expect(page).toHaveURL(/q=cathedrale/);
  await expect(page.locator('[data-ribbon] > li:not([hidden])')).not.toHaveCount(38);
  const b = await view();
  expect(Math.abs(a.z - b.z)).toBeLessThan(0.01);
  expect(Math.abs(a.lng - b.lng) + Math.abs(a.lat - b.lat)).toBeLessThan(0.0001);
});

test('géolocalisation refusée : message, aucun tri, aucun recadrage', async ({ browser }) => {
  const ctx = await browser.newContext({ permissions: [] });
  await ctx.addInitScript(() => {
    Object.defineProperty(navigator, 'geolocation', { value: { getCurrentPosition: (_: unknown, err: (e: { code: number }) => void) => err({ code: 1 }) } });
  });
  const page = await ctx.newPage();
  await page.goto('/fr/explore/');
  await page.locator('[data-near]').click();
  await expect(page.locator('[data-near-hint]')).toBeVisible();
  await expect(page.locator('[data-near-msg]')).not.toBeEmpty();
  await expect(page.locator('[data-sort-label]')).toHaveText('Trié par nom, de A à Z');

  await page.goto('/fr/carte/');
  await expect(page.locator('[data-carte][data-ready="true"]')).toBeAttached({ timeout: 20_000 });
  const z = () => page.evaluate(() => (window as unknown as { __carte: import('maplibre-gl').Map }).__carte.getZoom());
  const before = await z();
  await page.locator('[data-near]').click();
  await expect(page.locator('[data-hint]')).not.toBeEmpty();
  expect(Math.abs((await z()) - before)).toBeLessThan(0.01);
  await ctx.close();
});
