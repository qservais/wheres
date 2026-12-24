import { expect, test, type Page } from '@playwright/test';

// Journal par tranches de 30 : « Voir plus », filtres et retour arrière. Session locale dans PASSPORT_COOKIE (compte de plus de 30 passages, scripts/e2e-prepare.ts).
const cookie = process.env.PASSPORT_COOKIE;
test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');

const ids = (page: Page) => page.locator('.visits > li').evaluateAll((xs) => xs.map((x) => x.id));

test('« Voir plus » prolonge la liste sans doublon, l’URL et le retour arrière la retrouvent', async ({ page, context, baseURL }) => {
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await page.goto('/fr/passport/journal/');
  const more = page.locator('[data-jmore]');
  test.skip(!(await more.count()), 'compte local de moins de 31 passages');
  const total = Number.parseInt((await page.locator('[data-jcount]').textContent())!, 10);
  const first = await ids(page);
  expect(first).toHaveLength(30);
  await more.evaluate((a) => (a as HTMLElement).click());
  await expect.poll(async () => (await ids(page)).length).toBe(Math.min(60, total));
  const all = await ids(page);
  expect(new Set(all).size).toBe(all.length);
  expect(all.slice(0, 30)).toEqual(first);
  const months = await page.locator('.month-t').allTextContents();
  expect(new Set(months).size).toBe(months.length);
  await expect(page).toHaveURL(/\?n=60$/);
  await page.locator('.v-name').nth(3).evaluate((a) => (a as HTMLElement).click());
  await page.waitForURL(/\/belgique\//);
  await page.goBack();
  await expect.poll(() => ids(page)).toEqual(all);

  await page.locator('[data-jopen]').click();
  await page.locator('select[name=statut]').selectOption('confirmed');
  await expect(page).toHaveURL(/\?statut=confirmed$/);
  const kept = Number.parseInt((await page.locator('[data-jcount]').textContent())!, 10);
  expect((await ids(page)).length).toBe(Math.min(30, kept));
  await expect(page.locator('[data-jactive]')).toHaveText('1');
  await page.locator('[data-jsubmit]').click(); // le panneau se ferme, la liste est déjà filtrée
  await expect(page.locator('#jr-filtres')).toBeHidden();
  await page.locator('[data-jclear]').click();
  await expect(page).toHaveURL(/journal\/$/);
  await expect.poll(() => ids(page)).toEqual(first);
});

const login = async (context: import('@playwright/test').BrowserContext, baseURL: string) =>
  context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);

test('journal dense : au moins trois passages à l’écran, une seule feuille d’édition, rien ne déborde à 320 px', async ({ page, context, baseURL }) => {
  await login(context, baseURL!);
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/fr/passport/journal/');
  const rows = page.locator('.visits > li');
  test.skip((await rows.count()) < 5, 'compte local de moins de 5 passages');
  const dock = (await page.locator('[data-tabbar] .tabbar').boundingBox())!.y;
  const whole = await rows.evaluateAll((xs, y) => xs.filter((x) => x.getBoundingClientRect().bottom <= y).length, dock);
  expect(whole).toBeGreaterThanOrEqual(3);
  const height = await rows.nth(1).evaluate((x) => x.getBoundingClientRect().height);
  await rows.nth(1).locator('.v-more').click();
  const sheet = page.locator('#edition');
  await expect(sheet).toBeVisible();
  await expect(sheet.locator('[data-e-name]')).toHaveText((await rows.nth(1).locator('.v-name').textContent())!);
  await expect(sheet.locator('form[data-drink]')).toHaveAttribute('action', `/api/visits/${(await rows.nth(1).getAttribute('data-visit'))!}/drink/`);
  expect(await rows.nth(1).evaluate((x) => x.getBoundingClientRect().height)).toBe(height); // la liste ne bouge pas
  await page.keyboard.press('Escape');
  await expect(sheet).toBeHidden();
  await page.setViewportSize({ width: 320, height: 640 });
  for (const path of ['', '?vue=cafes']) {
    await page.goto(`/fr/passport/journal/${path}`);
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
  }
  const label = page.locator('.dock .tab.is-active span');
  expect(await label.evaluate((el) => el.scrollWidth <= el.clientWidth + 1)).toBe(true); // « Passeport » entier, avec le retour à côté
});

test('« Mes cafés » : une carte par adresse, récents puis plus visités, « Voir les passages » filtre sur l’adresse', async ({ page, context, baseURL }) => {
  await login(context, baseURL!);
  await page.goto('/fr/passport/journal/?vue=cafes');
  const cards = page.locator('.album > li');
  const days = await cards.locator('time').evaluateAll((xs) => xs.map((x) => x.getAttribute('datetime')!));
  expect(days).toEqual([...days].sort().reverse());
  await page.getByRole('link', { name: 'Trier : les plus visités' }).click();
  await expect(page).toHaveURL(/tri=visites$/);
  const n = await cards.locator('.go').evaluateAll((xs) => xs.map((x) => Number(/\d+/.exec(x.textContent!)?.[0] ?? 1)));
  expect(n).toEqual([...n].sort((a, b) => b - a));
  const name = await cards.first().locator('.v-name').textContent();
  await cards.first().locator('.go').click();
  await expect(page).toHaveURL(/\?cafe=/);
  await expect(page.locator('[data-jcount]')).toContainText(name!);
  expect(new Set(await page.locator('.visits .v-name').allTextContents())).toEqual(new Set([name]));
});

test('sans JS : la feuille d’édition s’ouvre dans la page, avec la boisson et la date du bon passage', async ({ browser, baseURL }) => {
  const ctx = await browser.newContext({ javaScriptEnabled: false, baseURL });
  await login(ctx, baseURL!);
  const page = await ctx.newPage();
  await page.goto('/fr/passport/journal/');
  const row = page.locator('.visits > li').first(), id = await row.getAttribute('data-visit');
  await row.locator('.v-more').click();
  await expect(page.locator('#edition')).toBeVisible();
  await expect(page.locator('#edition .e-date')).toHaveAttribute('action', `/api/visits/${id}/date/`);
  await ctx.close();
});

test('feuille d’édition : la croix n’a pas d’anneau au doigt, elle en a un au clavier ; la feuille se ferme après sa sortie', async ({ page, context, baseURL }) => {
  await login(context, baseURL!);
  await page.goto('/fr/passport/journal/');
  const more = page.locator('.v-more').first(), sheet = page.locator('#edition'), cross = sheet.locator('.edit-x button');
  test.skip(!(await more.count()), 'compte local sans passage');
  await more.click();
  await expect(sheet).toBeVisible();
  await cross.evaluate((b) => (b as HTMLElement).focus());
  await expect(cross).toHaveCSS('outline-style', 'none');
  await page.keyboard.press('Tab');
  await page.keyboard.press('Shift+Tab');
  await expect(cross).toHaveCSS('outline-style', 'solid');
  await cross.click();
  await expect(sheet).toBeHidden();
  await more.click(); // elle se rouvre après une sortie animée
  await expect(sheet).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(sheet).toBeHidden();
});
