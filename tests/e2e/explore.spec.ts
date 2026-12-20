import { test, expect } from '@playwright/test';

const visible = (page: import('@playwright/test').Page) => page.locator('[data-results] > li:not([hidden])');

test('un filtre met à jour la liste et le lien vers la carte', async ({ page }) => {
  await page.goto('/fr/explore/');
  await expect(page.locator('[data-cafe-map]')).toHaveCount(0); // liste seule : la carte vit sur /fr/carte/
  await expect(visible(page)).toHaveCount(38);
  await page.locator('label.chip', { hasText: 'Matcha' }).click();
  const n = await visible(page).count();
  expect(n).toBeGreaterThan(0);
  expect(n).toBeLessThan(39);
  for (const tags of await visible(page).evaluateAll((els) => els.map((e) => (e as HTMLElement).dataset.tags))) expect(tags).toContain('matcha');
  await expect(page.locator('[data-to-map]')).toHaveAttribute('href', '/fr/carte/?tag=matcha');
  await expect(page.locator('[data-count]')).toHaveText(`${n} cafés`);
  expect(page.url()).toContain('tag=matcha');
});

test('la liste filtre sans carte', async ({ page }) => {
  await page.goto('/fr/explore/');
  await expect(visible(page)).toHaveCount(38);
  await page.locator('label.chip', { hasText: 'Brunch' }).click();
  expect(await visible(page).count()).toBeLessThan(39);
});

test('les URL à facettes portent noindex, pas la page nue', async ({ page }) => {
  await page.goto('/fr/explore/');
  await expect(page.locator('meta[name="robots"]')).toHaveCount(0);
  await page.goto('/fr/explore/?tag=matcha');
  await expect(page.locator('meta[name="robots"]')).toHaveAttribute('content', /noindex/);
  // Sans JS aussi, le filtre serveur s'applique.
  expect(await visible(page).count()).toBeLessThan(39);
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
