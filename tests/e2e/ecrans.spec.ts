import { expect, test } from '@playwright/test';

// Les écrans principaux, dans chaque navigateur et chaque gabarit (projets « webkit », « bureau », « tablette » et « petit » de playwright.config.ts) :
// ils s'affichent, ne débordent pas en largeur, ne sautent pas et ne lèvent aucune erreur. Le détail de chaque écran a son propre fichier.
const PAGES = ['', 'explore/', 'carte/', 'belgique/liege/', 'belgique/liege/8grams-store/', 'boutique/', 'classement/', 'passport/', 'profil/', 'methode/'];

// Connecté quand la session locale existe. En en-tête et non en cookie : WebKit n'envoie pas un cookie « Secure » en http.
// Cet en-tête partirait aussi vers les autres sites (tuiles de la carte) : ici, ils sont coupés.
const cookie = process.env.PASSPORT_COOKIE;
if (cookie) test.use({ extraHTTPHeaders: { cookie: `__Secure-better-auth.session_token=${cookie}` } });
test.beforeEach(({ page, baseURL }) => page.route((u) => u.protocol.startsWith('http') && u.origin !== new URL(baseURL!).origin, (r) => r.abort()));

for (const p of PAGES) {
  test(`/fr/${p}`, async ({ page }) => {
    const errors: string[] = [];
    page.on('pageerror', (e) => errors.push(e.message));
    await page.goto(`/fr/${p}`);
    await expect(page.locator('h1').first()).toBeVisible();
    await page.waitForLoadState('load');
    const wide = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
    expect(wide, 'défilement horizontal').toBeLessThanOrEqual(0);
    if (cookie && p === 'passport/') await expect(page.locator('#cover-t')).toBeVisible(); // la page du membre, pas celle de l'invité
    const broken = await page.locator('.btn').evaluateAll((els) => els.filter((e) => e.getClientRects().length
      && (e.scrollWidth > e.clientWidth + 1 || [...e.querySelectorAll('svg.icon')].some((s) => s.getClientRects().length && s.getBoundingClientRect().width < 12))).map((e) => e.textContent!.trim()));
    expect(broken, 'libellé qui sort du bouton ou icône écrasée').toEqual([]);
    expect(errors).toEqual([]);
  });
}
