import { test, expect, type Page } from '@playwright/test';

// Passeport V3 : trois entrées (Carnet, Journal, Collection) en ancres de la même page ; les anciennes ancres
// (intercalaires V2) ouvrent la bonne entrée. Session locale @example.test dans PASSPORT_COOKIE.
const cookie = process.env.PASSPORT_COOKIE;
test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale pour le passeport');

test.beforeEach(async ({ context, baseURL }) => {
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
});

const entries = (page: Page) => page.getByRole('navigation', { name: 'Passeport', exact: true }).getByRole('link');
const current = (page: Page) => entries(page).and(page.locator('[aria-current]'));

test('Carnet par défaut, trois entrées libellées, plus d’intercalaires verticaux', async ({ page }) => {
  await page.goto('/fr/passport/');
  await expect(entries(page)).toHaveText(['Carnet', 'Journal', 'Collection']);
  await expect(current(page)).toHaveText('Carnet');
  await expect(page.locator('#carnet')).toBeVisible();
  await expect(page.locator('#journal')).toBeHidden();
  await expect(page.locator('#couverture')).toBeVisible();
  await expect(page.locator('[data-tab], [data-sheet]')).toHaveCount(0);
  for (const a of await entries(page).all()) expect((await a.boundingBox())!.height).toBeGreaterThanOrEqual(44);
});

test('changer d’entrée, revenir en arrière, recharger', async ({ page }) => {
  await page.goto('/fr/passport/');
  await entries(page).filter({ hasText: 'Journal' }).click();
  await expect(page).toHaveURL(/#journal$/);
  await expect(current(page)).toHaveText('Journal');
  await expect(page.locator('#journal')).toBeVisible();
  await expect(page.locator('#carnet')).toBeHidden();
  await entries(page).filter({ hasText: 'Collection' }).click();
  await expect(page.locator('#collection')).toBeVisible();
  await page.goBack();
  await expect(current(page)).toHaveText('Journal');
  await page.reload();
  await expect(current(page)).toHaveText('Journal');
  await expect(page.locator('#journal')).toBeVisible();
});

const legacy: [string, string, string][] = [
  ['couverture', 'Carnet', '#carnet'],
  ['identite', 'Carnet', '#identite'],
  ['visas', 'Carnet', '#visas'],
  ['stickers', 'Collection', '#stickers'],
  ['planche', 'Collection', '#planche'],
  ['journal', 'Journal', '#journal'],
  ['historique', 'Journal', '#journal'],
  ['woffees', 'Collection', '#woffees'],
  ['releve', 'Collection', '#releve'],
];
for (const [hash, entry, shown] of legacy) {
  test(`ancienne ancre #${hash} → ${entry}`, async ({ page }) => {
    await page.goto(`/fr/passport/#${hash}`);
    await expect(current(page)).toHaveText(entry);
    await expect(page.locator(shown)).toBeVisible();
  });
}

test('Collection : « Ma collection » et « Toutes les vignettes » ne s’affichent jamais ensemble', async ({ page }) => {
  await page.goto('/fr/passport/#collection');
  const seg = page.getByRole('navigation', { name: 'Vue de la collection' }).getByRole('link');
  await expect(seg.and(page.locator('[aria-current]'))).toHaveText('Ma collection');
  await expect(page.locator('#planche')).toBeHidden();
  await seg.filter({ hasText: 'Toutes les vignettes' }).click();
  await expect(page.locator('#planche')).toBeVisible();
  await expect(page.locator('#stickers')).toBeHidden();
  await expect(current(page)).toHaveText('Collection');
});

test('aucun débordement horizontal', async ({ page }) => {
  for (const h of ['', '#journal', '#collection', '#identite', '#releve']) {
    await page.goto(`/fr/passport/${h}`);
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
  }
});
