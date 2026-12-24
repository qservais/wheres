import { expect, test } from '@playwright/test';

// « King du comptoir » : éteint par défaut (KING_FROM vide). Allumé, on lance le serveur ET ce test avec PUBLIC_KING_FROM.
const on = !!process.env.PUBLIC_KING_FROM;
const CAFE = '/fr/belgique/liege/kawa-liege/';

test('éteint : rien sur la fiche, au passeport ni dans la confidentialité', async ({ page }) => {
  test.skip(on, 'drapeau allumé');
  for (const url of [CAFE, '/fr/passport/', '/fr/confidentialite/']) {
    await page.goto(url);
    await expect(page.locator('main')).toBeVisible();
    expect(await page.content()).not.toContain('King du comptoir');
  }
});

test('allumé : la fiche sépare le titre en cours de la course provisoire, à 320 px sans débordement', async ({ page }) => {
  test.skip(!on, 'drapeau éteint');
  await page.setViewportSize({ width: 320, height: 700 });
  await page.goto(CAFE);
  const king = page.locator('[data-king]');
  await expect(king.getByText('En titre cette semaine')).toBeVisible();
  await expect(king.getByText('Provisoire')).toBeVisible();
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(320);
});
