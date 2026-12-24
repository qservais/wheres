import { SCANNER } from '../../src/lib/features';
import { test, expect } from '@playwright/test';

// Accueil d'un membre : bandeau de reprise sous le titre, jamais en cache public. Session locale dans PASSPORT_COOKIE.
const cookie = process.env.PASSPORT_COOKIE;
test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');

test.beforeEach(async ({ context, baseURL }) => {
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
});

test('bandeau de reprise : progression de la ville, scanner, à la place de la présentation', async ({ page }) => {
  const res = await page.goto('/fr/');
  expect(res?.headers()['cache-control']).toBe('private, no-store');
  const strip = page.locator('[data-resume]');
  await expect(strip.locator('.pg-label')).toHaveText(/^Liège\d+ \/ \d+$/);
  // Un objectif entamé pointe vers les cafés qui le font avancer ; sans visite, le gain du premier tampon.
  await expect(strip.locator('.rs-reach[href^="/fr/"], .rs-first')).toHaveCount(1);
  const scan = strip.getByRole('button', { name: SCANNER ? 'Scanner un tampon' : 'Je suis sur place' });
  expect((await scan.boundingBox())!.height).toBeGreaterThanOrEqual(44);
  await scan.click();
  await expect(page.locator('dialog[open]')).toBeVisible();
  for (const sel of ['.hero .lede', '.hero .trust', '.how']) await expect(page.locator(sel)).toHaveCount(0);
  expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
});
