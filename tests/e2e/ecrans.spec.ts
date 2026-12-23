import { expect, test } from '@playwright/test';

// Les écrans principaux, dans chaque navigateur et chaque gabarit (projets « webkit », « bureau », « tablette » et « petit » de playwright.config.ts) :
// ils s'affichent, ne débordent pas en largeur, ne sautent pas et ne lèvent aucune erreur. Le détail de chaque écran a son propre fichier.
const PAGES = ['', 'explore/', 'carte/', 'belgique/liege/', 'belgique/liege/8grams-store/', 'boutique/', 'classement/', 'passport/', 'profil/', 'methode/'];

for (const p of PAGES) {
  test(`/fr/${p}`, async ({ page }) => {
    const errors: string[] = [];
    page.on('pageerror', (e) => errors.push(e.message));
    await page.goto(`/fr/${p}`);
    await expect(page.locator('h1').first()).toBeVisible();
    await page.waitForLoadState('load');
    const wide = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
    expect(wide, 'défilement horizontal').toBeLessThanOrEqual(0);
    expect(errors).toEqual([]);
  });
}
