import { expect, test, type Page } from '@playwright/test';

// Mesure d'audience : rien avant l'accord, une page vue par écran ensuite, et un refus aussi simple que l'accord.
test.use({ storageState: { cookies: [], origins: [] } });
const events = (page: Page) => page.evaluate(() => ((window as any).dataLayer ?? []).filter((x: any) => x.event && x.event !== 'gtm.js').map((x: any) => [x.event, x.page_type]));
const card = (page: Page) => page.getByRole('region', { name: /On compte les visites/ });

test('sans réponse ou après un refus : aucune mesure ; le refus tient', async ({ page }) => {
  await page.goto('/fr/explore/');
  await expect(card(page)).toBeVisible();
  const [no, yes] = await card(page).getByRole('button').all();
  expect((await no.boundingBox())!.width).toBeCloseTo((await yes.boundingBox())!.width, 0);
  expect(await page.evaluate(() => 'dataLayer' in window)).toBe(false);
  await no.click();
  await expect(card(page)).toBeHidden();
  await page.reload();
  await expect(page.locator('h1')).toBeVisible();
  await expect(card(page)).toBeHidden();
  expect(await page.evaluate(() => 'dataLayer' in window)).toBe(false);
});

test('accord : une page vue par écran, un filtre n’en compte pas ; retiré depuis Confidentialité', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 640 });
  await page.goto('/fr/explore/');
  expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
  await card(page).getByRole('button', { name: 'Accepter' }).click();
  await expect(card(page)).toBeHidden();
  expect(await events(page)).toEqual([['page_view', 'explore']]);
  await page.evaluate(() => history.replaceState(history.state, '', '?tag=matcha'));
  await page.locator('[data-results] > li:not([hidden]) a.hit, [data-results] > li:not([hidden]) a').first().click();
  await expect.poll(() => events(page)).toEqual([['page_view', 'explore'], ['page_view', 'cafe']]);
  await page.goto('/fr/confidentialite/#mesure');
  await expect(page.locator('[data-consent-state]')).toHaveText('Tu as accepté.');
  await page.locator('.mesure').getByRole('button', { name: 'Refuser' }).click();
  await expect(page.locator('[data-consent-state]')).toHaveText('Tu as refusé.');
  await expect.poll(() => page.evaluate(() => 'dataLayer' in window)).toBe(false);
});
