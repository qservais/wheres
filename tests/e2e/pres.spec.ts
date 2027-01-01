import { expect, test, type Page } from '@playwright/test';

// « À deux pas », phase 6 (issue 194) : après « Autour de moi », une adresse « À visiter » ou un bon à utiliser à moins de 300 m, ouverte pour sûr.
// Données fictives (scripts/e2e-prepare.ts) : le membre des bons a un bon à utiliser dans un café et une adresse à visiter. Positions inventées autour d'eux.
// L'heure est figée des deux côtés, comme dans comme-dhab.spec.ts. Le choix est prouvé par tests/unit/pres.test.ts.
const BONS = process.env.BONS_COOKIE;
test.skip(!BONS, 'BONS_COOKIE absent : pas de session locale');

const MARDI = new Date('2026-12-22T10:00:00Z'); // 11 h à Bruxelles
const EXPLORE = '/fr/explore/';
const line = (page: Page) => page.locator('[data-pres]');
type Pres = { name: string; lat: number; lon: number; bon: boolean; hours: { h: unknown[] } };

async function membre(page: Page, baseURL: string) {
  const { hostname: domain, origin } = new URL(baseURL);
  await page.context().addCookies([{ name: 'wc_maintenant', value: MARDI.toISOString(), domain, path: '/' }]);
  if (page.context().browser()!.browserType().name() !== 'webkit') await page.context().addCookies([{ name: '__Secure-better-auth.session_token', value: BONS!, domain, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  else await page.route((u) => u.origin === origin && /^\/(fr|api)\//.test(u.pathname), async (r) => {
    const jar = (await page.context().cookies(origin)).map((c) => `${c.name}=${c.value}`);
    await r.fulfill({ response: await r.fetch({ headers: { ...r.request().headers(), cookie: [...jar, `__Secure-better-auth.session_token=${BONS}`].join('; ') } }) });
  });
  await page.clock.setFixedTime(MARDI);
  await page.context().grantPermissions(['geolocation']);
}
test.afterEach(({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }));
const list = async (page: Page) => JSON.parse((await line(page).getAttribute('data-pres'))!) as Pres[];
/** Se place à 60 m au nord du point (ou exactement dessus), puis « Autour de moi ». */
async function near(page: Page, at: { lat: number; lon: number }, north = 60) {
  await page.context().setGeolocation({ latitude: at.lat + north / 111_195, longitude: at.lon });
  await page.locator('[data-near]').click();
  await expect(page.locator('[data-near]')).not.toHaveAttribute('aria-busy', 'true');
  await expect(page.locator('[data-near-label]')).toHaveText('Trié par distance');
}

test('près d’un café où il a un bon : la ligne le dit, rien avant la position, rien quand elle a vieilli', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  const res = await page.goto(EXPLORE);
  expect(res!.headers()['cache-control']).toBe('private, no-store');
  await expect(line(page)).toBeHidden(); // aucune position demandée : rien
  const bon = (await list(page)).find((p) => p.bon)!;
  expect(bon).toBeTruthy();

  // La position n'est ni dans l'adresse, ni envoyée : rien ne part au clic qui la porte, GET compris.
  const sent: string[] = [];
  page.on('request', (r) => { if (new URL(r.url()).origin === new URL(baseURL!).origin) sent.push(`${r.method()} ${r.url()} ${r.postData() ?? ''}`); });
  await near(page, bon);
  await expect(line(page)).toBeVisible();
  await expect(line(page)).toHaveText(`À deux pas, à 60 m\u00a0: ${bon.name}. Tu as un bon à y utiliser. Voir mes bons`);
  await expect(line(page).getByRole('link', { name: 'Voir mes bons' })).toHaveAttribute('href', '/fr/passport/portefeuille/');
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth)).toBe(true);
  await page.screenshot({ path: `test-results/pres-${page.viewportSize()!.width}.png` });

  expect(page.url()).not.toMatch(/lat|lon|5\.\d{3}/);
  // Six minutes plus tard, la position lue ne vaut plus : la ligne s'en va à la minute suivante, sans rien redemander.
  await page.clock.setFixedTime(new Date(+MARDI + 6 * 60_000));
  await page.locator('[data-explore]').evaluate((el) => el.dispatchEvent(new Event('wc:tick')));
  await expect(line(page)).toBeHidden();
  expect(sent.filter((u) => /50\.6\d|5\.5[67]\d/.test(u))).toEqual([]);
  expect(sent.filter((u) => !u.startsWith('GET ') && !u.includes('/api/comme-dhab/'))).toEqual([]);
});

test('à 5 km de tout : le tri par distance, et rien d’autre', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  await page.goto(EXPLORE);
  const bon = (await list(page)).find((p) => p.bon)!;
  await near(page, { lat: bon.lat + 0.05, lon: bon.lon });
  await expect(line(page)).toBeHidden();
});

