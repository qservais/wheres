import { test, expect } from '@playwright/test';

// Fiche café : retour contextuel, galerie réservée, repli sans photo, ordre mobile, une seule H1.
const BALIO = '/fr/belgique/liege/balio-cafe/';
const NO_PHOTO = '/fr/belgique/liege/mockamore/';

test('retour : « Liège » par défaut (accès direct), libellé et history.back() depuis Explorer', async ({ page }) => {
  await page.goto(BALIO);
  const back = page.locator('.dock [data-context-back]'); // mobile : le retour vit dans la barre du bas (kit V8 § 2)
  await expect(back).toHaveText('Liège');
  await expect(back).toHaveAttribute('href', '/fr/belgique/liege/');
  expect((await back.boundingBox())!.height).toBeGreaterThanOrEqual(44);
  await expect(page.getByRole('link', { name: /Tous les cafés de Liège/ })).toHaveCount(1); // seulement en bas, après « Dans le même esprit »
  await expect(page.locator('section[aria-labelledby="spirit"] li .away').first()).toHaveText(/^En commun\s: /); // la raison du rapprochement est dite, dans la carte

  await page.goto('/fr/explore/');
  await page.locator(`a[href$="${BALIO}"]`).first().click();
  await expect(page).toHaveURL(BALIO);
  await expect(back).toHaveText('Explorer');
  await back.click();
  await expect(page).toHaveURL(/\/fr\/explore\/$/);
});

test('retour : référent externe → page ville, jamais history.back()', async ({ page }) => {
  await page.goto(BALIO, { referer: 'https://www.google.com/' });
  await expect(page.locator('.dock [data-context-back]')).toHaveText('Liège');
  await page.locator('.dock [data-context-back]').click();
  await expect(page).toHaveURL(/\/fr\/belgique\/liege\/$/);
});

test('ordre mobile : galerie, H1 unique, adresse, attributs, rangée d’actions, ligne d’état, infos pratiques', async ({ page }) => {
  await page.goto(BALIO);
  await expect(page.locator('h1')).toHaveCount(1);
  const ys = await Promise.all(['.gallery', 'h1', '.addr', '.tags', '.trio', '.status-line', '#infos'].map(
    async (s) => (await page.locator(s).first().boundingBox())!.y));
  expect([...ys].sort((a, b) => a - b)).toEqual(ys);
  // Galerie : place réservée, image principale prioritaire, aucune annotation sur le nom.
  const img = page.locator('.gallery img').first();
  await expect(img).toHaveAttribute('loading', 'eager');
  await expect(img).toHaveAttribute('fetchpriority', 'high');
  await expect(page.locator('.head .annotation, .head .hand')).toHaveCount(0);
});

test('photo en erreur : place gardée et mention « pour le moment »', async ({ page }) => {
  await page.route(/\/media\//, (r) => r.abort());
  await page.goto(BALIO);
  const fig = page.locator('[data-photo]').first();
  await expect(fig).toHaveClass(/is-broken/);
  expect((await fig.boundingBox())!.height).toBeGreaterThan(200);
});

test('sans photo : petite illustration (≤ 160 px), « Photo non disponible », une seule H1', async ({ page }) => {
  await page.goto(NO_PHOTO);
  const fig = page.locator('.no-photo');
  await expect(fig).toContainText('Photo non disponible');
  const h = (await fig.locator('img').boundingBox())!.height;
  expect(h).toBeGreaterThanOrEqual(100);
  expect(h).toBeLessThanOrEqual(160);
  await expect(page.locator('h1')).toHaveCount(1);
  await expect(page.locator('h1')).toHaveText(/Mockamore/i);
});

test('320 px : aucun débordement horizontal', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 640 });
  for (const url of [BALIO, NO_PHOTO]) {
    await page.goto(url);
    expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(320);
  }
});

test('carte des prix à 320 px : aucun débordement, compteur sur une ligne, chevron entier ; interligne des titres qui laisse passer les accents', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 700 });
  await page.goto('/fr/belgique/liege/get-your-mug-carmes/');
  await page.evaluate(() => document.fonts.ready);
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(320);
  const rows = await page.locator('.menu summary').evaluateAll((els) => els.map((s) => {
    const box = s.getBoundingClientRect(), n = s.querySelector('.s-n')!.getBoundingClientRect(), chev = s.querySelector('svg')!.getBoundingClientRect();
    return { count: Math.round(n.height), chevron: Math.round(chev.width), inside: n.right <= box.right && chev.right <= box.right };
  }));
  expect(rows.length).toBeGreaterThan(3);
  for (const r of rows) { expect(r.count).toBeLessThan(24); expect(r.chevron).toBe(20); expect(r.inside).toBe(true); }
  // Bowlby One : sous 1.1, l'accent d'une deuxième ligne touche la première.
  for (const sel of ['h1', '.menu .s-name']) {
    expect(await page.locator(sel).first().evaluate((el) => parseFloat(getComputedStyle(el).lineHeight) / parseFloat(getComputedStyle(el).fontSize))).toBeGreaterThanOrEqual(1.1);
  }
});

test('menu relevé sans aucun prix : « Au menu », jamais « Les prix »', async ({ page }) => {
  await page.goto('/fr/belgique/liege/grand-maison/');
  await expect(page.locator('.menu h2')).toHaveText('Au menu');
  await expect(page.locator('.menu .price')).toHaveCount(0);
  await page.goto('/fr/belgique/liege/get-your-mug-carmes/');
  await expect(page.locator('.menu h2')).toHaveText('Les prix');
});

test('carte des prix : les rubriques restent sous le titre de section, leurs heures passent en petit et ne se coupent pas', async ({ page }) => {
  await page.goto('/fr/belgique/liege/the-cap-liege/');
  const size = (sel: string) => page.locator(sel).first().evaluate((e) => parseFloat(getComputedStyle(e).fontSize));
  const [title, name, detail] = [await size('.menu h2'), await size('.menu .s-name'), await size('.menu .s-name small')];
  expect(title).toBeGreaterThan(name);
  expect(name).toBeGreaterThan(detail);
  await expect(page.locator('.menu .s-name').first()).toHaveText('Le matin8\u00a0h\u00a030 à 11\u00a0h\u00a030');
});
