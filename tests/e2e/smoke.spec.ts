import { test, expect } from '@playwright/test';

test('smoke : /fr/ répond, logo et barre d’onglets basse', async ({ page }) => {
  const res = await page.goto('/fr/');
  expect(res?.status()).toBe(200);

  await expect(page.getByRole('img', { name: "Where's Coffee?" }).first()).toBeAttached();

  const nav = page.getByRole('navigation', { name: 'Navigation principale' });
  const links = nav.getByRole('link');
  await expect(links).toHaveText([/Explorer/, /Carte/, /Passeport/, /Profil/]);

  const vh = page.viewportSize()!.height;
  for (const link of await links.all()) {
    const box = (await link.boundingBox())!;
    expect(box.height).toBeGreaterThanOrEqual(44);
    expect(box.y + box.height).toBeGreaterThan(vh - 120); // barre en bas de l'écran
  }
});
