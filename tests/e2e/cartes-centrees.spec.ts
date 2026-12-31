import { test, expect, type Page } from '@playwright/test';

// Retours de test du build 36 : une image s'agrandit au toucher (src/scripts/zoom.ts), le sticker secret est plus grand,
// le départ d'un tour s'annonce dans une carte au centre de l'écran. Tout tient de 320 à 430 px, dans Chromium et dans le moteur de Safari.
const overflow = (page: Page) => page.evaluate(() => document.documentElement.scrollWidth - innerWidth);
const zoomed = (page: Page) => page.locator('dialog.zoom[open]');
/** Des stickers dus à ce compte (gagnés pendant d'autres tests) se révèlent à l'arrivée sur le passeport, par-dessus ce qu'on touche : on les passe, ils ont leurs propres tests. */
const skipReveal = async (page: Page) => {
  await page.waitForTimeout(300);
  for (let i = 0; i < 15 && await page.locator('dialog[data-sticker-reveal][open]').isVisible(); i++) { await page.getByRole('button', { name: 'Continuer' }).click(); await page.waitForTimeout(200); }
};
/** La carte ouverte tient dans l'écran, sa croix aussi, et elle fait au moins 44 px. */
async function fits(page: Page, card: ReturnType<Page['locator']>, label: string) {
  const vw = page.viewportSize()!, b = (await card.boundingBox())!;
  expect(b.x, `${label} : bord gauche`).toBeGreaterThanOrEqual(0);
  expect(b.y, `${label} : haut`).toBeGreaterThanOrEqual(0);
  expect(b.x + b.width, `${label} : bord droit`).toBeLessThanOrEqual(vw.width + 1);
  expect(b.y + b.height, `${label} : bas`).toBeLessThanOrEqual(vw.height + 1);
  expect(await overflow(page), `${label} : défilement horizontal`).toBeLessThanOrEqual(0);
}

test('carte illustrée de Liège : un toucher l’agrandit sans quitter la page, elle se déplace au doigt, la croix et Échap la rangent', async ({ page }) => {
  await page.goto('/fr/belgique/liege/');
  const link = page.locator('.city-map a[data-zoom]');
  await expect(link).toHaveAttribute('href', '/brand/maps/liege-landscape.svg'); // sans JS : le lien ouvre l'image seule
  const small = (await link.locator('img').boundingBox())!;
  await link.click();
  const dlg = zoomed(page), big = dlg.locator('img');
  await expect(dlg).toBeVisible();
  await expect(page).toHaveURL(/\/fr\/belgique\/liege\/$/);
  await expect(big).toHaveAttribute('alt', /^Carte illustrée de Liège/);
  await expect.poll(async () => (await big.boundingBox())!.width).toBeGreaterThan(small.width * 1.5);
  expect(await dlg.locator('.zoom-box').evaluate((b) => b.scrollWidth > b.clientWidth && b.scrollLeft > 0), 'déplaçable, ouverte au milieu').toBe(true);
  await page.waitForTimeout(400); // entrée terminée
  await fits(page, dlg, 'carte agrandie');
  await page.screenshot({ path: `test-results/agrandir-carte-${test.info().project.name}.png` });
  const close = dlg.getByRole('button', { name: 'Fermer' });
  const c = (await close.boundingBox())!;
  expect(Math.min(c.width, c.height)).toBeGreaterThanOrEqual(44);
  expect(c.x + c.width).toBeLessThanOrEqual(page.viewportSize()!.width);
  await close.click();
  await expect(zoomed(page)).toHaveCount(0);
  await link.click();
  await expect(zoomed(page)).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(zoomed(page)).toHaveCount(0);
});

test('page de quartier : le sticker s’agrandit au toucher, la croix le range', async ({ page }) => {
  await page.goto('/fr/belgique/liege/quartier/centre-carre/');
  const link = page.locator('.sticker a[data-zoom]');
  await expect(link).toHaveAttribute('href', /\/brand\/stickers\/.+\.svg/); // sans JS : le lien ouvre le dessin seul
  const small = (await link.locator('img').boundingBox())!;
  await link.click();
  const dlg = zoomed(page), big = dlg.locator('img');
  await expect(dlg).toBeVisible();
  await expect(page).toHaveURL(/\/quartier\/centre-carre\/$/);
  await expect(big).toHaveAttribute('alt', /^Sticker /);
  await expect.poll(async () => (await big.boundingBox())!.width).toBeGreaterThan(small.width * 1.5);
  await page.waitForTimeout(400); // entrée terminée
  await fits(page, dlg, 'sticker agrandi');
  await dlg.getByRole('button', { name: 'Fermer' }).click();
  await expect(zoomed(page)).toHaveCount(0);
});

