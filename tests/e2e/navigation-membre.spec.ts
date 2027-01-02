import { expect, test, type Page } from '@playwright/test';

// Navigation d'app côté membre : ce qu'une action change se voit à l'écran suivant, et rien ne passe d'un compte à l'autre.
// Écritures simulées, ou défaites par le test lui-même.
const COOKIE = process.env.PASSPORT_COOKIE;
test.skip(!COOKIE, 'PASSPORT_COOKIE absent');
test.beforeEach(async ({ context, page }) => {
  // Compte neuf (GitHub) : la première ouverture du passeport fête un sticker par-dessus la barre.
  await page.addLocatorHandler(page.locator('dialog[data-sticker-reveal][open]'), () => page.evaluate(() => document.querySelector<HTMLDialogElement>('dialog[data-sticker-reveal]')?.close()));
  await page.addLocatorHandler(page.locator('[data-scc-pop]:not([hidden])'), () => page.locator('[data-scc-close]').click()); // une surprise peut couvrir la carte
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: COOKIE!, domain: 'localhost', path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
});

const CAFE = '/fr/belgique/liege/cafes-ubuntu/';
const tab = (p: Page, name: string) => p.locator('[data-tabbar] .tab', { hasText: name });
const watch = (p: Page) => {
  const seen = { pages: 0, reads: [] as string[] };
  p.on('request', (r) => {
    if (r.isNavigationRequest() && r.frame() === p.mainFrame()) seen.pages++;
    else if (r.headers()['x-wc-nav'] || r.headers()['x-wc-ahead']) seen.reads.push(new URL(r.url()).pathname);
  });
  return seen;
};
const ready = async (page: Page, path: string) => { await page.goto(path); await page.waitForTimeout(3500); }; // onglets lus d'avance

test('j’aime sur une fiche, puis Moi : l’onglet lu avant est relu ; le même cœur est allumé dans la liste gardée', async ({ page }) => {
  await page.route('**/api/likes/', (r) => (r.request().method() === 'POST' ? r.fulfill({ json: { liked: true, count: 41 }, headers: { 'set-cookie': 'wc_rev=apres; Path=/' } }) : r.continue()));
  await ready(page, '/fr/explore/');
  const row = page.locator(`[data-results] > li:has(a[href="${CAFE}"])`);
  await row.locator('a').first().click();
  await expect(page).toHaveURL(new RegExp(CAFE));
  const seen = watch(page);
  await page.locator('main .like-btn').first().click();
  await expect(page.locator('main .like-btn [data-n]').first()).toHaveText('41');
  await page.goBack();
  await tab(page, 'Moi').click();
  await expect(page).toHaveURL(/\/fr\/profil\/$/);
  expect(seen.reads).toContain('/fr/profil/');
  await tab(page, 'Explorer').click();
  await expect(row.locator('.like-btn [data-n]').first()).toHaveText('41');
  expect(seen.pages).toBe(0);
});

test('formulaire envoyé par le routeur : la réponse s’affiche sans recharger, l’envoi ne part qu’une fois', async ({ page }) => {
  await ready(page, '/fr/profil/amis/');
  const seen = watch(page);
  let posts = 0;
  page.on('request', (r) => { if (r.method() === 'POST' && r.url().includes('/api/friends/')) posts++; });
  const form = page.locator('form.add');
  await form.locator('input:not([type="hidden"])').first().fill('CODE-INCONNU-0');
  await form.locator('button').first().click();
  await expect.poll(() => posts).toBe(1);
  await page.waitForTimeout(800);
  expect(posts).toBe(1);
  await expect(page.locator('main')).toHaveCount(1);
  // La demande est annulée par le même chemin : rien ne reste dans la base.
  const sent = page.locator('[data-outgoing] [data-row]', { hasText: 'CODE-INCONNU-0' });
  await sent.getByRole('button', { name: /^Annuler/ }).click();
  await expect(sent).toHaveCount(0);
  expect(posts).toBe(2);
  expect(seen.pages).toBe(0);
});

test('session terminée pendant que l’app reste ouverte : vraie page d’invité, plus rien du membre en mémoire', async ({ page, context }) => {
  await ready(page, '/fr/explore/');
  await tab(page, 'Passeport').click();
  await expect(page).toHaveURL(/\/fr\/passport\/$/);
  await expect(page).toHaveTitle(/Mon passeport/);
  await context.clearCookies();
  const seen = watch(page);
  await page.evaluate(() => { document.cookie = 'wc_rev=ailleurs; path=/'; }); // une action dans une autre fenêtre
  await tab(page, 'Moi').click();
  await expect.poll(() => seen.pages).toBe(1);
  await expect(page.locator('meta[name="wc-me"]')).toHaveAttribute('content', '');
  await tab(page, 'Passeport').click();
  await expect(page).toHaveTitle(/Ton passeport café/);
});

