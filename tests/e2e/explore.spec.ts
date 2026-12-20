import { test, expect } from '@playwright/test';

const visible = (page: import('@playwright/test').Page) => page.locator('[data-results] > li:not([hidden])');

test('un filtre met à jour la liste et les marqueurs', async ({ page }) => {
  await page.goto('/fr/explore/');
  await expect(page.locator('[data-cafe-map][data-ready="true"]')).toBeAttached({ timeout: 20_000 });
  await expect(page.locator('.wc-marker:not([hidden])')).toHaveCount(32);
  await page.locator('label.chip', { hasText: 'Matcha' }).click();
  const n = await visible(page).count();
  expect(n).toBeGreaterThan(0);
  expect(n).toBeLessThan(33);
  for (const tags of await visible(page).evaluateAll((els) => els.map((e) => (e as HTMLElement).dataset.tags))) expect(tags).toContain('matcha');
  await expect(page.locator('.wc-marker:not([hidden])')).toHaveCount(n);
  await expect(page.locator('[data-count]')).toHaveText(`${n} cafés`);
  expect(page.url()).toContain('tag=matcha');
});

test('le tap sur un marqueur sélectionne la carte de liste', async ({ page }) => {
  await page.goto('/fr/explore/');
  await expect(page.locator('[data-cafe-map][data-ready="true"]')).toBeAttached({ timeout: 20_000 });
  const marker = page.getByRole('button', { name: 'Grand Maison', exact: true });
  await marker.dispatchEvent('click'); // marqueurs serrés en centre-ville : on cible l'élément, pas un point
  await expect(page.locator('[data-slug="grand-maison"] .card')).toHaveAttribute('aria-current', 'true');
});

test('la liste reste utilisable si MapLibre échoue', async ({ page }) => {
  await page.route(/maplibre/, (r) => r.abort());
  await page.goto('/fr/explore/');
  await expect(page.getByText('Carte indisponible pour le moment. La liste reste complète.')).toBeVisible({ timeout: 20_000 });
  await expect(visible(page)).toHaveCount(32);
  await page.locator('label.chip', { hasText: 'Brunch' }).click();
  expect(await visible(page).count()).toBeLessThan(33);
});

test('les URL à facettes portent noindex, pas la page nue', async ({ page }) => {
  await page.goto('/fr/explore/');
  await expect(page.locator('meta[name="robots"]')).toHaveCount(0);
  await page.goto('/fr/explore/?tag=matcha');
  await expect(page.locator('meta[name="robots"]')).toHaveAttribute('content', /noindex/);
  // Sans JS aussi, le filtre serveur s'applique.
  expect(await visible(page).count()).toBeLessThan(33);
});

test('API : /api/cafes.json filtre et trie par distance', async ({ request }) => {
  const r = await request.get('/api/cafes.json?city=liege&tags=matcha&near=50.6455,5.5734');
  expect(r.headers()['cache-control']).toContain('no-store');
  const { cafes } = await r.json();
  expect(cafes.length).toBeGreaterThan(0);
  expect(cafes.every((c: { tags: string[] }) => c.tags.includes('matcha'))).toBe(true);
  const d = cafes.map((c: { distance_m: number }) => c.distance_m);
  expect(d).toEqual([...d].sort((a: number, b: number) => a - b));
});

test('vue carte : le tap sur un marqueur affiche l’aperçu du café', async ({ page }) => {
  await page.goto('/fr/explore/?vue=carte');
  await expect(page.locator('[data-cafe-map][data-ready="true"]')).toBeAttached({ timeout: 20_000 });
  await page.getByRole('button', { name: 'Grand Maison', exact: true }).dispatchEvent('click');
  await expect(page.locator('[data-peek]')).toBeVisible();
  await expect(page.locator('[data-peek] .card')).toContainText('Grand Maison');
});
