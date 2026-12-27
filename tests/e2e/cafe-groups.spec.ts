import { test, expect } from '@playwright/test';

// Enseignes multi-adresses (Liège) : une ligne par enseigne dans Explorer, mais chaque adresse reste un café.
const GROUPS = ['constantin-cafe', 'get-your-mug', 'les-cafes-meers'];
const visible = (page: import('@playwright/test').Page) => page.locator('[data-results] > li:not([hidden])');

test('Explorer : 34 fiches, 3 enseignes à 2 adresses, 37 cafés comptés', async ({ page }) => {
  await page.goto('/fr/explore/');
  await expect(visible(page)).toHaveCount(34);
  await expect(page.locator('[data-count]')).toHaveText('37 cafés');
  for (const g of GROUPS) await expect(page.locator(`li[data-group="${g}"]`)).toContainText('2 adresses');
});

test('Explorer : filtre par adresse', async ({ page }) => {
  await page.goto('/fr/explore/?tag=terrasse');
  const g = page.locator('li[data-group="constantin-cafe"]');
  await expect(g).toBeVisible();
  await expect(g.locator('[data-addr-match]')).toHaveText('1/2 adresses'); // seule la rue des Mineurs a une terrasse
  await page.goto('/fr/explore/?tag=matcha');
  await expect(page.locator('li[data-group="constantin-cafe"]')).toBeHidden();
});

test('la ville compte toujours 37 cafés', async ({ page }) => {
  await page.goto('/fr/belgique/liege/');
  await expect(page.locator('ol.list > li')).toHaveCount(37);
});

test('fiche : en-tête d’enseigne et l’autre adresse, URL propre à chaque adresse', async ({ page }) => {
  await page.goto('/fr/belgique/liege/constantin-cafe-cathedrale/');
  // L'en-tête ne répète plus la rue ni « 2 adresses » : nom, adresse complète, puis le bloc « Choisir une adresse ».
  await expect(page.locator('.head .branch, .head .group-line')).toHaveCount(0);
  await expect(page.locator('.head .addr')).toContainText(/\d/);
  const list = page.locator('[data-addresses]');
  await expect(list.getByRole('heading', { name: 'Choisir une adresse' })).toBeVisible();
  // Issue 198 : une antenne qui n'est que la rue ne se dit pas deux fois, l'adresse complète suffit.
  await expect(list.locator('.a-addr')).toHaveCount(0);
  await expect(list.locator('.a-name')).toHaveText(['Rue des Mineurs 21', 'Rue de la Cathédrale 32']);
  await expect(list.locator('a[aria-current="page"]')).toHaveAttribute('href', '/fr/belgique/liege/constantin-cafe-cathedrale/');
  await list.locator('a[href="/fr/belgique/liege/constantin-cafe-mineurs/"]').click();
  await expect(page).toHaveURL(/\/constantin-cafe-mineurs\/$/);
  await expect(page.locator('link[rel="canonical"]')).toHaveAttribute('href', /\/constantin-cafe-mineurs\/$/);
});

test('carte : 37 marqueurs, le filtre Matcha ne garde que les adresses qui en servent', async ({ page }) => {
  await page.goto('/fr/carte/');
  await expect(page.locator('[data-carte][data-ready="true"]')).toBeAttached({ timeout: 20_000 });
  // Un marqueur par adresse : la source GeoJSON porte 37 points (avant regroupement visuel).
  const n = await page.evaluate(async () => {
    const src = (window as unknown as { __carte: import('maplibre-gl').Map }).__carte.getSource('cafes') as import('maplibre-gl').GeoJSONSource;
    return ((await src.getData()) as { features: unknown[] }).features.length;
  });
  expect(n).toBe(37);
  await expect(page.locator('[data-ribbon] > li')).toHaveCount(37);
  await page.goto('/fr/carte/?tag=matcha');
  const shown = page.locator('[data-ribbon] > li:not([hidden])');
  for (const t of await shown.evaluateAll((els) => els.map((e) => (e as HTMLElement).dataset.tags ?? ''))) expect(t.split(' ')).toContain('matcha');
  await expect(page.locator('[data-ribbon] > li:has(a[href$="/les-cafes-meers/"])')).toBeHidden();
});