test('connexion, déconnexion, suppression du compte : toujours par une vraie page', async ({ page, context }) => {
  await page.goto('/fr/profil/parametres/');
  await expect(page.locator('#logout')).toHaveAttribute('data-astro-reload', '');
  await expect(page.locator('form[action="/api/account/delete/"]')).toHaveAttribute('data-astro-reload', '');
  await context.clearCookies();
  await page.goto('/fr/connexion/');
  expect(await page.locator('main form[method="post"]').evaluateAll((l) => l.length > 0 && l.every((f) => 'astroReload' in (f as HTMLElement).dataset))).toBe(true);
});

test('solde de woffees : l’en-tête suit l’écran lu après l’action', async ({ page }) => {
  await ready(page, '/fr/explore/');
  await page.route('**/fr/profil/', async (r) => {
    const res = await r.fetch();
    await r.fulfill({ response: res, body: (await res.text()).replace(/(data-woffee-balance[^>]*>)\d+/, '$112345') });
  });
  await page.evaluate(() => { document.cookie = 'wc_rev=achat; path=/'; });
  await tab(page, 'Moi').click();
  await expect(page.locator('.site-header [data-woffee-balance]')).toHaveText('12345');
  await page.unrouteAll({ behavior: 'ignoreErrors' }); // une relecture encore en route ne doit pas finir après le test
});

test('retour de la fiche : son libellé dit d’où l’on vient, à chaque ouverture', async ({ page }) => {
  await ready(page, '/fr/explore/');
  await page.locator(`[data-results] > li a[href="${CAFE}"]`).first().click();
  await expect(page.locator('[data-context-back] [data-label]').first()).toHaveText('Explorer');
  await page.goBack();
  await tab(page, 'Carte').click();
  await expect(page.locator('[data-carte][data-ready="true"]')).toBeAttached({ timeout: 30_000 });
  await page.locator(`[data-ribbon] a[href="${CAFE}"]`).first().click();
  await expect(page).toHaveURL(new RegExp(CAFE));
  await expect(page.locator('[data-context-back] [data-label]').first()).toHaveText('Carte');
  await page.locator('.dock [data-context-back]').click();
  await expect(page).toHaveURL(/\/fr\/carte\/$/);
});

test('envoi refusé, réseau coupé, nouvelle version en ligne, session finie : jamais l’adresse de l’API, et le refus se lit', async ({ page, context }) => {
  const send = async () => { const f = page.locator('form.add'); await f.locator('input:not([type="hidden"])').first().fill('CODE-INCONNU-0'); await f.locator('button').first().click(); };
  const net = page.locator('[data-net]');
  await ready(page, '/fr/profil/amis/');
  await page.route('**/api/friends/', (r) => r.fulfill({ status: 429, contentType: 'text/plain', body: 'Trop de demandes aujourd’hui.' }));
  await send();
  await expect(net).toHaveText('Trop de demandes aujourd’hui.');
  await page.unroute('**/api/friends/');
  await page.route('**/api/friends/', (r) => r.abort());
  await send();
  await expect(net).toHaveText(/Pas de connexion/);
  await expect(page.locator('form.add input:not([type="hidden"])').first()).toHaveValue('CODE-INCONNU-0'); // rien à retaper
  await page.unroute('**/api/friends/');
  await context.clearCookies(); // session finie pendant que l'écran reste ouvert
  await send();
  await expect(page).toHaveURL(/\/fr\/connexion\//);
});

test('raccourci de l’app : la feuille s’ouvre une fois, l’onglet Passeport ne la rouvre pas', async ({ browser, baseURL }) => {
  const ctx = await browser.newContext({ baseURL, viewport: { width: 390, height: 844 }, userAgent: 'Mozilla/5.0 (Linux; Android 14) Chrome/130 Mobile WheresCoffeeApp/1.0 (android)' });
  await ctx.addCookies([{ name: '__Secure-better-auth.session_token', value: COOKIE!, domain: 'localhost', path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  const page = await ctx.newPage(), dlg = page.locator('[data-scanner]');
  await page.goto('/fr/passport/?scan=1');
  await expect(dlg).toBeVisible();
  await expect(page).toHaveURL(/\/fr\/passport\/$/);
  await page.keyboard.press('Escape');
  await expect(dlg).toBeHidden();
  await tab(page, 'Moi').click();
  await expect(page).toHaveURL(/profil/);
  await page.evaluate(() => { document.cookie = 'wc_rev=visite; path=/'; });
  await tab(page, 'Passeport').click();
  await expect(page).toHaveURL(/\/fr\/passport\/$/);
  await expect(dlg).toBeHidden();
  await ctx.close();
});
