import { expect, test } from '@playwright/test';

// Les écrans principaux, dans chaque navigateur et chaque gabarit (projets « webkit », « bureau », « tablette » et « petit » de playwright.config.ts) :
// ils s'affichent, ne débordent pas en largeur, ne sautent pas et ne lèvent aucune erreur. Le détail de chaque écran a son propre fichier.
const PAGES = ['', 'explore/', 'carte/', 'belgique/liege/', 'belgique/liege/8grams-store/', 'belgique/liege/cafes/ouverts-aujourdhui/', 'boutique/', 'classement/', 'passport/', 'profil/', 'methode/', 'methode/horaires/'];

// Connecté quand la session locale existe. WebKit n'envoie pas un cookie « Secure » en http : les pages et l'API sont donc demandées ici,
// session comprise, vers notre serveur seulement. Les autres sites (tuiles de la carte) sont coupés.
const cookie = process.env.PASSPORT_COOKIE;
test.beforeEach(({ page, baseURL }) => page.route((u) => u.protocol.startsWith('http'), async (r) => {
  const url = new URL(r.request().url());
  if (url.origin !== new URL(baseURL!).origin) return r.abort();
  if (!cookie || !/^\/(fr|api)\//.test(url.pathname)) return r.continue();
  return r.fulfill({ response: await r.fetch({ headers: { ...r.request().headers(), cookie: `__Secure-better-auth.session_token=${cookie}` } }) });
}));
test.afterEach(({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' })); // une requête encore en route à la fermeture n'est pas un échec

for (const p of PAGES) {
  test(`/fr/${p}`, async ({ page }) => {
    const errors: string[] = [];
    page.on('pageerror', (e) => errors.push(e.message));
    await page.goto(`/fr/${p}`);
    await expect(page.locator('h1').first()).toBeVisible();
    await expect(page.locator('h1').first()).not.toBeEmpty();
    await page.waitForLoadState('load');
    const wide = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
    expect(wide, 'défilement horizontal').toBeLessThanOrEqual(0);
    if (cookie && p === 'passport/') await expect(page.locator('#cover-t')).toBeVisible(); // la page du membre, pas celle de l'invité
    const broken = await page.locator('.btn, .act').evaluateAll((els) => els.filter((e) => e.getClientRects().length
      && (e.scrollWidth > e.clientWidth + 1 || [...e.querySelectorAll('svg.icon')].some((s) => s.getClientRects().length && s.getBoundingClientRect().width < 12))).map((e) => e.textContent!.trim()));
    expect(broken, 'libellé qui sort du bouton ou icône écrasée').toEqual([]);
    expect(errors).toEqual([]);
  });
}
