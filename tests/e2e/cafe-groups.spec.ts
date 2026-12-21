import { test, expect } from '@playwright/test';

// Enseignes multi-adresses (Liège) : une ligne par enseigne dans Explorer, mais chaque adresse reste un café.
const GROUPS = ['balio-cafe', 'constantin-cafe', 'get-your-mug', 'les-cafes-meers'];
const visible = (page: import('@playwright/test').Page) => page.locator('[data-results] > li:not([hidden])');

test('Explorer : 34 fiches, 4 enseignes à 2 adresses, 38 cafés comptés', async ({ page }) => {
  await page.goto('/fr/explore/');
  await expect(visible(page)).toHaveCount(34);
  await expect(page.locator('[data-count]')).toHaveText('38 cafés · 34 enseignes');
  for (const g of GROUPS) await expect(page.locator(`li[data-group="${g}"]`)).toContainText('2 adresses');
});

test('Explorer : filtre par adresse, jamais de AND entre deux adresses', async ({ page }) => {
  await page.goto('/fr/explore/');
  await page.getByRole('button', { name: 'Brunch', exact: true }).click();
  const balio = page.locator('li[data-group="balio-cafe"]');
  await expect(balio).toBeVisible();
  await expect(balio.locator('[data-addr-match]')).toHaveText('1/2 adresses'); // seule la rue de la Cathédrale fait brunch
  await page.goto('/fr/explore/?tag=brunch&tag=specialty'); // brunch d'un côté, spécialité de l'autre
  await expect(page.locator('li[data-group="balio-cafe"]')).toBeHidden();
});

test('la ville compte toujours 38 cafés', async ({ page }) => {
  await page.goto('/fr/belgique/liege/');
  await expect(page.locator('ol.list > li')).toHaveCount(38);
});

test('fiche : en-tête d’enseigne et l’autre adresse, URL propre à chaque adresse', async ({ page }) => {
  await page.goto('/fr/belgique/liege/balio-cafe/');
  await expect(page.locator('.group-line')).toHaveText(/Liège · 2 adresses/);
  const list = page.locator('[data-addresses]');
  await expect(list.getByRole('heading', { name: 'Choisir une adresse' })).toBeVisible();
  await expect(list.locator('a[aria-current="page"]')).toHaveAttribute('href', '/fr/belgique/liege/balio-cafe/');
  await list.locator('a[href="/fr/belgique/liege/balio-cafe-hors-chateau/"]').click();
  await expect(page).toHaveURL(/\/balio-cafe-hors-chateau\/$/);
  await expect(page.locator('link[rel="canonical"]')).toHaveAttribute('href', /\/balio-cafe-hors-chateau\/$/);
});

test('carte : 38 marqueurs, le filtre Matcha ne garde que les adresses qui en servent', async ({ page }) => {
  await page.goto('/fr/carte/');
  await expect(page.locator('[data-carte][data-ready="true"]')).toBeAttached({ timeout: 20_000 });
  // Un marqueur par adresse : la source GeoJSON porte 38 points (avant regroupement visuel).
  const n = await page.evaluate(async () => {
    const src = (window as unknown as { __carte: import('maplibre-gl').Map }).__carte.getSource('cafes') as import('maplibre-gl').GeoJSONSource;
    return ((await src.getData()) as { features: unknown[] }).features.length;
  });
  expect(n).toBe(38);
  await expect(page.locator('[data-ribbon] > li')).toHaveCount(38);
  await page.goto('/fr/carte/?tag=matcha');
  const shown = page.locator('[data-ribbon] > li:not([hidden])');
  for (const t of await shown.evaluateAll((els) => els.map((e) => (e as HTMLElement).dataset.tags ?? ''))) expect(t.split(' ')).toContain('matcha');
  await expect(page.locator('[data-ribbon] > li[data-slug="les-cafes-meers"]')).toBeHidden();
});
