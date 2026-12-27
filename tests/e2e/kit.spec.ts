import { test, expect, type Page } from '@playwright/test';

// Kit d'interface (issue 208) : une seule variable, --action-h (tokens.css), règle la hauteur des actions en pilule,
// dans la galerie /fr/dev/kit/ comme sur la fiche café. La changer à un endroit les change toutes, et rien d'autre ne la fixe.
const FICHE = '/fr/belgique/liege/8grams-store/';
const heights = (page: Page, sel: string) => page.locator(sel).evaluateAll((els) => els.filter((e) => (e as HTMLElement).offsetParent).map((e) => Math.round(e.getBoundingClientRect().height)));

for (const [name, url, sel, n] of [['galerie', '/fr/dev/kit/', '[data-kit] .duo:not(.long) .act', 4], ['fiche café', FICHE, '.trio .act', 2]] as const) {
  test(`${name} : les actions font 54 px, et suivent --action-h`, async ({ page }) => {
    await page.goto(url);
    const before = await heights(page, sel);
    expect(before).toHaveLength(n);
    expect(new Set(before)).toEqual(new Set([54]));
    await page.evaluate(() => document.documentElement.style.setProperty('--action-h', '70px'));
    expect(new Set(await heights(page, sel))).toEqual(new Set([70]));
    // Jamais sous 52 px, quoi qu'on y mette.
    await page.evaluate(() => document.documentElement.style.setProperty('--action-h', '30px'));
    expect(new Set(await heights(page, sel))).toEqual(new Set([52]));
  });
}

test('galerie : hors navigation et hors index, cibles tactiles de 44 px, rien ne déborde à 320 px', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 700 });
  const res = await page.goto('/fr/dev/kit/');
  expect(res!.status()).toBe(200);
  await expect(page.locator('meta[name="robots"]')).toHaveAttribute('content', /noindex/);
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(320);
  for (const sel of ['.act', '.act-round', '.seg a', '.action-row', '.open-row', '.pass-ticket a', 'a.attr-chip', 'button.attr-chip']) {
    const hs = await heights(page, `[data-kit] ${sel}`);
    expect(hs.length, sel).toBeGreaterThan(0);
    expect(Math.min(...hs), sel).toBeGreaterThanOrEqual(44);
  }
  await page.goto('/fr/explore/');
  await expect(page.locator('a[href*="/dev/kit"]')).toHaveCount(0);
});
