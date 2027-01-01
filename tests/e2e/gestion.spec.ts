import { test, expect, type APIRequestContext, type Browser } from '@playwright/test';

// Espace de gestion : invisible aux membres, et le parcours complet d'une proposition. ADMIN_COOKIE propose et décide : une validation donne un sticker, que les autres tests ne doivent pas trouver.
const member = process.env.PASSPORT_COOKIE, admin = process.env.ADMIN_COOKIE;
const LIST = '/fr/profil/gestion/contributions/';
const as = async (browser: Browser, baseURL: string, value: string, viewport = { width: 375, height: 812 }) => {
  const ctx = await browser.newContext({ baseURL, viewport });
  await ctx.addCookies([{ name: '__Secure-better-auth.session_token', value, domain: new URL(baseURL).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  return ctx;
};
const shot = async (page: import('@playwright/test').Page, name: string) => { if (process.env.SHOTS) { await page.waitForTimeout(450); await page.screenshot({ path: `${process.env.SHOTS}/${name}.png`, fullPage: true }); } };
const suggest = async (api: APIRequestContext, origin: string, cafe: string, f: Record<string, string>) => {
  const res = await api.post('/api/contributions/', { headers: { origin, accept: 'application/json' }, multipart: { cafeId: cafe, cle: crypto.randomUUID(), ...f } });
  expect(res.status(), await res.text()).toBe(201);
  return ((await res.json()) as { id: string }).id;
};

test('un invité passe par la connexion, un membre ne voit rien', async ({ browser, baseURL, request }) => {
  const guest = await request.get(LIST, { maxRedirects: 0 });
  expect([guest.status(), guest.headers().location]).toEqual([303, expect.stringContaining('/fr/connexion/')]);
  test.skip(!member, 'PASSPORT_COOKIE absent');
  const ctx = await as(browser, baseURL!, member!);
  for (const p of ['/fr/profil/gestion/', LIST, `${LIST}abc/`, '/fr/profil/gestion/selections/', '/fr/profil/gestion/selections/nouvelle/', '/fr/profil/gestion/historique/', '/api/gestion/photo/abc/']) expect((await ctx.request.get(p, { maxRedirects: 0 })).status(), p).toBe(404);
  const page = await ctx.newPage();
  await page.goto('/fr/profil/?onglet=club');
  await expect(page.getByRole('link', { name: /Mes contributions/ })).toBeVisible();
  await expect(page.locator('a[href*="gestion"]')).toHaveCount(0);
  await ctx.close();
});

test('de Moi à la décision : comparer, corriger, annuler, retrouver l’historique', async ({ browser, baseURL }) => {
  test.skip(!admin, 'ADMIN_COOKIE absent');
  const a = await as(browser, baseURL!, admin!), page = await a.newPage();
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  const fiche = await (await a.request.get('/fr/belgique/liege/cafes-ubuntu/')).text();
  const cafe = /contribuer\/\?cafe=(\w+)/.exec(fiche)![1];
  const id = await suggest(a.request, baseURL!, cafe, { type: 'hours', jour: '1', j1: 'open', 'j1-o1': '06:15', 'j1-c1': '16:00' });
  try {
    await page.goto('/fr/profil/');
    await page.getByRole('link', { name: /^Club/ }).click();
    await page.locator('a[href="/fr/profil/gestion/"]').click();
    await expect(page).toHaveURL(/\/profil\/gestion\/$/);
    await expect(page.locator('.gst-home a')).toHaveCount(3);
    await page.locator(`.gst-home a[href="${LIST}"]`).click();
    await expect(page).toHaveURL(new RegExp(LIST));
    await shot(page, '1-liste');
    await page.locator('select[name=type]').selectOption('hours');
    await expect(page).toHaveURL(/type=hours/);
    await page.locator(`a[href="${LIST}${id}/"]`).click();
    await expect(page.locator('.gst-cmp .diff')).toContainText(/6\s?h\s?15–16\s?h$/);
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
    for (const x of await page.locator('.gst-do summary').all()) expect((await x.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await shot(page, '2-proposition');
    await page.locator('summary', { hasText: 'Corriger' }).click();
    await page.locator('input[name="j1-o1"]').fill('630');
    await page.locator('details[open] input[name=source]').fill('Test, appelé ce matin');
    await shot(page, '3-correction');
    await page.getByRole('button', { name: 'Valider la correction' }).click();
    await expect(page.locator('.msg.ok')).toContainText('Validé');
    await expect(page.locator('.gst-cmp')).toContainText(/6\s?h\s?30/);
    await shot(page, '4-validee');
    await page.locator('summary', { hasText: 'Annuler' }).click();
    await page.getByRole('button', { name: 'Annuler la validation' }).click();
    await expect(page.locator('.msg.ok')).toContainText('Annulé');
    await page.getByRole('link', { name: 'Historique' }).click();
    await expect(page.locator(`.gst-log a[href="${LIST}${id}/"]`).first()).toContainText('Annulée'); // les sélections y sont aussi
    await shot(page, '5-historique');
    // La décision se lit dès l'ouverture de Moi, sans passer par Club.
    await page.goto('/fr/profil/');
    await expect(page.locator('main [data-news]')).toHaveAttribute('href', '/fr/profil/contributions/');
    expect(errors).toEqual([]);
  } finally { await a.close(); }
});
