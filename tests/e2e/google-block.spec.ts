import { test, expect } from '@playwright/test';

// Review Focus 4 : Google indisponible → la fiche reste complète et affiche « Horaires Google indisponibles ».
const isGoogle = (url: string) => /googleapis\.com|gstatic\.com|google\.com\/maps/.test(url);

test('aucun script Google avant le tap ; clé refusée → message de repli', async ({ page }) => {
  const googleRequests: string[] = [];
  page.on('request', (r) => { if (isGoogle(r.url())) googleRequests.push(r.url()); });
  // Simule une clé invalide / Google coupé sans appel réel.
  await page.route((u) => isGoogle(u.toString()), (route) => route.fulfill({ status: 403, body: 'forbidden' }));

  await page.goto('/dev/google-block/?place=ChIJ_inconnu_0000');
  await expect(page.locator('[data-our-data]')).toHaveText(/Rue du Palais 2/);
  const button = page.getByRole('button', { name: 'Voir les horaires Google' });
  await expect(button).toBeVisible();
  expect((await button.boundingBox())!.height).toBeGreaterThanOrEqual(44);
  expect(googleRequests).toEqual([]);

  await button.click();
  await expect(page.getByText('Horaires Google indisponibles')).toBeVisible();
  expect(googleRequests.length).toBeGreaterThan(0);
  await expect(page.locator('[data-our-data]')).toHaveText(/Rue du Palais 2/);
});

test('sans Place ID : pas de bloc Google, aucun appel Google', async ({ page }) => {
  const googleRequests: string[] = [];
  page.on('request', (r) => { if (isGoogle(r.url())) googleRequests.push(r.url()); });
  await page.goto('/dev/google-block/');
  await expect(page.locator('[data-our-data]')).toHaveText(/Rue du Palais 2/);
  await expect(page.locator('[data-gplace]')).toHaveCount(0);
  await expect(page.getByRole('button', { name: 'Voir les horaires Google' })).toHaveCount(0);
  expect(googleRequests).toEqual([]);
});
