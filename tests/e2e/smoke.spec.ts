import { test, expect } from '@playwright/test';

test('smoke : /fr/ répond, logo et barre d’onglets basse', async ({ page }) => {
  const res = await page.goto('/fr/');
  expect(res?.status()).toBe(200);

  await expect(page.getByRole('link', { name: "Accueil Where's Coffee?" })).toBeVisible();

  const nav = page.getByRole('navigation', { name: 'Navigation principale' });
  const links = nav.getByRole('link');
  await expect(links).toHaveText([/Explorer/, /Carte/, /Passeport/, /Moi/]);

  const vh = page.viewportSize()!.height;
  for (const link of await links.all()) {
    const box = (await link.boundingBox())!;
    expect(box.height).toBeGreaterThanOrEqual(44);
    expect(box.y + box.height).toBeGreaterThan(vh - 120); // barre en bas de l'écran
  }
});

test('favicon.ico répond ; le manifest démarre sur /fr/ sans redirection et tutoie', async ({ request }) => {
  expect((await request.get('/favicon.ico')).status()).toBe(200);
  const m = await (await request.get('/brand/manifest.webmanifest')).json();
  expect(m.start_url).toBe('/fr/');
  expect((await request.get(m.start_url, { maxRedirects: 0 })).status()).toBe(200);
  expect(m.name).toBe("Where's Coffee?");
  expect(m.description).not.toMatch(/vous|votre|ez\b/i);
});