test('près d’une adresse à visiter : rien tant que ses horaires sont inconnus, « dans tes adresses à visiter » quand elle est ouverte pour sûr', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  await page.goto(EXPLORE);
  const all = await list(page), saved = all.find((p) => !p.bon)!, bon = all.find((p) => p.bon)!;
  expect(saved).toBeTruthy(); // le serveur envoie bien ses « À visiter »
  // Le café du bon est à moins de 300 m de cette adresse et passerait devant : on se place de l'autre côté, à 350 m de lui.
  const d = Math.hypot((saved.lat - bon.lat) * 111_195, (saved.lon - bon.lon) * 111_195 * Math.cos((saved.lat * Math.PI) / 180)), k = (350 - d) / d;
  expect(d).toBeGreaterThan(60);
  await near(page, { lat: saved.lat + (saved.lat - bon.lat) * k, lon: saved.lon + (saved.lon - bon.lon) * k }, 0);
  // Dans les données fictives, cette adresse n'a pas d'horaires : pas d'ouverture sûre, donc rien.
  expect(saved.hours.h).toEqual([]);
  await expect(line(page)).toBeHidden();
  // La même adresse avec des horaires connus (ceux du café voisin, posés ici dans la page) : elle est signalée.
  await line(page).evaluate((el, list) => { (el as HTMLElement).dataset.pres = JSON.stringify(list); }, [{ ...saved, hours: bon.hours }]);
  await page.locator('[data-explore]').evaluate((el) => el.dispatchEvent(new Event('wc:tick')));
  await expect(line(page)).toBeVisible();
  await expect(line(page)).toContainText(`${saved.name}, dans tes adresses à visiter.`);
  await expect(line(page).getByRole('link', { name: saved.name })).toHaveAttribute('href', /\/fr\/belgique\/liege\/.+\/$/);
  await expect(line(page).getByRole('link')).toHaveCount(1);
});

test('réglage coupé dans Paramètres : plus aucune adresse n’arrive sur le téléphone ; rallumé, elles reviennent', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  await page.goto('/fr/profil/parametres/');
  await page.locator('#a-deux-pas .track').click();
  await page.getByRole('button', { name: 'Enregistrer les préférences' }).click();
  await expect(page.getByText('Préférences enregistrées.')).toBeVisible(); // l'enregistrement est fini avant de quitter la page
  await expect(page.locator('input[type=checkbox][name=pres]')).not.toBeChecked();
  await page.goto(EXPLORE);
  expect(await list(page)).toEqual([]);
  await near(page, { lat: 50.6433, lon: 5.5718 });
  await expect(line(page)).toBeHidden();

  await page.goto('/fr/profil/parametres/');
  await page.locator('#a-deux-pas .track').click();
  await page.getByRole('button', { name: 'Enregistrer les préférences' }).click();
  await expect(page.getByText('Préférences enregistrées.')).toBeVisible(); // l'enregistrement est fini avant de quitter la page
  await page.goto(EXPLORE);
  expect((await list(page)).length).toBeGreaterThan(0);
});

test('retour sur Explorer gardé en mémoire : le routeur y reporte la liste du moment, vide une fois le réglage coupé', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  await page.goto(EXPLORE);
  expect((await list(page)).length).toBeGreaterThan(0);
  // Par les liens, sans recharger : Explorer reste en mémoire pendant qu'on coupe le réglage.
  await page.evaluate(() => { (window as any).__meme = true; });
  await page.locator('[data-tabbar] a[href="/fr/profil/"]').click();
  await page.waitForURL('**/fr/profil/');
  // Le cookie que Paramètres pose (compte fictif `e2e-bons`), sans toucher aux autres préférences du compte que d'autres tests lisent.
  await page.context().addCookies([{ name: 'wc_pres', value: 'e2e-bons|off', domain: new URL(baseURL!).hostname, path: '/', httpOnly: true, sameSite: 'Lax' }]);
  await page.clock.setFixedTime(new Date(+MARDI + 6 * 60_000)); // l'écran gardé a vieilli : le routeur le relit derrière
  await page.locator('[data-tabbar] a[href="/fr/explore/"]').click();
  await page.waitForURL('**/fr/explore/');
  expect(await page.evaluate(() => (window as any).__meme)).toBe(true); // même document : c'est bien le routeur
  await expect.poll(() => line(page).getAttribute('data-pres')).toBe('[]');
});

test('invité : rien n’est rendu, la page reste la même pour tous', async ({ page }) => {
  const res = await page.goto(EXPLORE);
  expect(res!.headers()['cache-control']).toBe('public, s-maxage=300');
  await expect(line(page)).toHaveCount(0);
});

test('Accueil : « À deux pas » tient sa promesse tant qu’elle est affichée ; le bon expire sous les yeux, la une revient', async ({ page, baseURL }) => {
  await membre(page, baseURL!);
  await page.goto('/fr/');
  const pres = page.locator('[data-une="pres"]'), bon = (JSON.parse((await pres.getAttribute('data-pres'))!) as (Pres & { ends: number | null })[]).find((p) => p.bon)!;
  // Le même bon, qui finit dans deux minutes. Rien d'autre à deux pas.
  await pres.evaluate((el, p) => { (el as HTMLElement).dataset.pres = JSON.stringify([p]); }, { ...bon, ends: +MARDI + 120_000 });
  await page.context().setGeolocation({ latitude: bon.lat + 60 / 111_195, longitude: bon.lon });
  await page.locator('[data-nearby]:visible').click();
  await expect(page.getByRole('heading', { level: 1, name: /À deux\s*pas/ })).toBeFocused();
  await expect(page.locator('.ac-volet')).toHaveCount(0); // la page d'avant s'est déchirée, sa copie n'est plus là
  await expect(pres.locator('[data-p-motif]')).toHaveText(/Tu as un bon à y utiliser/);
  await expect(pres.getByRole('link', { name: 'Voir le café', exact: true }).first()).toBeVisible();
  const relire = async (at: number) => { await page.clock.setFixedTime(new Date(+MARDI + at)); await page.evaluate(() => document.dispatchEvent(new Event('visibilitychange'))); };
  await relire(119_000);
  await expect(pres).toBeVisible();
  await relire(120_000); // sans aucun toucher : la position, elle, vaut encore trois minutes
  await expect(pres).toBeHidden();
  await expect(page.locator('[data-une]:not([data-une="pres"])')).toBeVisible();
});
