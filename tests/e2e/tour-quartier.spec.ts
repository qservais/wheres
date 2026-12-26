import { expect, test, type Locator, type Page } from '@playwright/test';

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

const back = (page: Page) => page.locator('.dock [data-context-back]');
const mid = async (l: Locator) => { const b = (await l.boundingBox())!; return { x: b.x + b.width / 2, w: b.width, h: b.height }; };

for (const width of [320, 390]) test(`barre du tour à ${width} px : Retour, Carte, tampon, Passeport, Moi ; grain et retour inchangés`, async ({ page }) => {
  await page.setViewportSize({ width, height: 700 });
  await page.goto(QUARTIER);
  await expect(back(page)).toHaveAccessibleName('Retour : Liège');
  await expect(back(page).getByText('Retour')).toBeVisible();
  await expect(page.locator('.dock .tab', { hasText: 'Explorer' })).toBeHidden();
  const stamp = page.getByRole('button', { name: 'Enregistrer un passage' });
  const all = [back(page), page.locator('.dock .tab', { hasText: 'Carte' }), stamp, page.locator('.dock .tab', { hasText: 'Passeport' }), page.locator('.dock .tab', { hasText: 'Moi' })];
  const at = await Promise.all(all.map(mid));
  expect(at.map((a) => a.x)).toEqual(at.map((a) => a.x).sort((a, b) => a - b));
  for (const a of at) { expect(a.w).toBeGreaterThanOrEqual(44); expect(a.h).toBeGreaterThanOrEqual(44); }
  expect(await back(page).evaluate((el) => el.scrollWidth - el.clientWidth)).toBeLessThanOrEqual(0);
  // Un glissé lâché sur la case du retour n'ouvre rien : ni Explorer, qui n'est plus là, ni Carte, sa voisine.
  await page.mouse.move(at[1].x, 700 - 45); await page.mouse.down(); await page.mouse.move(at[0].x, 700 - 45, { steps: 8 }); await page.mouse.up();
  await page.waitForTimeout(700);
  await expect(page).toHaveURL(new RegExp(`${QUARTIER}$`));
  await page.goto(QUARTIER, { waitUntil: 'networkidle' });
  for (let i = 0; i < 3; i++) { await page.mouse.wheel(0, 200); await page.waitForTimeout(150); } // une image qui arrive au même instant n'en avale qu'un
  await expect(page.locator('.dock')).toHaveClass(/is-collapsed/);
  await expect(page.locator('.dock .items')).toHaveJSProperty('inert', true);
  await page.mouse.wheel(0, -60);
  await expect(page.locator('.dock')).not.toHaveClass(/is-collapsed/);
  await stamp.click();
  await expect(page.getByRole('dialog', { name: 'Où es-tu ?' })).toBeVisible();
  await page.keyboard.press('Escape');
  await back(page).click();
  await expect(page).toHaveURL(/\/belgique\/liege\/$/);
  await expect(back(page)).toHaveCount(0);
  await expect(page.locator('.dock .tab', { hasText: 'Explorer' })).toBeVisible();
});

test('tour → fiche → retour : le tour revient à la même position', async ({ page }) => {
  await page.goto(QUARTIER);
  const card = page.locator('.list > li').nth(2).locator('a').first();
  await card.scrollIntoViewIfNeeded();
  await page.evaluate(() => scrollBy(0, 60));
  await page.waitForTimeout(300);
  const y = await page.evaluate(() => scrollY);
  expect(y).toBeGreaterThan(100);
  await card.evaluate((a: HTMLElement) => a.click());
  await expect(page).not.toHaveURL(/quartier/);
  await expect(back(page)).toHaveAccessibleName('Retour : Quartier');
  await back(page).evaluate((a: HTMLElement) => a.click());
  await expect(page).toHaveURL(new RegExp(QUARTIER));
  await expect.poll(() => page.evaluate((v) => Math.abs(scrollY - v), y)).toBeLessThanOrEqual(2);
});
