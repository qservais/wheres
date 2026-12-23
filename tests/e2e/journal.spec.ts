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

  await page.locator('select[name=statut]').selectOption('confirmed');
  await expect(page).toHaveURL(/\?statut=confirmed$/);
  const kept = Number.parseInt((await page.locator('[data-jcount]').textContent())!, 10);
  expect((await ids(page)).length).toBe(Math.min(30, kept));
  await page.locator('[data-jclear]').click();
  await expect(page).toHaveURL(/journal\/$/);
  await expect.poll(() => ids(page)).toEqual(first);
});
