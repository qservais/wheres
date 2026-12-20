import { test, expect, type Page } from '@playwright/test';

const FICHE = '/fr/belgique/liege/the-cap-liege/';
const menu = (page: Page) => page.locator('.go-there-menu').first();
const open = async (page: Page) => {
  await page.getByRole('button', { name: /Y aller/ }).first().click();
  await expect(menu(page)).toBeVisible();
};

test('fiche : les 4 apps, en nouvel onglet avec noopener', async ({ page }) => {
  await page.goto(FICHE);
  await open(page);
  const links = menu(page).getByRole('link');
  await expect(links).toHaveText(['Google Maps', 'Plans', 'Waze', 'Citymapper']);
  for (const a of await links.all()) {
    await expect(a).toHaveAttribute('target', '_blank');
    await expect(a).toHaveAttribute('rel', /noopener/);
  }
});

test('fiche : Échap, toucher extérieur et retour arrière ferment le menu', async ({ page }) => {
  await page.goto(FICHE);
  await open(page);
  await page.keyboard.press('Escape');
  await expect(menu(page)).toBeHidden();
  expect(page.url()).toContain(FICHE);

  await open(page);
  await page.mouse.click(195, 40); // au-dessus de la feuille du bas
  await expect(menu(page)).toBeHidden();
  expect(page.url()).toContain(FICHE);

  await open(page);
  await page.goBack();
  await expect(menu(page)).toBeHidden();
  expect(page.url()).toContain(FICHE); // le retour ferme le menu sans quitter la fiche
});

test('carte : le marqueur ouvre une popup avec « Y aller »', async ({ page }) => {
  await page.goto('/fr/belgique/liege/');
  await page.locator('[data-cafe-map]').scrollIntoViewIfNeeded();
  await expect(page.locator('[data-cafe-map][data-ready="true"]')).toBeAttached({ timeout: 20_000 });
  await page.getByRole('button', { name: /^The Cap/ }).dispatchEvent('click');
  const popup = page.locator('.maplibregl-popup');
  await expect(popup).toContainText('The Cap');
  await popup.getByRole('button', { name: /Y aller/ }).click();
  const m = popup.locator('.go-there-menu');
  await expect(m).toBeVisible();
  await expect(m.getByRole('link', { name: 'Waze' })).toHaveAttribute('href', /^https:\/\/waze\.com\/ul\?ll=/);
  await page.keyboard.press('Escape');
  await expect(m).toBeHidden();
});
