import { expect, test, type Page } from '@playwright/test';

// Retrouver son bon avant de dépenser à nouveau : la boutique mène au bon, le portefeuille le montre avant le relevé.
// Données fictives de scripts/e2e-prepare.ts : un membre sans bon mais avec le sticker du café, un avec un bon à utiliser et un utilisé, un avec deux bons.
const SEUL = process.env.PASSPORT_COOKIE, UN = process.env.BONS_COOKIE, DEUX = process.env.ADMIN_COOKIE;
test.skip(!SEUL || !UN || !DEUX, 'PASSPORT_COOKIE, BONS_COOKIE ou ADMIN_COOKIE absent : pas de session locale');

// WebKit n'envoie pas un cookie « Secure » en http (ecrans.spec.ts) : la session est posée sur chaque requête vers nos pages et notre API.
const as = (page: Page, value: string) => page.route((u) => /^\/(fr|api)\//.test(u.pathname), async (r) =>
  r.fulfill({ response: await r.fetch({ headers: { ...r.request().headers(), cookie: `__Secure-better-auth.session_token=${value}` } }) }));
test.afterEach(({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }));
const offre = (page: Page) => page.locator('.offers > li').first();
const solde = async (page: Page) => Number(await page.locator('.purse b').textContent());

test('sticker du café sans bon : rien à consulter, l’échange reste l’action', async ({ page }) => {
  await as(page, SEUL!);
  await page.goto('/fr/boutique/');
  await expect(offre(page).locator('[data-offer-sticker="owned"]')).toBeVisible();
  await expect(offre(page).locator('[data-see-bon]')).toHaveCount(0);
  await expect(offre(page).getByRole('button', { name: 'Échanger' })).toBeEnabled();
  await expect(page.locator('[data-mes-bons]')).toHaveCount(0);
});

test('un bon à utiliser : « Voir mon bon » mène à ce bon, sans rien débiter ; en reprendre un prévient d’abord', async ({ page }) => {
  await as(page, UN!);
  await page.goto('/fr/boutique/');
  const avant = await solde(page);
  await expect(page.locator('[data-mes-bons]')).toContainText('Mes bons');
  await expect(page.locator('[data-mes-bons]')).toContainText('1 à utiliser');
  const voir = offre(page).locator('[data-see-bon]');
  await expect(voir).toHaveText('Voir mon bon');
  await expect(voir).toHaveAttribute('href', '/fr/passport/portefeuille/#bon-e2ebonactif');
  await expect(offre(page).getByRole('button', { name: 'Échanger', exact: true })).toHaveCount(0);

  // L'autre bon est une action à part, annoncée avec son coût, et la feuille rappelle le bon déjà en poche.
  await offre(page).getByRole('button', { name: 'Obtenir un autre bon' }).click();
  const feuille = page.getByRole('dialog');
  await expect(feuille.locator('[data-already]')).toHaveText('Tu as déjà un bon à utiliser pour cette offre.');
  await expect(feuille).toContainText(`Échanger 120 woffees contre ce bon`);
  await feuille.getByRole('button', { name: 'Annuler' }).click();

  await voir.click();
  await expect(page).toHaveURL(/\/passport\/portefeuille\/#bon-e2ebonactif$/);
  const bon = page.locator('#bon-e2ebonactif');
  await expect(bon).toBeInViewport();
  await expect(bon.locator('[data-bon-state]')).toHaveText('À utiliser');
  await expect(bon.locator('[data-bon-code]')).toHaveText('AAAA-2222');
  await expect(bon.locator('[data-bon-got]')).toContainText('Obtenu le');
  // Rien sous la barre du bas.
  const bar = await page.locator('[data-tabbar] .tabbar').boundingBox(), box = (await bon.locator('[data-bon-code]').boundingBox())!;
  if (bar) expect(box.y + box.height).toBeLessThanOrEqual(bar.y);

  // Utilisés et expirés : à part, sous leur propre titre, sans code ; le relevé vient après les bons.
  const passes = page.locator('ul[aria-labelledby="bons-passes"] > li');
  await expect(page.locator('#bons-passes')).toHaveText('Utilisés ou expirés');
  await expect(passes).toHaveCount(1);
  await expect(passes.locator('[data-bon-state]')).toContainText('Utilisé le');
  await expect(passes.locator('[data-bon-code]')).toHaveCount(0);
  expect(await page.evaluate(() => !!(document.querySelector('#bons')!.compareDocumentPosition(document.querySelector('#releve')!) & Node.DOCUMENT_POSITION_FOLLOWING))).toBe(true);
  expect(page.url()).not.toMatch(/AAAA|2222/);

  // Consulter n'a rien coûté : même solde, même bon.
  await page.goto('/fr/boutique/');
  expect(await solde(page)).toBe(avant);
  await expect(page.locator('[data-mes-bons]')).toContainText('1 à utiliser');
});

test('plusieurs bons, pas un woffee : « Voir mes bons » les montre tous, aucun échange proposé', async ({ page }) => {
  await as(page, DEUX!);
  await page.goto('/fr/boutique/');
  const voir = offre(page).locator('[data-see-bon]');
  await expect(voir).toHaveText('Voir mes bons');
  await expect(offre(page).getByRole('button')).toHaveCount(0);
  await voir.click();
  await expect(page).toHaveURL(/\/passport\/portefeuille\/#bons$/);
  await expect(page.locator('#bons .bons').first().locator('> li')).toHaveCount(2);
  await expect(page.locator('ul[aria-labelledby="bons-passes"] > li')).toHaveCount(1);
});

test('offre avec règles : dates annoncées avant l’échange, puis la date du prochain bon', async ({ page }) => {
  const reglee = page.locator('.offers > li').nth(1);
  await as(page, UN!);
  await page.goto('/fr/boutique/');
  await reglee.getByText('Conditions').click();
  await expect(reglee.locator('details')).toContainText('Le bon sert 30 jours après l’échange. Un bon à la fois');
  await reglee.getByRole('button', { name: 'Échanger' }).click();
  const feuille = page.getByRole('dialog');
  await expect(feuille.locator('[data-expire]')).toContainText(/Valable jusqu’au \d+ \S+ \d{4}\. Passé cette date, les woffees ne sont pas rendus\./);
  await expect(feuille.locator('[data-reprise]')).toContainText(/à partir du \d+ \S+ \d{4}\./);
  await page.screenshot({ path: test.info().outputPath('feuille.png') });
  await feuille.getByRole('button', { name: 'Annuler' }).click();

  await as(page, DEUX!); // bon pris et utilisé aujourd'hui
  await page.goto('/fr/boutique/');
  await expect(reglee.getByRole('button', { name: 'Échanger' })).toBeDisabled();
  await expect(reglee.locator('.why')).toHaveText(/^Disponible à nouveau le \d+ \S+ \d{4}$/);
  await reglee.screenshot({ path: test.info().outputPath('bloquee.png') });
});

for (const width of [320, 390, 1280]) {
  test(`boutique avec un bon : rien ne déborde à ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 800 });
    await as(page, UN!);
    await page.goto('/fr/boutique/');
    await expect(offre(page).locator('[data-see-bon]')).toBeVisible();
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
    await page.screenshot({ path: test.info().outputPath(`boutique-${width}.png`), fullPage: true });
    await page.goto('/fr/passport/portefeuille/#bon-e2ebonactif');
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
    await page.screenshot({ path: test.info().outputPath(`portefeuille-${width}.png`) });
  });
}
