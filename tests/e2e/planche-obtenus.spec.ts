import { test, expect, type BrowserContext } from '@playwright/test';

// Planche : les stickers de partenaire et de la boutique sont avec les obtenus, avant « À gagner ».
// Premier membre de scripts/e2e-prepare.ts : un partenaire et deux de la boutique, dont Solo ; troisième : aucun.
const WITH = process.env.PASSPORT_COOKIE, WITHOUT = process.env.YEAR_EMPTY_COOKIE;
test.skip(!WITH || !WITHOUT, 'PASSPORT_COOKIE ou YEAR_EMPTY_COOKIE absent : pas de session locale');
const as = (context: BrowserContext, baseURL: string, value: string) =>
  context.addCookies([{ name: '__Secure-better-auth.session_token', value, domain: new URL(baseURL).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);

test('achetés et partenaires : juste sous « Obtenus », avant « À gagner »', async ({ page, context, baseURL }) => {
  await as(context, baseURL!, WITH!);
  await page.goto('/fr/passport/planche/');
  const heads = (await page.locator('#planche').locator('h2, h3').allTextContents()).map((h) => h.trim());
  expect(heads.slice(0, 4)).toEqual(['Obtenus', 'Partenaires 1', 'Boutique 2', 'À gagner']);
  // Une pièce de la série du mois se consulte comme les autres : son dessin, dans « Boutique ».
  await expect(page.locator('#planche img[src="/brand/stickers/premium/premium-solo.svg"]')).toBeVisible();
  await expect(page.locator('#partenaires')).toHaveCount(1);
});

test('rien d’acheté : les invitations restent en bas, après « À gagner »', async ({ page, context, baseURL }) => {
  await as(context, baseURL!, WITHOUT!);
  await page.goto('/fr/passport/planche/');
  expect(await page.locator('#planche h2').allTextContents()).toEqual(['Obtenus', 'À gagner', 'Partenaires', 'Boutique']);
  await expect(page.getByText('Aucun sticker collé pour l’instant')).toBeVisible();
});

// Retour de test du build 37 : un sticker secret obtenu s'ouvre dans la même feuille de détail que les autres, plus de texte déplié sous le nom.
test('sticker secret obtenu : il ouvre la feuille de détail, avec son explication et sa date', async ({ page, context, baseURL }) => {
  await as(context, baseURL!, WITH!);
  await page.goto('/fr/passport/planche/?filtre=obtenus');
  const secret = page.locator('#planche button.secret').first();
  await expect(secret).toBeVisible();
  await expect(page.locator('#planche details')).toHaveCount(0);
  expect((await secret.boundingBox())!.height).toBeGreaterThanOrEqual(44);
  const name = (await secret.getAttribute('data-name'))!, cond = (await secret.getAttribute('data-cond'))!;
  expect(cond.length).toBeGreaterThan(0);
  await expect(page.getByText(cond)).toHaveCount(0); // l'explication n'est plus écrite sur la planche
  await secret.click();
  const sheet = page.locator('dialog.sd[open]');
  await expect(sheet.locator('.sd-t')).toHaveText(name);
  await expect(sheet.locator('.sd-cond')).toHaveText(cond);
  await expect(sheet.locator('.sd-st')).toContainText('Obtenu le');
  await expect(sheet.locator('.sd-art img')).toBeVisible();
  await expect(sheet.locator('.sd-prog')).toBeHidden();
  await page.screenshot({ path: `test-results/planche-secret-${test.info().project.name}.png` });
  await sheet.getByRole('button', { name: 'Fermer' }).click();
  await expect(page.locator('dialog.sd[open]')).toHaveCount(0);
});
