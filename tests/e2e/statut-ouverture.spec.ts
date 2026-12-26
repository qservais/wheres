import { expect, test, type Page } from '@playwright/test';

// La même adresse dit la même chose sur Explorer, la carte, le Coffee Tour et À visiter : un seul calcul (lib/open-status), une seule ligne (OpenLine).
const QUARTIER = '/fr/belgique/liege/quartier/centre-carre/';
const MARDI = new Date('2026-12-22T14:40:00Z'); // 15 h 40 à Bruxelles
const HOURS = JSON.stringify({ h: [[1, '10:00', '15:00'], [1, '16:00', '19:00']], x: [] });
const line = (page: Page, slug: string) => page.locator(`li:has(a[href$="/${slug}/"]) [data-open-status]`);
const read = async (page: Page, slug: string) => { const l = line(page, slug); return { state: await l.getAttribute('data-open-status'), text: await l.innerText() }; };

test('invité : le Tour, la carte et Explorer disent la même chose, adresse par adresse', async ({ page }) => {
  await page.clock.setFixedTime(MARDI); // heure figée : « Ferme dans 20 min » ne devient pas 19 entre deux écrans
  await page.goto(QUARTIER);
  const steps = page.locator('[data-open-list] > li');
  await expect(steps.locator('[data-open-status]')).toHaveCount(await steps.count());
  const order = await steps.locator('.hit').evaluateAll((l) => l.map((a) => a.getAttribute('href')!.split('/').at(-2)!));
  const tour = Object.fromEntries(await Promise.all(order.map(async (s) => [s, await read(page, s)])));

  await page.goto('/fr/carte/');
  const cards = page.locator('[data-ribbon] > li');
  await expect(cards.locator('[data-open-status]')).toHaveCount(await cards.count());
  for (const s of order) expect(await read(page, s), `carte : ${s}`).toEqual(tour[s]);

  // Explorer regroupe les adresses d'une même maison : on compare celles qui ont leur propre ligne.
  await page.goto('/fr/explore/');
  let compared = 0;
  for (const s of order) if (await page.locator(`[data-results] > li[data-slug="${s}"]:not([data-group])`).count()) { expect(await read(page, s), `Explorer : ${s}`).toEqual(tour[s]); compared++; }
  expect(compared).toBeGreaterThan(0);
});

for (const [name, url, list] of [['Coffee Tour', QUARTIER, '[data-open-list]'], ['carte', '/fr/carte/', '[data-ribbon]']] as const) {
  test(`${name} : pause de midi, fermeture proche et fermeture suivies sans recharger, sans saut ni changement d’ordre`, async ({ page }) => {
    await page.clock.install({ time: MARDI });
    await page.goto(url);
    const items = page.locator(`${list} > li`);
    const hrefs = () => items.locator('a[href*="/belgique/"]').evaluateAll((l) => l.map((a) => a.getAttribute('href')));
    const before = await hrefs();
    await page.evaluate(([sel, h]) => { document.querySelector<HTMLElement>(`${sel} > li[data-hours]`)!.dataset.hours = h; }, [list, HOURS]);
    const status = page.locator(`${list} > li[data-hours] [data-open-status]`).first();
    await page.clock.runFor(61_000);
    await expect(status).toHaveText(/Fermé · Rouvre à 16\sh/);
    await expect(status).toHaveAttribute('data-open-status', 'closed');
    // Liste déplacée d'abord : une actualisation ne la ramène pas au début.
    await page.evaluate((sel) => { scrollTo(0, 600); document.querySelector(sel)!.scrollLeft = 900; }, list);
    await page.waitForTimeout(700); // l'aimantation du ruban se pose
    const pos = () => page.evaluate((sel) => [scrollY, document.querySelector(sel)!.scrollLeft], list);
    const at = await pos();
    expect(at[0] + at[1]).toBeGreaterThan(0);
    await page.clock.runFor(19 * 60_000);
    await expect(status).toHaveText(/Ouvert jusqu’à 19\sh/);
    await page.clock.runFor(150 * 60_000);
    await expect(status).toHaveAttribute('data-open-status', 'soon');
    await expect(status).toHaveText(/Ferme dans \d+ min/); // lisible sans la couleur
    expect(await pos()).toEqual(at);
    expect(await hrefs()).toEqual(before);
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
  });
}

test('jour férié non confirmé : « Horaires à confirmer » sur le Tour comme sur la carte, jamais « ouvert »', async ({ page }) => {
  await page.clock.setFixedTime(new Date('2026-12-25T10:00:00Z'));
  await page.goto(QUARTIER);
  const unsure = await page.locator('[data-open-list] > li:has([data-open-status="unsure"]) .hit').first().getAttribute('href');
  expect(unsure).toBeTruthy();
  const slug = unsure!.split('/').at(-2)!;
  await expect(line(page, slug)).toHaveText('Horaires à confirmer');
  await page.goto('/fr/carte/');
  await expect(line(page, slug)).toHaveText('Horaires à confirmer');
});

test('À visiter : statut sous chaque adresse du guide, une adresse fermée définitivement reste, sans ligne d’ouverture', async ({ page, context, baseURL }) => {
  const cookie = process.env.BONS_COOKIE;
  test.skip(!cookie, 'BONS_COOKIE absent : pas de session locale');
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await page.clock.install({ time: MARDI });
  await page.goto('/fr/favorites/');
  const rows = page.locator('[data-fav-list] > li');
  await expect(rows).toHaveCount(2);
  const shut = rows.filter({ has: page.locator('a[href$="/le-mog-coffee/"]') });
  await expect(shut.locator('[data-open-status]')).toHaveCount(0);
  await expect(shut.locator('.warn')).toHaveText('Fermé');
  const live = rows.filter({ has: page.locator('[data-open-status]') });
  await expect(live).toHaveCount(1);
  await expect(live.locator('.status')).toBeVisible(); // la progression personnelle reste
  const slug = (await live.locator('.hit').getAttribute('href'))!.split('/').at(-2)!;
  const here = await read(page, slug);
  await page.goto('/fr/carte/'); // dans la même minute
  expect(await read(page, slug)).toEqual(here);
  // Tenu à jour : horaires choisis, la ligne suit l'heure.
  await page.goto('/fr/favorites/');
  await live.evaluate((li, h) => { (li as HTMLElement).dataset.hours = h; }, HOURS);
  await page.clock.runFor(61_000);
  await expect(live.locator('[data-open-status]')).toHaveText(/Fermé · Rouvre à 16\sh/);
});
