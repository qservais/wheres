import { expect, test } from '@playwright/test';

// Série du mois « Mauvaises habitudes » (issue 186) : 12 stickers avant le catalogue, les trois évolutions d'abord, rien du lot en réserve.
// L'achat lui-même (débit, prérequis, double appui) est prouvé dans tests/integration/sticker-shop.test.ts.
const MEMBRE = process.env.PASSPORT_COOKIE;

test('invité : la série passe avant les anciens stickers, noms, phrases et prix en clair', async ({ page }) => {
  await page.goto('/fr/boutique/');
  const titres = await page.locator('main h2').allTextContents();
  expect(titres.indexOf('Série du mois')).toBeGreaterThan(-1);
  expect(titres.indexOf('Série du mois')).toBeLessThan(titres.indexOf('Stickers'));
  const serie = page.locator('section[aria-labelledby="serie"] .st');
  await expect(serie).toHaveCount(12);
  await expect(serie.locator('.st-name')).toHaveText(['Solo', 'Doppio', 'Turbo', 'En terrasse', 'Oat Couture', 'Sur mon ardoise', 'Moka rétro', 'Hors service', 'Décaf', 'Ça moud', 'La dernière', 'La chevalière 999']);
  await expect(serie.nth(0)).toContainText('Un seul. Pour commencer.');
  await expect(serie.nth(0).locator('.st-cost')).toHaveText('75 woffees');
  await expect(serie.nth(1)).toContainText('Obtiens d’abord Solo.');
  await expect(serie.nth(2)).toContainText('Obtiens d’abord Doppio.');
  await expect(serie.nth(11).locator('.st-cost')).toHaveText('999 woffees');
  await expect(page.locator('section[aria-labelledby="stickers"] .st')).toHaveCount(15);
  await expect(page.locator('[data-sticker^="premium-"]')).toHaveCount(12);
  for (const reserve of ['Royal Flush', 'Ça va très bien', 'Pain au choc']) await expect(page.getByText(reserve)).toHaveCount(0);
  // Chaque dessin se charge et rien ne déborde.
  for (const img of await serie.locator('> img').all()) { await img.scrollIntoViewIfNeeded(); await expect.poll(() => img.evaluate((i: HTMLImageElement) => i.naturalWidth)).toBeGreaterThan(0); }
  expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
});

test('membre qui a Solo : Solo est acquis, Doppio s’ouvre, Turbo attend Doppio', async ({ page }) => {
  test.skip(!MEMBRE, 'PASSPORT_COOKIE absent : pas de session locale');
  await page.route((u) => /^\/(fr|api)\//.test(u.pathname), async (r) =>
    r.fulfill({ response: await r.fetch({ headers: { ...r.request().headers(), cookie: `__Secure-better-auth.session_token=${MEMBRE}` } }) }));
  await page.goto('/fr/boutique/');
  const carte = (id: string) => page.locator(`[data-sticker="${id}"]`);
  await expect(carte('premium-solo')).toContainText('Dans ta collection');
  await expect(carte('premium-solo').getByRole('button')).toHaveCount(0);
  await expect(carte('premium-doppio')).not.toContainText('Obtiens d’abord');
  await expect(carte('premium-turbo').getByRole('button', { name: 'Échanger' })).toBeDisabled();
  await expect(carte('premium-turbo').locator('.st-why')).toHaveText('Obtiens d’abord Doppio.');
  // L'ancien Moka du membre reste acquis, Moka rétro est une autre pièce.
  await expect(carte('moka')).toContainText('Dans ta collection');
  await expect(carte('premium-moka-retro').locator('.st-cost')).toHaveText('120 woffees');
  await page.unrouteAll({ behavior: 'ignoreErrors' });
});