test.describe('membre', () => {
  const cookie = process.env.PASSPORT_COOKIE;
  test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');
  // WebKit n'envoie pas un cookie « Secure » en http : la session y est posée sur chaque requête (comme parcours-terrain.spec.ts).
  test.beforeEach(async ({ page, context, baseURL, browserName }) => {
    if (browserName !== 'webkit') { await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]); return; }
    await page.route((u) => u.origin === new URL(baseURL!).origin && /^\/(fr|api)\//.test(u.pathname), async (r) =>
      r.fulfill({ response: await r.fetch({ headers: { ...r.request().headers(), cookie: `__Secure-better-auth.session_token=${cookie}` } }) }));
  });
  test.afterEach(({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }));
  // Un vrai sticker secret gagné par un autre test s'annoncerait ici, par-dessus ce qu'on touche : sa liste est vidée avant que la page la lise
  // (les révélations ont leurs propres tests). Celui de ce fichier est envoyé à la main.
  test.beforeEach(({ page }) => page.addInitScript(() => {
    new MutationObserver(() => { const list = document.getElementById('scc-unseen'); if (list && list.textContent !== '[]') list.textContent = '[]'; }).observe(document, { childList: true, subtree: true });
  }));

  for (const [width, height] of [[390, 844], [320, 568]] as const) test(`passeport à ${width} px : le visuel de la ville s’agrandit dans une carte, un toucher sur l’image la range`, async ({ page }) => {
    await page.setViewportSize({ width, height });
    await page.goto('/fr/passport/');
    await skipReveal(page);
    const link = page.locator('a.cc-zoom[data-zoom]');
    await expect(link).toHaveAccessibleName(/^Voir le visa de .+ en grand$/);
    const small = (await link.locator('img').boundingBox())!;
    await link.click();
    const dlg = zoomed(page), big = dlg.locator('img');
    await expect(dlg).toBeVisible();
    await expect(page).toHaveURL(/\/fr\/passport\/$/);
    await expect(big).toHaveAttribute('alt', /^Visa de .+/);
    await expect.poll(async () => (await big.boundingBox())!.width).toBeGreaterThan(small.width * 2);
    expect(await dlg.locator('.zoom-box').evaluate((b) => b.scrollWidth <= b.clientWidth + 1), 'entière, sans défilement').toBe(true);
    await page.waitForTimeout(400);
    await fits(page, dlg, 'visuel agrandi');
    await page.screenshot({ path: `test-results/agrandir-ville-${width}-${test.info().project.name}.png` });
    await big.click();
    await expect(zoomed(page)).toHaveCount(0);
    // « Mes villes » : chaque ville découverte s'agrandit de la même façon.
    await expect(page.locator('a.v-zoom:not([data-zoom])')).toHaveCount(0);
  });

  for (const [width, height] of [[430, 932], [390, 844], [320, 568]] as const) test(`sticker secret à ${width} px : grand, et la carte tient avec ses deux boutons`, async ({ page }) => {
    await page.setViewportSize({ width, height });
    await page.route('**/api/scc/reveal/', (r) => r.fulfill({ json: { unseen: [] } })); // rien n'est marqué vu
    await page.goto('/fr/passport/');
    const pop = page.locator('[data-scc-pop]');
    test.skip(await pop.isVisible(), 'une révélation réelle est déjà à l’écran');
    // Un dessin quelconque du kit : les vrais stickers secrets ne sont pas dans le dépôt.
    await page.evaluate(() => document.dispatchEvent(new CustomEvent('wc:unseen', { detail: [{ name: 'Sticker de test', message: 'Une phrase de deux lignes, pour la hauteur de la carte.', img: '/brand/city-stamps/liege.svg' }] })));
    await expect(pop).toBeVisible();
    const art = (await pop.locator('img').boundingBox())!;
    expect(art.width, 'plus grand que les 112 px d’avant').toBeGreaterThanOrEqual(130);
    expect(art.width).toBeLessThanOrEqual(width * .6);
    expect(Math.abs(art.width - art.height)).toBeLessThanOrEqual(1);
    await page.waitForTimeout(500);
    await fits(page, pop, 'sticker secret');
    expect(await pop.evaluate((el) => el.scrollHeight - el.clientHeight), 'rien à faire défiler dans la carte').toBeLessThanOrEqual(0);
    for (const b of await pop.locator('.scc-row > *').all()) { const r = (await b.boundingBox())!; expect(r.height).toBeGreaterThanOrEqual(44); expect(r.y + r.height).toBeLessThanOrEqual(height); }
    await page.screenshot({ path: `test-results/sticker-secret-${width}-${test.info().project.name}.png` });
    await pop.getByRole('button', { name: 'Continuer' }).click();
    await expect(pop).toBeHidden();
  });

  // Le grand tampon : une page de passeport qui couvre le téléphone, l'empreinte entière et au large des bords. Mesurée posée (mouvement réduit) ; le mouvement : grand-tampon.spec.ts.
  for (const [width, height] of [[390, 844], [320, 568], [1280, 800]] as const) test(`grand tampon à ${width} px : la page entière, l’empreinte dedans, puis retirée`, async ({ page }) => {
    await page.emulateMedia({ reducedMotion: 'reduce' });
    await page.setViewportSize({ width, height });
    await page.goto('/fr/belgique/liege/8grams-store/?visite=confirmed&ticket=5000-5000', { waitUntil: 'commit' });
    const scene = page.locator('.grand-tampon'), feuille = scene.locator('svg');
    await scene.locator('[data-gt="nom"]').first().waitFor();
    const [f, textes, debord] = await Promise.all([feuille.boundingBox(), scene.locator('[data-gt="encre"] text').evaluateAll((l) => l.map((t) => { const r = t.getBoundingClientRect(); return [r.left, r.right, r.top, r.bottom]; })), overflow(page)]);
    expect(Math.abs(f!.x + f!.width / 2 - width / 2)).toBeLessThanOrEqual(2);
    if (width < 560) expect([Math.round(f!.width), Math.round(f!.height)]).toEqual([width, height]);
    else expect(f!.height).toBeLessThan(height);
    expect(textes.length).toBeGreaterThanOrEqual(5);
    for (const [g, d, h, b] of textes) { expect(g).toBeGreaterThan(f!.x + 8); expect(d).toBeLessThan(f!.x + f!.width - 8); expect(h).toBeGreaterThan(0); expect(b).toBeLessThan(height); }
    expect(debord).toBeLessThanOrEqual(0);
    await expect(scene).toHaveCount(0);
  });

  for (const [width, height] of [[390, 844], [320, 568]] as const) test(`départ d’un tour à ${width} px : une carte au centre de l’écran, « Compris » la range`, async ({ page }) => {
    await page.setViewportSize({ width, height });
    await page.goto('/fr/belgique/liege/quartier/centre-carre/');
    const box = page.locator('[data-coffee-tour]');
    test.skip(!(await box.count()), 'tour déjà complet pour ce compte');
    // Le bouton « Commencer » n'existe que dans l'app iPhone (coffee-tour.ts, couvert par tests/unit/coffee-tour.test.ts) : on ouvre la carte comme lui.
    await box.evaluate((b: HTMLElement) => { b.hidden = false; b.querySelector('dialog')!.showModal(); });
    const dlg = page.getByRole('dialog', { name: 'C’est parti !' });
    await expect(dlg).toBeVisible();
    await expect(dlg).toContainText('Ton tour s’affiche sur l’écran verrouillé.');
    await page.waitForTimeout(400);
    await fits(page, dlg, 'départ du tour');
    const card = (await dlg.boundingBox())!;
    expect(Math.abs(card.x + card.width / 2 - width / 2)).toBeLessThanOrEqual(1);
    expect(Math.abs(card.y + card.height / 2 - height / 2)).toBeLessThanOrEqual(1);
    await page.screenshot({ path: `test-results/depart-tour-${width}-${test.info().project.name}.png` });
    const ok = dlg.getByRole('button', { name: 'Compris' });
    expect((await ok.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await ok.click();
    await expect(dlg).toBeHidden();
  });
});
