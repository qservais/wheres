import { expect, test } from '@playwright/test';

// Coffee Tour : une page quartier donne l'ordre de marche à tous, et sa progression au membre seulement.
const QUARTIER = '/fr/belgique/liege/quartier/centre-carre/';
const cookie = process.env.PASSPORT_COOKIE;

test('invité : ordre de marche, distances, lien vers la carte filtrée, page partageable en cache', async ({ page }) => {
  const res = await page.goto(QUARTIER);
  expect(res!.headers()['cache-control']).toContain('public');
  const n = await page.locator('.list > li').count();
  await expect(page.locator('.fact .note').first()).toHaveText('Départ du tour');
  await expect(page.locator('.fact .note').nth(1)).toHaveText(/^À .+ de l’adresse 1$/);
  await expect(page.locator('.tour progress, .seen')).toHaveCount(0);
  await page.locator('.tour .btn').click();
  await expect(page).toHaveURL(/\/fr\/carte\/\?q=/);
  await expect(page.locator('li[data-id]:not([hidden])')).toHaveCount(n);
});

test('membre : sa progression, sur une réponse privée', async ({ page, context, baseURL }) => {
  test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  const res = await page.goto(QUARTIER);
  expect(res!.headers()['cache-control']).toBe('private, no-store');
  const bar = page.locator('.tour progress');
  await expect(bar).toHaveAttribute('max', String(await page.locator('.list > li').count()));
  await expect(bar).toHaveAttribute('value', String(await page.locator('.seen').count()));
});

test('membre sur le web : pas de « Commencer », réservé à l’app iPhone', async ({ page, context, baseURL }) => {
  test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await page.goto(QUARTIER);
  await expect(page.locator('[data-coffee-tour]')).toBeHidden();
});

test('retour dans la barre du bas : la ville en arrivée directe, l’écran quitté sinon', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto(QUARTIER);
  const back = page.locator('.dock [data-context-back]');
  await expect(back).toHaveAccessibleName('Retour : Liège');
  await back.click();
  await expect(page).toHaveURL(/\/belgique\/liege\/$/);
  await expect(page.locator('.dock [data-context-back]')).toHaveCount(0);
});
