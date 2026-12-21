import { test, expect } from '@playwright/test';

// Scanner de tampon du passeport : caméra refusée (getUserMedia simulé) → import photo proposé, fermeture propre.
// Session locale dans PASSPORT_COOKIE, comme passport-entries.spec.ts.
const cookie = process.env.PASSPORT_COOKIE;
test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale pour le passeport');

test.beforeEach(async ({ context, baseURL }) => {
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await context.addInitScript(() => {
    (window as any).__gum = 0;
    Object.defineProperty(navigator, 'mediaDevices', {
      configurable: true,
      value: { getUserMedia: async () => { (window as any).__gum++; throw new DOMException('refusé', 'NotAllowedError'); } },
    });
  });
});

test('caméra refusée : import photo, réessayer, fermer', async ({ page }) => {
  await page.goto('/fr/passport/');
  const dlg = page.locator('dialog[data-scanner]');
  await expect(dlg).toBeHidden();
  await page.locator('#carnet').getByRole('button', { name: 'Scanner un tampon' }).click();
  await expect(dlg).toBeVisible();
  await expect(dlg.getByRole('status')).toContainText('Caméra refusée');
  await expect(dlg.getByText('Importer une photo')).toBeVisible();
  await expect(dlg.locator('input[type=file][accept="image/*"]')).toHaveCount(1);
  await expect(dlg.getByText('appareil photo de ton téléphone')).toBeVisible();
  await dlg.getByRole('button', { name: 'Réessayer' }).click();
  await expect.poll(() => page.evaluate(() => (window as any).__gum)).toBe(2);
  await dlg.getByRole('button', { name: 'Fermer le scanner' }).click();
  await expect(dlg).toBeHidden();
  expect(page.url()).toMatch(/\/fr\/passport\/$/);
});

test('le CTA est aussi dans le journal', async ({ page }) => {
  await page.goto('/fr/passport/#journal');
  await page.locator('#journal').getByRole('button', { name: 'Scanner un tampon' }).click();
  await expect(page.locator('dialog[data-scanner]')).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(page.locator('dialog[data-scanner]')).toBeHidden();
});
