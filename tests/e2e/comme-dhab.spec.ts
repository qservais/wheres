import { expect, test, type Page } from '@playwright/test';

// « Comme d’hab ? », phase 2 (issue 190) : une seule adresse au-dessus de la liste d'Explorer, pour un membre qui a une habitude ce jour-là.
// Données fictives (scripts/e2e-prepare.ts) : trois mardis de suite dans le même café. L'heure est figée des deux côtés : le cookie
// `wc_maintenant` pour le rendu du serveur de dev, l'horloge de la page pour le téléphone. Le moteur est prouvé par tests/unit/habitudes.test.ts.
const DHAB = process.env.DHAB_COOKIE, SANS = process.env.PASSPORT_COOKIE;
test.skip(!DHAB || !SANS, 'DHAB_COOKIE ou PASSPORT_COOKIE absent : pas de session locale');

const MARDI = new Date('2026-12-22T10:00:00Z'); // 11 h à Bruxelles
const EXPLORE = '/fr/explore/';
const block = (page: Page) => page.locator('[data-dhab]');

/** Connecte la page et fige l'heure. WebKit n'envoie pas un cookie « Secure » en http : la session y est ajoutée à chaque requête. */
async function membre(page: Page, baseURL: string, session = DHAB!) {
  const { hostname: domain, origin } = new URL(baseURL);
  await page.context().addCookies([{ name: 'wc_maintenant', value: MARDI.toISOString(), domain, path: '/' }]);
  if (page.context().browser()!.browserType().name() !== 'webkit') await page.context().addCookies([{ name: '__Secure-better-auth.session_token', value: session, domain, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  else await page.route((u) => u.origin === origin && /^\/(fr|api)\//.test(u.pathname), async (r) => {
    const jar = (await page.context().cookies(origin)).map((c) => `${c.name}=${c.value}`);
    await r.fulfill({ response: await r.fetch({ headers: { ...r.request().headers(), cookie: [...jar, `__Secure-better-auth.session_token=${session}`].join('; ') } }) });
  });
  await page.clock.setFixedTime(MARDI);
}
test.afterEach(({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }));

test('membre avec une habitude : une adresse, sa raison, son ouverture et « Y aller »', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  await page.goto(EXPLORE);
  await expect(block(page)).toHaveCount(1);
  await expect(block(page).getByRole('heading', { name: 'Comme d’hab ?' })).toBeVisible();
  await expect(block(page).locator('.dhab-why')).toHaveText('3 passages un mardi en trois mois.');
  await expect(block(page).locator('[data-open-status]')).toHaveAttribute('data-open-status', 'open');
  await expect(block(page).locator('.dhab-shut')).toHaveCount(0);
  await expect(block(page).locator('[data-distance]')).toBeHidden(); // aucune distance sans position demandée
  // La suggestion est au-dessus de la liste, qui reste entière.
  const y = (l: ReturnType<Page['locator']>) => l.evaluate((el) => el.getBoundingClientRect().top);
  expect(await y(block(page))).toBeLessThan(await y(page.locator('.toolbar')));
  await expect(block(page).getByRole('button', { name: 'Masquer pour aujourd’hui' })).toBeInViewport(); // 390 × 844 : visible sans défiler
  expect(await page.locator('[data-results] > li:not([hidden])').count()).toBeGreaterThan(10);
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth)).toBe(true);

  await block(page).getByRole('button', { name: 'Y aller' }).click();
  await expect(page.locator('#go-dhab:popover-open a').first()).toBeVisible();
});

test('invité, ou membre sans habitude : Explorer comme aujourd’hui', async ({ page, baseURL, browser }) => {
  const guest = await (await browser.newContext({ baseURL })).newPage();
  const res = await guest.goto(EXPLORE);
  expect(res!.headers()['cache-control']).toBe('public, s-maxage=300');
  await expect(guest.locator('[data-dhab]')).toHaveCount(0);
  await expect(guest.locator('[data-dhab-slot]')).toBeHidden();
  await guest.context().close();

  await membre(page, baseURL!, SANS!);
  const mine = await page.goto(EXPLORE);
  expect(mine!.headers()['cache-control']).toBe('private, no-store');
  await expect(block(page)).toHaveCount(0);
  expect(await page.locator('[data-results] > li:not([hidden])').count()).toBeGreaterThan(10);
});

