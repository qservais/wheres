import { test, expect, type Browser, type Page } from '@playwright/test';

// Sélections de l'Accueil dans la Gestion. Dates de l'an prochain, et tout est retiré à la fin : l'Accueil des autres tests ne bouge pas.
const member = process.env.PASSPORT_COOKIE, admin = process.env.ADMIN_COOKIE;
const S = '/fr/profil/gestion/selections/', NEXT = new Date().getFullYear() + 1;
const as = async (browser: Browser, baseURL: string, value: string, more = {}) => {
  const ctx = await browser.newContext({ baseURL, viewport: { width: 390, height: 844 }, ...more });
  await ctx.addCookies([{ name: '__Secure-better-auth.session_token', value, domain: new URL(baseURL).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  return ctx;
};
const date = async (p: Page, k: string, j: number, m: number, heure: string) => {
  for (const [f, v] of [['j', j], ['m', m], ['a', NEXT]] as const) await p.locator(`[name=${k}-${f}]`).selectOption(String(v));
  await p.locator(`[name=${k}-heure]`).fill(heure);
};
const add = async (p: Page, name: string, n = 1) => { const s = p.locator(`select[name=${name}]`); await s.selectOption((await s.locator('option').nth(n).getAttribute('value'))!); };
const names = (p: Page) => p.locator('.sel-list strong').allTextContents();
const wide = (p: Page) => p.evaluate(() => document.documentElement.scrollWidth - innerWidth);
const withdraw = async (p: Page, baseURL: string, ids: string[]) => { for (const id of ids) await p.request.post('/api/gestion/selections/', { headers: { origin: baseURL, accept: 'application/json' }, form: { id, action: 'withdraw' } }); };

test('un membre ordinaire ne voit ni les pages ni l’action', async ({ browser, baseURL }) => {
  test.skip(!member, 'PASSPORT_COOKIE absent');
  const ctx = await as(browser, baseURL!, member!);
  for (const p of [S, `${S}nouvelle/`, `${S}abc/`]) expect((await ctx.request.get(p, { maxRedirects: 0 })).status(), p).toBe(404);
  expect((await ctx.request.post('/api/gestion/selections/', { headers: { origin: baseURL! }, form: { action: 'save', ville: 'liege', theme: 'patisseries' }, maxRedirects: 0 })).status()).toBe(404);
  await ctx.close();
});

test('composer, programmer, buter sur une collision, reprendre le créneau libre, annuler', async ({ browser, baseURL }) => {
  test.skip(!admin, 'ADMIN_COOKIE absent');
  test.slow();
  const ctx = await as(browser, baseURL!, admin!), page = await ctx.newPage(), errors: string[] = [], ids: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  try {
    await page.goto('/fr/profil/gestion/');
    await page.locator(`.gst-home a[href="${S}"]`).click();
    await expect(page.locator('.sel-now')).toContainText('Choix automatique');
    await page.getByRole('link', { name: 'Nouvelle sélection' }).click();
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Nouvelle sélection');

    // Les listes et l'aperçu suivent sans quitter la page ; le clavier reste sur l'adresse déplacée.
    await page.locator('[name=titre]').fill('Essai de juin');
    await expect(page.locator('[data-reste]')).toHaveText('Encore 23 caractères');
    await add(page, 'epingle', 2);
    await expect(page.locator('.sel-list li')).toHaveCount(1);
    await add(page, 'epingle', 4);
    await expect(page.locator('.sel-list li')).toHaveCount(2);
    await expect(page.locator('select[name=epingle]')).toHaveCount(0); // deux au plus pour un thème
    const [a, b] = await names(page);
    await page.getByRole('button', { name: `Descendre ${a}` }).press('Enter');
    await expect.poll(() => names(page)).toEqual([b, a]);
    await expect(page.getByRole('button', { name: `Monter ${a}` })).toBeFocused();
    const total = Number(/\d+/.exec((await page.locator('[data-moment=pendant] .more').textContent())!)![0]);
    await add(page, 'ecarte', 1);
    await expect(page.locator('[data-moment=pendant] .more')).toHaveText(`La page montre ${total - 1} adresses`);
    await expect(page.locator('[data-moment=pendant] h2')).toHaveText('Essai de juin');
    for (const x of await page.locator('.sel-form :is(.tools button, .act, select):visible, .sel-tabs label').all()) expect((await x.boundingBox())!.height).toBeGreaterThanOrEqual(44);

    await date(page, 'debut', 2, 6, '9h');
    await date(page, 'fin', 4, 6, '18h');
    await expect(page.locator('[data-moment=pendant] .sel-band')).toContainText(/2 juin à 09:00 au .* 4 juin à 18:00/);
    await page.locator('.sel-tabs label', { hasText: 'Avant' }).click();
    await expect(page.locator('[data-moment=avant] .sel-src')).toHaveText('Choix automatique');
    await expect(page.locator('[data-moment=pendant]')).toBeHidden();
    await expect(page).toHaveURL(/nouvelle/); // rien n'est encore écrit
    await page.getByRole('button', { name: 'Programmer' }).click();
    await expect(page.locator('.msg.ok')).toContainText('Programmée à Liège');
    ids.push(/selections\/(\w+)\/$/.exec(page.url())![1]);

    // Même créneau : gardée en brouillon, rien d'écrasé, un créneau proposé.
    await page.goto(`${S}nouvelle/`);
    await page.locator('[name=titre]').fill('Essai en double');
    await date(page, 'debut', 3, 6, '08:00');
    await date(page, 'fin', 5, 6, '08:00');
    await expect(page.locator('.sel-clash')).toContainText('Essai de juin'); // prévenu avant d'envoyer
    await page.getByRole('button', { name: 'Programmer' }).click();
    await expect(page.locator('.msg.err').first()).toContainText('Le brouillon est enregistré, mais pas publié');
    ids.push(/selections\/(\w+)\//.exec(page.url())![1]);
    await page.getByRole('button', { name: 'Prendre ce créneau' }).click();
    await expect(page.locator('[name=debut-heure]')).toHaveValue('18:00');
    await expect(page.locator('.sel-clash')).toHaveCount(0);
    await page.getByRole('button', { name: 'Programmer' }).click();
    await expect(page.locator('.msg.ok')).toContainText(/4 juin à 18:00 au .* 6 juin à 18:00/);

    // Heure vécue deux fois : le dernier dimanche d'octobre.
    const d = new Date(Date.UTC(NEXT, 9, 31)), sunday = 31 - d.getUTCDay();
    await date(page, 'fin', sunday, 10, '02:30');
    await expect(page.locator('[name=fin-fois]')).toHaveCount(2);
    await page.locator('label', { hasText: 'Le second' }).click();
    await expect(page.locator('[data-part=creneau] .msg')).toHaveCount(0);

    await page.goto(`${S}${ids[0]}/`);
    await page.locator('.sel-more summary').click();
    await page.locator('.sel-more details').getByRole('button').click();
    await expect(page.locator('.msg.ok')).toContainText('Programmation annulée');
    await page.getByRole('button', { name: 'Dupliquer' }).click();
    await expect(page.locator('.gst-head .tag')).toHaveText('Brouillon');
    await page.getByRole('link', { name: 'Historique' }).click();
    await expect(page.locator('.gst-log')).toContainText('Programmation annulée Essai de juin');
    expect(errors).toEqual([]);
  } finally { await withdraw(page, baseURL!, ids); await ctx.close(); }
});

test('aperçu : les rubriques dans leur ordre réel pour trois lecteurs, sans rien enregistrer', async ({ browser, baseURL }) => {
  test.skip(!admin, 'ADMIN_COOKIE absent');
  for (const javaScriptEnabled of [true, false]) {
    const ctx = await as(browser, baseURL!, admin!, { viewport: { width: 320, height: 640 }, javaScriptEnabled }), page = await ctx.newPage(), posts: string[] = [];
    page.on('request', (r) => { if (r.method() !== 'GET' && r.url().includes('/selections/')) posts.push(r.url()); });
    const titre = `Aperçu seulement ${javaScriptEnabled}`; // reconnaissable : d'autres tests créent des sélections en même temps
    await page.goto(`${S}nouvelle/`);
    await page.locator('[name=titre]').fill(titre);
    const rubs = () => page.locator('[data-rub]:visible').evaluateAll((l) => l.map((x) => (x as HTMLElement).dataset.rub)), box = page.locator('[name=avant]');
    const lecteur = (name: string) => page.locator('.sel-qui label').filter({ hasText: new RegExp(`^${name}$`) }).click();
    const cocher = async (on: boolean) => { await box.setChecked(on); if (!javaScriptEnabled) await page.getByRole('button', { name: 'Actualiser l’aperçu' }).click(); };
    const sous = ['une', 'rappel', 'selection', 'quartiers'], haut = ['une', 'selection', 'rappel', 'quartiers'];
    for (const [on, noms] of [[true, ['Invité', 'Membre']], [false, []]] as const) {
      await cocher(on);
      for (const [name, rappel] of [['Invité', 'Ton premier tampon'], ['Membre', 'Encore 2 cafés'], ['Membre avec un bon', 'Un bon t’attend']]) {
        await lecteur(name);
        await expect.poll(rubs, `${name}, ${on}`).toEqual((noms as readonly string[]).includes(name) ? haut : sous);
        await expect(page.locator('[data-rub=rappel]:visible')).toContainText(rappel);
        await expect(page.locator('[data-rub=rappel]:visible .ex')).toHaveText('Exemple');
      }
    }
    // Le lecteur choisi reste choisi, et la nouvelle place est dite.
    await lecteur('Membre');
    await cocher(true);
    await expect(page.locator('[name=lecteur]:checked')).toHaveValue('membre');
    await expect(page.locator('.place:visible')).toHaveText('Pour un membre : juste sous la une, avant le rappel de son objectif.');
    if (javaScriptEnabled) await expect(page.locator('[data-dit]')).toHaveText('Pour un membre : juste sous la une, avant le rappel de son objectif.');
    // Avant elle, la case ne change rien.
    await page.locator('.sel-tabs label', { hasText: 'Avant' }).click();
    expect(await rubs()).toEqual(sous);
    for (const x of await page.locator('.sel-tabs label').all()) expect((await x.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    expect(await wide(page)).toBeLessThanOrEqual(0);
    expect(posts).toEqual([]);
    expect(await (await ctx.request.get(`${S}?ville=liege`)).text()).not.toContain(titre);
    await ctx.close();
  }
});

test('sans JavaScript, à 320 px : dossier libre, ordre, brouillon, sans débordement', async ({ browser, baseURL }) => {
  test.skip(!admin, 'ADMIN_COOKIE absent');
  const ctx = await as(browser, baseURL!, admin!, { viewport: { width: 320, height: 640 }, javaScriptEnabled: false }), page = await ctx.newPage();
  await page.goto(`${S}nouvelle/`);
  await page.locator('[name=titre]').fill('Trois adresses');
  await page.locator('[name=theme]').selectOption('libre');
  await page.getByRole('button', { name: 'Actualiser l’aperçu' }).click();
  for (let i = 0; i < 3; i++) { await add(page, 'epingle', 1); await page.getByRole('button', { name: 'Ajouter', exact: true }).click(); }
  const [a, b, c] = await names(page);
  await page.getByRole('button', { name: `Monter ${c}` }).click();
  expect(await names(page)).toEqual([a, c, b]);
  await expect(page.locator('[name=titre]')).toHaveValue('Trois adresses');
  await expect(page.locator('[data-moment=pendant] .more')).toHaveText('La page montre 3 adresses');
  expect(await wide(page)).toBeLessThanOrEqual(0);
  await page.getByRole('button', { name: 'Garder en brouillon' }).click();
  await expect(page.locator('.msg.ok')).toHaveText('Enregistré.');
  expect(await names(page)).toEqual([a, c, b]);
  for (const p of ['/fr/profil/gestion/', S, '/fr/profil/gestion/historique/']) { await page.goto(p); expect(await wide(page), p).toBeLessThanOrEqual(0); }
  await ctx.close();
});
