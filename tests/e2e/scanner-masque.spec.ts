import { expect, test } from '@playwright/test';
import { SCANNER } from '../../src/lib/features';

// Scanner mis de côté : plus aucun QR ni caméra à l'écran, « Je suis sur place » reste et part au premier toucher.
const cookie = process.env.PASSPORT_COOKIE;
test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');
test.skip(SCANNER, 'scanner allumé : qr-scanner.spec.ts');

test('scanner masqué : ni bouton QR ni caméra, « Je suis sur place » cherche aussitôt', async ({ page, context, baseURL }) => {
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await context.grantPermissions(['geolocation']);
  await context.setGeolocation({ latitude: 0, longitude: 0, accuracy: 10 });
  await page.addInitScript(() => {
    (window as any).__gum = 0;
    Object.defineProperty(navigator, 'mediaDevices', { configurable: true, value: { getUserMedia: async () => { (window as any).__gum++; throw new Error(); } } });
  });
  for (const path of ['/fr/', '/fr/passport/']) {
    await page.goto(path);
    await expect(page.locator('header [data-scan-open]')).toHaveCount(0);
    await expect(page.getByText(/scanne/i).filter({ visible: true })).toHaveCount(0);
  }
  // Au téléphone, le tampon de la barre ouvre « Où es-tu ? » ; une tablette couchée n'a pas cette barre, le passeport y porte le bouton.
  await expect(page.locator('main .sur-place')).toBeHidden();
  await page.setViewportSize({ width: 1180, height: 820 });
  await page.locator('main').getByRole('button', { name: 'Je suis sur place' }).click();
  const dlg = page.locator('dialog[data-scanner]');
  await expect(dlg.getByRole('status')).toContainText('Aucun café à portée');
  await expect(dlg.getByText(/QR|photo/).filter({ visible: true })).toHaveCount(0);
  await expect(dlg.locator('.qs-view')).toBeHidden();
  expect(await page.evaluate(() => (window as any).__gum)).toBe(0);
  await dlg.getByRole('button', { name: 'Fermer' }).click();
  await expect(dlg).toBeHidden();
});