test('un filtre posé : la suggestion se tait, puis revient', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  await page.goto(`${EXPLORE}?tag=maintenant`);
  await expect(block(page)).toHaveCount(0); // le serveur ne la calcule pas sur une liste filtrée
  await page.goto(EXPLORE);
  await expect(block(page)).toBeVisible();
  await page.getByRole('combobox', { name: 'Chercher un café, une rue ou un quartier' }).fill('zzzz');
  await expect(block(page)).toBeHidden();
  await page.getByRole('combobox', { name: 'Chercher un café, une rue ou un quartier' }).fill('');
  await expect(block(page)).toBeVisible();
});

test('« Masquer pour aujourd’hui » : elle repart par son masque et ne revient pas, ni au rechargement ni au retour sur la liste', async ({ page, baseURL, context }) => {
  await membre(page, baseURL!);
  await page.goto(EXPLORE);
  await expect(block(page)).toBeVisible();
  // La sortie est un masque net (clip-path), jamais un fondu.
  await page.evaluate(() => document.querySelector('[data-dhab]')!.addEventListener('animationstart', (e) => { (window as never as { out: string }).out = (e as AnimationEvent).animationName; }));
  await block(page).getByRole('button', { name: 'Masquer pour aujourd’hui' }).click();
  await expect(block(page)).toHaveCount(0);
  expect(await page.evaluate(() => (window as never as { out: string }).out)).toContain('dhab-out');
  expect((await context.cookies()).find((c) => c.name === 'wc_dhab')).toMatchObject({ value: '2026-12-22', httpOnly: true });

  await page.locator('[data-results] > li:not([hidden]) a.hit').first().click();
  await expect(page).not.toHaveURL(/\/explore\//);
  await page.goBack();
  await expect(page.locator('[data-results]')).toBeVisible();
  await expect(block(page)).toHaveCount(0);
  await page.reload();
  await expect(block(page)).toHaveCount(0);
});

test('retour sur la liste : la suggestion affichée suit ce que le serveur dit maintenant', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  await page.goto(EXPLORE);
  await expect(block(page)).toBeVisible();
  await block(page).locator('a.hit').click();
  await expect(page).not.toHaveURL(/\/explore\//);
  // Pendant qu'il est sur la fiche, la suggestion cesse d'exister côté serveur (ici masquée ; après un tampon, c'est le même chemin).
  expect(await page.evaluate(() => fetch('/api/comme-dhab/', { method: 'POST', body: new FormData(), headers: { accept: 'application/json' } }).then((r) => r.ok))).toBe(true);
  await page.goBack();
  await expect(page.locator('[data-results]')).toBeVisible();
  await expect(block(page)).toHaveCount(0);
});

test('sans JavaScript : le formulaire masque et ramène sur la liste', async ({ browser, baseURL, browserName }) => {
  test.skip(browserName === 'webkit', 'session par cookie Secure : Chromium seulement');
  const page = await (await browser.newContext({ javaScriptEnabled: false, baseURL, viewport: { width: 390, height: 844 } })).newPage();
  const { hostname: domain } = new URL(baseURL!);
  await page.context().addCookies([{ name: 'wc_maintenant', value: MARDI.toISOString(), domain, path: '/' }, { name: '__Secure-better-auth.session_token', value: DHAB!, domain, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await page.goto(EXPLORE);
  await expect(block(page)).toBeVisible();
  await block(page).getByRole('button', { name: 'Masquer pour aujourd’hui' }).click();
  await expect(page).toHaveURL(/\/fr\/explore\/$/);
  await expect(block(page)).toHaveCount(0);
  await page.context().close();
});
