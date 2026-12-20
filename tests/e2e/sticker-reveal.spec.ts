import { test, expect } from '@playwright/test';

// Page connectée : session locale (cookie Better Auth signé) du compte de test, dans REVEAL_COOKIE.
const cookie = process.env.REVEAL_COOKIE;
test.skip(!cookie, 'REVEAL_COOKIE absent : pas de session locale');

test.beforeEach(async ({ context, baseURL }) => {
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
});

const URL_TIMBRES = '/fr/profil/?timbres=premier-tampon,new-city';

test('?timbres= : les stickers se révèlent un par un, puis le paramètre quitte l’URL', async ({ page }) => {
  await page.goto(URL_TIMBRES);
  const dlg = page.locator('dialog[data-sticker-reveal]');
  await expect(dlg).toBeVisible();
  await expect(dlg.locator('[data-rv-count]')).toHaveText('1 / 2');
  await expect(dlg.getByRole('heading')).toHaveText('Premier tampon');
  await expect(page.getByRole('button', { name: 'Continuer' })).toBeFocused();
  await dlg.locator('[data-rv-art]').click();
  await expect(dlg.locator('[data-rv-count]')).toHaveText('2 / 2');
  await page.getByRole('button', { name: 'Continuer' }).click();
  await expect(dlg).toBeHidden();
  expect(new URL(page.url()).searchParams.has('timbres')).toBe(false);
});

test.describe('mouvement réduit', () => {
  test.use({ reducedMotion: 'reduce' });
  test('aucune transformation du sticker', async ({ page }) => {
    await page.goto(URL_TIMBRES);
    const art = page.locator('[data-rv-art]');
    await expect(art).toBeVisible();
    await page.waitForTimeout(1000);
    expect(await art.evaluate((el) => getComputedStyle(el).transform)).toBe('none');
    await page.keyboard.press('Escape');
    await expect(page.locator('dialog[data-sticker-reveal]')).toBeHidden();
  });
});
