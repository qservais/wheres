import { test, expect, type BrowserContext } from '@playwright/test';

// Moi : la mention sous le pseudo mène à la page publique, ou aux réglages si le profil est privé. Troisième membre de scripts/e2e-prepare.ts.
const cookie = process.env.YEAR_EMPTY_COOKIE;
test.skip(!cookie, 'YEAR_EMPTY_COOKIE absent : pas de session locale');
const as = (context: BrowserContext, baseURL: string, value: string) =>
  context.addCookies([{ name: '__Secure-better-auth.session_token', value, domain: new URL(baseURL).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);

test('« Profil privé » ouvre les réglages, « Profil public » ouvre la page membre', async ({ page, context, baseURL }) => {
  await as(context, baseURL!, cookie!);
  const setPublic = async (on: boolean) => {
    await page.goto('/fr/profil/parametres/#public');
    await page.locator('#public input[type=checkbox][name=profilePublic]').setChecked(on, { force: true });
    await page.locator('#public button[type=submit]').click();
    await expect(page.locator('#public [role=status].msg')).toBeVisible();
    await page.goto('/fr/profil/');
  };
  await setPublic(false);
  await page.getByRole('link', { name: 'Profil privé' }).click();
  await expect(page).toHaveURL(/\/fr\/profil\/parametres\/#public$/);
  await expect(page.locator('#public')).toBeInViewport();

  await setPublic(true);
  const link = page.getByRole('link', { name: 'Profil public' });
  expect((await link.boundingBox())!.height).toBeGreaterThanOrEqual(44);
  await link.click();
  await expect(page).toHaveURL(/\/fr\/membres\/membre-0\/$/);
  await expect(page.getByRole('heading', { level: 1 })).toContainText('membre-0');
  await setPublic(false);
});
