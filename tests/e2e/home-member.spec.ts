import { test, expect } from '@playwright/test';

// Accueil d'un membre : sa progression tient en un seul rappel sous la une, jamais en cache public. Session locale dans PASSPORT_COOKIE.
const cookie = process.env.PASSPORT_COOKIE;
test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');
test.beforeEach(async ({ context, baseURL }) => {
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
});

test('rappel : l’objectif le plus proche et le chemin pour y aller ; la présentation du guide a disparu', async ({ page }) => {
  const res = await page.goto('/fr/');
  expect(res?.headers()['cache-control']).toBe('private, no-store');
  const rappel = page.locator('.rappel');
  await expect(rappel).toHaveCount(1);
  await expect(rappel.getByRole('heading')).toHaveText(/^(Encore (un café !|\d+ cafés)|Un bon t’attend|Ton premier tampon)$/);
  const lien = rappel.getByRole('link');
  await expect(lien).toHaveAttribute('href', /^\/fr\//);
  expect((await page.request.get((await lien.getAttribute('href'))!)).status()).toBe(200);
  for (const sel of ['.mag-lead', '.preuve']) await expect(page.locator(sel)).toHaveCount(0);
  expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
});

test('« Je suis sur place » reste à un geste : le tampon de la barre au téléphone', async ({ page }) => {
  test.skip(page.viewportSize()!.width >= 1024, 'pas de barre du bas sur ordinateur');
  await page.goto('/fr/');
  await page.locator('[data-tabbar] [data-stamp]').click();
  await expect(page.locator('dialog[open], [popover]:popover-open').first()).toBeVisible();
});
