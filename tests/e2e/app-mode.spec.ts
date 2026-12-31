import { SCANNER } from '../../src/lib/features';
import { test, expect, devices, type Page } from '@playwright/test';

// Mode app : les mêmes pages, vues avec l'User-Agent de la coque Capacitor (projet « app » de playwright.config.ts).
// Règle de parité (docs/superpowers/specs/2026-12-22-app-mobile-design.md) : toute nouvelle page s'ajoute à PAGES.
const PAGES = [
  ['accueil', '/fr/'],
  ['explore', '/fr/explore/'],
  ['carte', '/fr/carte/'],
  ['fiche café', '/fr/belgique/liege/8grams-store/'],
  ['page thématique', '/fr/belgique/liege/cafes/brunch/'],
  ['page quartier', '/fr/belgique/liege/quartier/centre-carre/'],
  ['ouverts aujourd’hui', '/fr/belgique/liege/cafes/ouverts-aujourdhui/'],
  ['fiche café scannée', '/fr/belgique/liege/8grams-store/?scan=1'],
  ['fiche café ouverte par le tampon', '/fr/belgique/liege/8grams-store/?tampon=1'],
  ['classement', '/fr/classement/'],
  ['boutique', '/fr/boutique/'],
  ['méthode des horaires', '/fr/methode/horaires/'],
  ['prototype créneau (dev)', '/fr/dev/creneau/?jour=2026-12-31&debut=14:00&duree=60'],
  ['prototype ticket court (dev)', '/fr/dev/ticket/'],
  ['kit d’interface (dev)', '/fr/dev/kit/'],
  ['prototype mon Liège (dev)', '/fr/dev/mon-liege/?a=grain-liege&ma=filtre&b=kawa-liege&mb=papoter&c=posi-liege&mc=brunch&dessin=liege&vue=invite'],
  ['prototype café d’après (dev)', '/fr/dev/cafe-dapres/?vue=story'],
] as const;
const WEB_UA = devices['iPhone 13'].userAgent;
const APP_SUFFIX = ' WheresCoffeeApp/1.0';

/** Le chrome de l'app : data-app posé, pied de page éditorial et bandeau du site masqués, barre flottante en bas, rien qui déborde. */
async function expectAppChrome(page: Page, { footer = true } = {}) {
  await expect(page.locator('html')).toHaveAttribute('data-app', 'ios');
  await expect(page.locator('meta[name="viewport"]')).toHaveAttribute('content', /viewport-fit=cover,maximum-scale=1,user-scalable=no$/); // la page ne se zoome pas, seule la carte
  // Le pied de page est bien dans le HTML (le même que sur le web) ; c'est le CSS de l'app qui le retire.
  await expect(page.locator('.app-footer')).toHaveCount(footer ? 1 : 0);
  await expect(page.locator('.app-footer')).toBeHidden();
  // Le bandeau du site (logo, raccourcis, solde) est dans le HTML, comme sur le web ; l'app n'en garde que le papier sous l'encoche (aucune ici).
  await expect(page.locator('.site-header .hdr')).toBeHidden();
  await expect(page.getByRole('link', { name: "Accueil Where's Coffee?" })).toBeHidden();
  for (const sel of ['.site-header .top-nav', '.site-header .saved', '.site-header [data-woffee-slot]', '.site-header [data-scan-open]']) await expect(page.locator(sel)).toBeHidden();
  expect(await page.locator('.site-header').evaluate((h) => h.getBoundingClientRect().height)).toBe(0);
  expect(await page.locator('#contenu').evaluate((m: HTMLElement) => m.offsetTop)).toBe(0); // le contenu commence en haut, sans réserve fantôme (offsetTop : l'entrée animée de l'écran ne compte pas)
  const bar = page.locator('[data-tabbar] .tabbar');
  await expect(bar).toBeVisible();
  const box = (await bar.boundingBox())!;
  const vh = page.viewportSize()!.height;
  expect(box.y + box.height).toBeLessThanOrEqual(vh);
  expect(box.y).toBeGreaterThan(vh - 120);
  // Sans pied de page, le contenu garde sa réserve pour finir au-dessus de la barre.
  if (footer) expect(await page.evaluate(() => parseFloat(getComputedStyle(document.body).paddingBottom))).toBeGreaterThanOrEqual(box.height + 12);
  expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
}

for (const [name, path] of PAGES) test(`${name} : chrome de l'app`, async ({ page }) => {
  const res = await page.goto(path);
  expect(res?.status()).toBe(200);
  await expectAppChrome(page, { footer: name !== 'carte' }); // la carte plein écran n'a jamais de pied de page
});

test('hors de l’app : le bandeau du site est là sur chaque page de la liste', async ({ browser, baseURL, storageState }) => {
  test.setTimeout(120_000);
  const web = await (await browser.newContext({ ...devices['iPhone 13'], viewport: { width: 390, height: 844 }, baseURL, storageState })).newPage();
  for (const [name, path] of PAGES) {
    await web.goto(path);
    await expect(web.locator('html'), name).not.toHaveAttribute('data-app');
    if (name === 'accueil') { await expect(web.locator('.ville-bar'), name).toBeVisible(); continue; } // au téléphone, la ville, la loupe et le signet tiennent lieu de bandeau
    await expect(web.getByRole('link', { name: "Accueil Where's Coffee?" }), name).toBeVisible();
    expect(await web.locator('.site-header').evaluate((h) => h.getBoundingClientRect().height), name).toBeGreaterThanOrEqual(40);
  }
  await web.context().close();
});

test('désinscription du récap (lien d’un mail ouvert dans l’app) : chrome de l’app', async ({ page }) => {
  await page.goto('/fr/desabonnement/'); // sans jeton : la page d'erreur, même gabarit que la confirmation
  await expect(page.getByRole('heading', { level: 1 })).toHaveText('Ce lien ne passe pas.');
  await expectAppChrome(page);
});

test('passeport anonyme : présentation sur place (plus de mur de connexion), onglet allumé, toujours en mode app', async ({ page }) => {
  await page.goto('/fr/passport/');
  await expect(page).toHaveURL(/\/fr\/passport\/$/);
  await expect(page.locator('html')).toHaveAttribute('data-app', 'ios');
  await expect(page.getByRole('heading', { level: 1 })).toHaveText('Ton passeport café');
  const tabs = page.getByRole('navigation', { name: 'Navigation principale' }).getByRole('link');
  await expect(tabs).toHaveText([/Explorer/, /Carte/, /Passeport/, /Moi/]);
  await expect(tabs.and(page.locator('[aria-current="page"]'))).toHaveText(/Passeport/);
  await expect(page.locator('.app-footer')).toBeHidden();
  expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
  // « Créer mon passeport » mène à la connexion, retour au passeport.
  await page.getByRole('link', { name: 'Créer mon passeport' }).click();
  await expect(page).toHaveURL(/\/fr\/connexion\/\?next=%2Ffr%2Fpassport%2F/);
  await expectAppChrome(page);
});

// Écrans connectés : session locale du compte de test dans PASSPORT_COOKIE (comme passport-entries.spec.ts).
test.describe('connecté', () => {
  const cookie = process.env.PASSPORT_COOKIE;
  test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');
  test.beforeEach(async ({ context, baseURL }) => {
    await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  });
  test('passeport : chrome de l’app, bloc « Cette semaine »', async ({ page }) => {
    await page.goto('/fr/passport/');
    // Page connectée : pied de page compact (ligne légale), donc pas expectAppChrome ; le reste du chrome est le même.
    await expect(page.locator('html')).toHaveAttribute('data-app', 'ios');
    await expect(page.locator('[data-tabbar] .tabbar')).toBeVisible();
    await expect(page.locator('[data-week]').getByRole('heading', { name: 'Cette semaine' })).toBeVisible();
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
  });
  test('ticket de tampon : posé sous la rangée, bouton « Ranger » atteignable au-dessus de la barre', async ({ page }) => {
    await page.goto('/fr/belgique/liege/8grams-store/?visite=declared&ticket=1-2');
    await expect(page.locator('html')).toHaveAttribute('data-app', 'ios');
    const close = page.locator('[data-ticket]').getByRole('link', { name: 'Ranger le ticket' });
    await close.scrollIntoViewIfNeeded();
    const [btn, bar] = [(await close.boundingBox())!, (await page.locator('[data-tabbar] .tabbar').boundingBox())!];
    expect(btn.height).toBeGreaterThanOrEqual(44);
    expect(btn.y + btn.height <= bar.y || btn.x + btn.width <= bar.x || btn.x >= bar.x + bar.width, 'le bouton n’est pas sous la barre').toBe(true);
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
    await close.click();
    await expect(page.locator('[data-ticket]')).toHaveCount(0);
  });
  test('ticket à plusieurs gains : tient entre l’en-tête et la barre, le détail se déplie', async ({ page }) => {
    await page.setViewportSize({ width: 430, height: 932 });
    await page.goto('/fr/belgique/liege/8grams-store/?visite=confirmed&ticket=5000-5000-e2eun0#ticket'); // gains fabriqués par scripts/e2e-prepare.ts
    const ticket = page.locator('[data-ticket]'), row = ticket.locator('.tk-lines > div');
    await expect(ticket.locator('[data-ticket-total]')).toHaveText('120');
    await expect(row.first()).toBeHidden();
    await expect(ticket.locator('[data-drink]')).toBeVisible();
    const [t, head, bar] = await Promise.all([ticket, page.locator('.site-header'), page.locator('.dock .tabbar').last()].map(async (l) => (await l.boundingBox())!));
    expect(t.height).toBeLessThanOrEqual(bar.y - head.height);
    await page.screenshot({ path: 'test-results/ticket.png' });
    await ticket.locator('.tk-gains summary').click();
    await expect(row).toHaveCount(4);
    await expect(row.last()).toBeVisible();
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
    await page.waitForTimeout(400);
    await page.screenshot({ path: 'test-results/ticket-ouvert.png' });
  });
  // Géométrie de la page tamponnée, à 320 et 390 px, dans Chromium et WebKit : cartes-centrees.spec.ts. Ici, le mode app : posée, vibration au coup, puis retirée.
  test('le grand tampon : la page couvre l’écran, vibre une fois au coup, puis se retire', async ({ page }) => {
    await page.addInitScript(() => { const w = window as unknown as { coups: number }; w.coups = 0; document.addEventListener('wc:haptic', (e) => { if ((e as CustomEvent).detail === 'checkin') w.coups++; }); });
    await page.goto('/fr/belgique/liege/8grams-store/?visite=confirmed&ticket=5000-5000', { waitUntil: 'commit' });
    const scene = page.locator('.grand-tampon');
    await scene.locator('[data-gt="nom"]').first().waitFor();
    expect(await scene.boundingBox()).toEqual({ x: 0, y: 0, ...page.viewportSize()! });
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
    await expect(scene).toHaveCount(0);
    expect(await page.evaluate(() => (window as unknown as { coups: number }).coups)).toBe(1);
  });
  test('mes petites manies : la feuille du mois dans l’app, barre du bas gardée, rien ne déborde', async ({ page }) => {
    await page.goto('/fr/passport/mois/');
    await expect(page.locator('html')).toHaveAttribute('data-app', 'ios');
    await expect(page.getByRole('heading', { name: 'Mes petites manies' })).toBeVisible();
    await expect(page.locator('.mois')).toBeVisible();
    await expect(page.locator('[data-tabbar]')).toBeVisible();
    expect((await page.getByRole('link', { name: 'Moi', exact: true }).first().boundingBox())!.height).toBeGreaterThanOrEqual(44);
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
  });
  test('ton année en cafés : une affiche plein écran dans l’app aussi, « Fermer » atteignable, rien ne déborde', async ({ page }) => {
    await page.goto('/fr/passport/annee/');
    await expect(page.locator('html')).toHaveAttribute('data-app', 'ios');
    const { width, height } = page.viewportSize()!;
    expect(await page.locator('[data-year]').boundingBox()).toEqual({ x: 0, y: 0, width, height }); // par-dessus l'en-tête, sans barre du bas
    await expect(page.locator('[data-tabbar]')).toHaveCount(0);
    const close = page.getByRole('link', { name: 'Fermer' });
    expect((await close.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    expect(await page.evaluate(() => { const r = document.querySelector('[data-year]')!; return r.scrollWidth - r.clientWidth; })).toBeLessThanOrEqual(0);
    await close.click();
    await expect(page).toHaveURL(/\/fr\/passport\/$/);
  });
  test('sans bandeau : solde, Boutique et À visiter à un geste de Moi, classement dans Club, solde au passeport, chacun une seule fois', async ({ page, browser, baseURL, storageState }) => {
    await page.goto('/fr/profil/');
    const main = page.locator('#contenu');
    const solde = await page.locator('.site-header [data-woffee-balance]').textContent(); // le même chiffre que le bandeau du web
    expect(solde).toMatch(/^\d+$/);
    const pill = main.getByRole('link', { name: `${solde} woffees, ouvrir la boutique` });
    await expect(pill).toBeVisible();
    await expect(pill).toHaveText(solde!);
    expect((await pill.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    const saved = main.getByRole('link', { name: 'À visiter' });
    await expect(saved).toBeVisible();
    expect((await saved.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await expect(main.getByRole('heading', { level: 1 })).toBeInViewport();
    // Aucune action en double : une seule entrée visible vers la Boutique et vers À visiter, sur chaque vue.
    const once = async () => { for (const href of ['/fr/boutique/', '/fr/favorites/']) await expect(main.locator(`a[href="${href}"]:visible`)).toHaveCount(1); };
    await once();
    await page.goto('/fr/profil/?onglet=adresses');
    await once();
    await page.goto('/fr/profil/?onglet=club');
    await once();
    await expect(main.locator('a.action-row:visible', { hasText: 'Mes woffees' })).toBeVisible();
    await main.locator('a.action-row[href="/fr/classement/"]').click();
    await expect(page).toHaveURL(/\/fr\/classement\/$/);
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Classement');
    await page.goto('/fr/profil/');
    await saved.click();
    await expect(page).toHaveURL(/\/fr\/favorites\/$/);
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('À visiter');
    // Passeport : le titre ouvre l'écran, le solde à sa droite, les vues dessous.
    await page.goto('/fr/passport/');
    const [h1, p2, nav] = await Promise.all([page.getByRole('heading', { level: 1 }), page.locator('main .wpill'), page.getByRole('navigation', { name: 'Passeport', exact: true })].map(async (l) => (await l.boundingBox())!));
    await expect(page.locator('main .wpill')).toHaveText(solde!);
    expect(h1.y).toBeLessThan(nav.y);
    expect(p2.y + p2.height).toBeLessThanOrEqual(nav.y);
    expect(p2.x).toBeGreaterThan(h1.x + 100);
    await expect(main.locator('a[href="/fr/passport/journal/"]:visible')).toHaveCount(1); // la vue Journal, pas une ligne de plus
    await page.locator('main .wpill').click();
    await expect(page).toHaveURL(/\/fr\/boutique\/$/);
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
    // Sur le web, rien de tout cela : le bandeau porte déjà ces accès.
    const ctx = await browser.newContext({ ...devices['iPhone 13'], viewport: { width: 390, height: 844 }, baseURL, storageState });
    await ctx.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
    const web = await ctx.newPage();
    for (const path of ['/fr/profil/', '/fr/passport/']) { await web.goto(path); await expect(web.locator('main .wpill')).toBeHidden(); }
    await expect(web.locator('main a.action-row', { hasText: 'Mon journal' })).toBeVisible();
    await web.goto('/fr/profil/?onglet=club');
    await expect(web.locator('main a.action-row', { hasText: 'Boutique' })).toBeVisible();
    await expect(web.locator('.site-header [data-woffee-slot] a')).toBeVisible();
    await ctx.close();
  });
  test('sans bandeau, sous l’encoche : le titre du passeport, sa pastille et les raccourcis de Moi restent dessous', async ({ page }) => {
    const cdp = await page.context().newCDPSession(page);
    const ok = await cdp.send('Emulation.setSafeAreaInsetsOverride' as any, { insets: { top: 47, bottom: 34 } }).then(() => true, () => false);
    test.skip(!ok, 'ce Chromium ne sait pas simuler les zones sûres');
    await page.goto('/fr/passport/');
    for (const sel of ['main h1', 'main .pp-head .wpill', 'main .pnav']) expect((await page.locator(sel).boundingBox())!.y, sel).toBeGreaterThanOrEqual(47);
    await page.goto('/fr/profil/');
    for (const sel of ['main h1', 'main .short .wpill', 'main .short .act']) expect((await page.locator(sel).boundingBox())!.y, sel).toBeGreaterThanOrEqual(47);
    await page.mouse.wheel(0, 500);
    await expect.poll(() => page.evaluate(() => scrollY)).toBeGreaterThan(200);
    expect(await page.evaluate(() => !!document.elementFromPoint(195, 30)?.closest('.site-header'))).toBe(true);
  });
  test('pastille du solde : un écran gardé en mémoire reprend le solde du bandeau masqué (tampon fait entre-temps)', async ({ page }) => {
    await page.goto('/fr/profil/');
    const pill = page.locator('main .wpill');
    const before = await pill.textContent();
    await page.locator('[data-tabbar] .tab', { hasText: 'Passeport' }).click();
    await expect(page).toHaveURL(/\/fr\/passport\/$/);
    await expect(pill).toHaveText(before!); // page lue à l'instant : le solde du serveur
    // Ce que fait un tampon (CafeActions, remplir) : il écrit le nouveau chiffre dans le bandeau, sans recharger.
    await page.evaluate(() => { document.querySelector('.site-header [data-woffee-balance]')!.textContent = '12345'; });
    await page.locator('[data-tabbar] .tab', { hasText: 'Moi' }).click(); // Moi revient de la mémoire, avec son ancien chiffre
    await expect(page).toHaveURL(/\/fr\/profil\/$/);
    await expect(pill).toHaveCount(1);
    await expect(pill).toHaveText('12345');
    await expect(pill).toHaveAttribute('aria-label', '12345 woffees, ouvrir la boutique');
  });
  test('Android : sans bandeau non plus, pastille et raccourcis à 48 px', async ({ browser, baseURL, storageState }) => {
    const ctx = await browser.newContext({ ...devices['Pixel 7'], userAgent: `${devices['Pixel 7'].userAgent}${APP_SUFFIX} (android)`, baseURL, storageState });
    await ctx.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
    const droid = await ctx.newPage();
    await droid.goto('/fr/profil/');
    await expect(droid.locator('html')).toHaveAttribute('data-app', 'android');
    await expect(droid.locator('.site-header .hdr')).toBeHidden();
    expect(await droid.locator('.site-header').evaluate((h) => h.getBoundingClientRect().height)).toBe(0);
    for (const sel of ['main .short .wpill', 'main .short .act']) expect((await droid.locator(sel).boundingBox())!.height, sel).toBeGreaterThanOrEqual(48);
    await droid.goto('/fr/passport/');
    expect((await droid.locator('main .wpill').boundingBox())!.height).toBeGreaterThanOrEqual(48);
    expect(await droid.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
    await ctx.close();
  });
  test('sous-pages : le retour est dans la barre, plus dans la page', async ({ page }) => {
    for (const path of ['/fr/profil/parametres/', '/fr/profil/contributions/', '/fr/passport/portefeuille/', '/fr/passport/remplir/', '/fr/passport/mois/']) {
      await page.goto(path);
      await expect(page.locator('main a.back'), path).toHaveCount(1); // le lien est dans le HTML, c'est l'app qui le retire
      // Le retour de la barre mène où menait le lien de la page (les manies s'ouvrent depuis Moi, pas depuis le passeport).
      expect(await page.locator('[data-tabbar] .back-tab').getAttribute('href'), path).toBe(await page.locator('main a.back').getAttribute('href'));
      await expect(page.locator('main a.back'), path).toBeHidden();
      await expect(page.locator('[data-tabbar] .back-tab'), path).toBeVisible();
      await expect(page.getByRole('heading', { level: 1 }), path).toBeInViewport();
    }
    // Paramètres garde les liens légaux du pied de page.
    await page.goto('/fr/profil/parametres/');
    for (const name of ['Confidentialité', 'Conditions d’utilisation', 'Mentions légales']) await expect(page.locator('main').getByRole('link', { name })).toBeVisible();
  });
  test('Mes amis : chrome de l’app, onglet Moi allumé, rien ne déborde', async ({ page }) => {
    const res = await page.goto('/fr/profil/amis/');
    expect(res!.headers()['cache-control']).toBe('private, no-store');
    await expect(page.locator('html')).toHaveAttribute('data-app', 'ios');
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Mes amis');
    await expect(page.locator('[data-tabbar] .tabbar')).toBeVisible();
    await expect(page.locator('[data-tabbar] [aria-current="page"]')).toHaveText(/Moi/);
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
  });
});

test('Moi : aucun pied de page, les liens légaux sont des lignes de la page (confidentialité accessible dans l’app) ; rien de tel sur le web', async ({ page, browser, baseURL }) => {
  await page.goto('/fr/profil/');
  await expect(page.locator('.app-footer')).toBeHidden();
  for (const name of ['Confidentialité', 'Conditions d’utilisation', 'Mentions légales']) await expect(page.locator('main').getByRole('link', { name })).toBeVisible();
  const web = await (await browser.newContext({ userAgent: WEB_UA, baseURL })).newPage();
  await web.goto('/fr/profil/');
  await expect(web.locator('.app-footer.compact')).toBeVisible();
  await expect(web.locator('main').getByRole('link', { name: 'Confidentialité' })).toBeHidden();
  await web.context().close();
});

test('accueil : finit sur le mot de fin, au-dessus de la barre ; absent du web', async ({ page, browser, baseURL }) => {
  await page.goto('/fr/');
  await page.evaluate(() => scrollTo(0, document.documentElement.scrollHeight));
  await expect(page.locator('.bye')).toBeInViewport({ ratio: 1 });
  expect((await page.locator('.bye .wc-mascot').boundingBox())!.height).toBeGreaterThan(120); // la mascotte, pas seulement son mot
  const web = await (await browser.newContext({ userAgent: WEB_UA, baseURL })).newPage();
  await web.goto('/fr/');
  await expect(web.locator('.bye')).toBeHidden();
  await web.context().close();
});

test('cache : le serveur rend le même HTML avec ou sans l’User-Agent de l’app', async ({ request }) => {
  const [app, web] = await Promise.all([request.get('/fr/explore/'), request.get('/fr/explore/', { headers: { 'user-agent': WEB_UA } })]);
  for (const html of [await app.text(), await web.text()]) {
    expect(html.match(/<html[^>]*>/)![0]).not.toContain('data-app'); // jamais rendu côté serveur
    expect(html).toContain('class="app-footer');
    expect(html).toContain('WheresCoffeeApp'); // le script du <head>, servi à tout le monde
  }
});

test('zones sûres : le papier couvre l’encoche, chaque écran commence dessous, la barre reste au-dessus de la barre d’accueil', async ({ page }) => {
  const cdp = await page.context().newCDPSession(page);
  const ok = await cdp.send('Emulation.setSafeAreaInsetsOverride' as any, { insets: { top: 47, bottom: 34 } }).then(() => true, () => false);
  test.skip(!ok, 'ce Chromium ne sait pas simuler les zones sûres');
  /** Le plus haut des éléments visibles de l'écran (texte, image, commande), en-tête exclu. */
  const firstTop = () => page.evaluate(() => Math.min(...[...document.querySelectorAll<HTMLElement>('main :is(h1, h2, p, a, button, img, input, canvas, nav)')]
    .filter((el) => el.checkVisibility({ visibilityProperty: true }) && el.getBoundingClientRect().height > 1 && !el.closest('.visually-hidden')).map((el) => el.getBoundingClientRect().top)));
  for (const path of ['/fr/explore/', '/fr/passport/', '/fr/profil/', '/fr/boutique/', '/fr/classement/', '/fr/connexion/', '/fr/carte/']) {
    await page.goto(path);
    const header = (await page.locator('.site-header').boundingBox())!;
    expect([header.y, header.height], path).toEqual([0, 47]); // le papier couvre la zone de l'encoche, rien de plus
    await expect(page.locator('.site-header .hdr'), path).toBeHidden();
    expect(await firstTop(), path).toBeGreaterThanOrEqual(47);
    const bar = (await page.locator('[data-tabbar] .tabbar').boundingBox())!;
    expect(bar.y + bar.height, path).toBeLessThanOrEqual(page.viewportSize()!.height - 34);
  }
  // La carte plein écran : ses commandes sous l'encoche, atteignables.
  for (const name of ['Filtres', 'Autour de moi']) expect((await page.getByRole('button', { name }).first().boundingBox())!.y, name).toBeGreaterThanOrEqual(47);
  // Défilement : le contenu passe sous le papier, jamais sous la barre d'état.
  await page.goto('/fr/explore/');
  await page.mouse.wheel(0, 600);
  await expect.poll(() => page.evaluate(() => scrollY)).toBeGreaterThan(300);
  expect(await page.evaluate(() => [10, 46].map((y) => !!document.elementFromPoint(195, y)?.closest('.site-header')))).toEqual([true, true]);
  // Ancre : la cible se pose sous l'encoche, pas dessous (scroll-padding-top).
  await page.goto('/fr/boutique/#stickers');
  await expect.poll(() => page.evaluate(() => scrollY)).toBeGreaterThan(200); // elle a bien défilé jusqu'à la cible
  const y = (await page.locator('#stickers').boundingBox())!.y;
  expect(y).toBeGreaterThanOrEqual(47);
  expect(y).toBeLessThanOrEqual(47 + 48); // juste sous l'encoche : plus de réserve pour un bandeau de 52 px
});

test('chrome sans sélection ni voile au toucher, contenu texte sélectionnable', async ({ page }) => {
  await page.goto('/fr/');
  const css = (sel: string, prop: string) => page.locator(sel).first().evaluate((el, p) => getComputedStyle(el).getPropertyValue(p), prop);
  expect(await css('.site-header', 'user-select')).toBe('none');
  expect(await css('[data-tabbar]', 'user-select')).toBe('none');
  expect(await css('main .act', 'user-select')).toBe('none');
  expect(await css('main p', 'user-select')).not.toBe('none');
  expect(await css('main a:not(.act)', 'user-select')).toBe('none'); // un lien est une commande : pas de loupe de sélection à l'appui long
  expect(await css('main img', '-webkit-user-drag')).toBe('none');
  expect(await css('html', '--tap')).toBe('44px');
  expect(await css('main a', '-webkit-tap-highlight-color')).toBe('rgba(0, 0, 0, 0)');
  expect(await css('html', 'overscroll-behavior-x')).toBe('none');
});

test('Android : data-app="android"', async ({ browser, baseURL, storageState }) => {
  const ctx = await browser.newContext({ ...devices['Pixel 7'], userAgent: `${devices['Pixel 7'].userAgent}${APP_SUFFIX} (android)`, baseURL, storageState });
  const page = await ctx.newPage();
  await page.goto('/fr/');
  await expect(page.locator('html')).toHaveAttribute('data-app', 'android');
  await expect(page.locator('.app-footer')).toBeHidden();
  // Cible Material de 48 dp : tout ce qui se cale sur --tap suit, sans rien faire déborder.
  await page.goto('/fr/explore/');
  expect(await page.evaluate(() => getComputedStyle(document.documentElement).getPropertyValue('--tap'))).toBe('48px');
  for (const sel of ['main [data-pick-open]', 'main button.chip']) expect((await page.locator(sel).first().boundingBox())!.height, sel).toBeGreaterThanOrEqual(48);
  expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
  await ctx.close();
});

/** Entrées d'écran jouées par le routeur : décalage de départ de <main>, et sa durée. */
const recordEntries = (page: Page) => page.addInitScript(() => {
  const animate = Element.prototype.animate;
  (window as any).__entries = [];
  Element.prototype.animate = function (this: Element, frames: any, options: any) {
    if (this.tagName === 'MAIN') (window as any).__entries.push([frames[0].translate, options.duration]);
    return animate.call(this, frames, options);
  };
});
const entries = (page: Page) => page.evaluate(() => (window as any).__entries);

test('changement d’écran : l’onglet monte, la sous-page arrive de côté, le retour vient de l’autre ; jamais plus de 160 ms', async ({ page }) => {
  await recordEntries(page);
  await page.goto('/fr/explore/');
  await page.locator('[data-tabbar] .tab', { hasText: 'Moi' }).click();
  await expect(page).toHaveURL(/\/fr\/profil\/$/);
  await page.locator('main a.action-row', { hasText: 'Classement' }).click();
  await expect(page).toHaveURL(/\/fr\/classement\/$/);
  await page.goBack();
  await expect(page).toHaveURL(/\/fr\/profil\/$/);
  const seen = await entries(page);
  expect(seen).toHaveLength(3);
  expect(seen[0]).toEqual(['0 10px', 160]);
  expect(seen[1][0]).toMatch(/^(24px 0|0 10px)$/); // de côté si la page porte un retour
  expect(seen[2]).toEqual(['-24px 0', 160]);
});

test('changement d’écran, mouvement réduit : rien ne bouge', async ({ page }) => {
  await recordEntries(page);
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.goto('/fr/explore/');
  await page.locator('[data-tabbar] .tab', { hasText: 'Moi' }).click();
  await expect(page).toHaveURL(/\/fr\/profil\/$/);
  expect(await entries(page)).toEqual([]);
});

test('appui : une commande se resserre, une carte fonce son papier, un lien s’estompe', async ({ page }) => {
  await page.goto('/fr/explore/');
  const paper = await page.locator('main .card').first().evaluate((el) => getComputedStyle(el).backgroundColor);
  // Appui maintenu (souris enfoncée), relâché ailleurs : aucun clic, aucune navigation.
  const hold = async (sel: string, check: () => Promise<void>) => {
    const box = (await page.locator(sel).first().boundingBox())!;
    await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2);
    await page.mouse.down();
    await check();
    await page.mouse.move(2, 2);
    await page.mouse.up();
  };
  await hold('main button.chip', () => expect(page.locator('main button.chip').first()).toHaveCSS('scale', '0.96'));
  await hold('main .card .addr', async () => { await expect.poll(() => page.locator('main .card').first().evaluate((el) => getComputedStyle(el).backgroundColor)).not.toBe(paper); });
  // Une action du kit en lien (.act) est une commande : elle se resserre, elle ne s'estompe pas.
  await hold('main a.act', async () => { await expect(page.locator('main a.act').first()).toHaveCSS('scale', '0.98'); await expect(page.locator('main a.act').first()).toHaveCSS('opacity', '1'); });
  const TEXTE = 'main a:not(.act, .hit, .action-row):visible';
  await hold(TEXTE, () => expect(page.locator(TEXTE).first()).toHaveCSS('opacity', '0.7'));
  await expect(page).toHaveURL(/\/fr\/explore\/$/);
  await expect(page.locator('main .card').first()).toHaveCSS('background-color', paper);
});

test('lien touché : il reste « appuyé » jusqu’à la page suivante, relâché au retour', async ({ page }) => {
  await page.goto('/fr/profil/');
  // La page suivante se fait attendre : on observe l'attente.
  let free = () => {};
  const wait = new Promise<void>((ok) => { free = ok; });
  await page.route('**/fr/classement/', async (r) => { await wait; await r.continue(); });
  const link = page.locator('main a.action-row', { hasText: 'Classement' });
  const rest = await link.evaluate((el) => getComputedStyle(el).backgroundColor);
  await link.click();
  await expect(link).toHaveAttribute('data-going', '');
  await page.mouse.move(2, 2);
  expect(await link.evaluate((el) => getComputedStyle(el).backgroundColor)).not.toBe(rest);
  free();
  await expect(page).toHaveURL(/\/fr\/classement\/$/);
  await page.goBack();
  await expect(page).toHaveURL(/\/fr\/profil\/$/);
  await expect(page.locator('[data-going]')).toHaveCount(0);
  expect(await link.evaluate((el) => getComputedStyle(el).backgroundColor)).toBe(rest);
});

test('clavier : la barre s’efface pendant la saisie et revient ensuite', async ({ page }) => {
  await page.goto('/fr/explore/');
  const barTop = async () => (await page.locator('[data-tabbar] .tabbar').boundingBox())!.y;
  const vh = page.viewportSize()!.height;
  await page.locator('main input[type="search"]').focus();
  await expect.poll(barTop).toBeGreaterThanOrEqual(vh);
  await page.locator('main input[type="search"]').blur();
  await expect.poll(barTop).toBeLessThan(vh - 60);
});

test('onglet déjà affiché : retour en haut de page, sans recharger', async ({ page }) => {
  await page.goto('/fr/explore/');
  await page.evaluate(() => { (window as any).__same = true; });
  // Le pouce descend par à-coups. Un seul saut pouvait tomber pendant que la page finissait de se mettre en place : la barre l'ignore alors,
  // à raison (la page a bougé, pas le doigt), et le grain n'apparaissait jamais.
  await expect(async () => {
    await page.evaluate(() => scrollBy(0, 300));
    await expect(page.locator('[data-tabbar]')).toHaveClass(/is-collapsed/, { timeout: 500 });
  }).toPass();
  // En descendant, la barre s'est repliée en grain : on la rouvre comme le ferait le pouce, puis on touche l'onglet actif.
  await page.locator('[data-tabbar-open]').click();
  await page.getByRole('navigation', { name: 'Navigation principale' }).getByRole('link', { name: 'Explorer' }).click();
  await expect.poll(() => page.evaluate(() => scrollY)).toBe(0);
  expect(await page.evaluate(() => (window as any).__same)).toBe(true);
});

// Pointeur fin (souris, trackpad : tablette avec clavier) : sur le web le scanner disparaît, dans l'app il reste.
// Le bouton réel demande un compte : on pose un [data-scan-open] et un [data-app-only] dans la page pour éprouver les règles.
for (const app of [true, false]) test(`pointeur fin, ${app ? 'app' : 'web'} : scanner ${app ? 'visible' : 'masqué'}, bloc réservé à l'app ${app ? 'visible' : 'masqué'}`, async ({ browser, baseURL, storageState }) => {
  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, hasTouch: false, isMobile: false, userAgent: app ? `${WEB_UA}${APP_SUFFIX} (ios)` : WEB_UA, baseURL, storageState });
  const page = await ctx.newPage();
  await page.goto('/fr/');
  expect(await page.evaluate(() => matchMedia('(hover: hover) and (pointer: fine)').matches)).toBe(true);
  const [scan, only] = await page.evaluate(() => {
    document.querySelector('main')!.insertAdjacentHTML('afterbegin', '<button data-scan-open>Scanner</button><div data-app-only>Rappel</div>');
    return ['[data-scan-open]', '[data-app-only]'].map((s) => getComputedStyle(document.querySelector(s)!).display);
  });
  expect(scan === 'none').toBe(!app);
  expect(only === 'none').toBe(!app);
  await ctx.close();
});

// « Je suis sur place » (feuille du scanner) : dans l'app, la position passe par navigator.geolocation comme sur le web.
// Le scanner demande un compte : session locale dans PASSPORT_COOKIE, comme qr-scanner.spec.ts.
test('scanner, « Je suis sur place » : même parcours dans l’app, rien ne déborde', async ({ page, context, baseURL }) => {
  test.skip(!SCANNER, 'scanner mis de côté (lib/features)');
  const cookie = process.env.PASSPORT_COOKIE;
  test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale pour le scanner');
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await context.grantPermissions(['geolocation']);
  await context.setGeolocation({ latitude: 0, longitude: 0, accuracy: 10 });
  await page.goto('/fr/passport/');
  await expect(page.locator('html')).toHaveAttribute('data-app', 'ios');
  await page.locator('main [data-scan-open]').first().click(); // plus de bandeau dans l'app : le raccourci est dans la page
  const dlg = page.locator('dialog[data-scanner]');
  await dlg.getByRole('button', { name: 'Je suis sur place' }).click();
  await expect(dlg.getByRole('status')).toContainText('Aucun café à portée');
  await expect(dlg.locator('[data-qs-found] a')).toBeVisible();
  expect(await dlg.evaluate((d) => [document.documentElement.scrollWidth - innerWidth, d.scrollWidth - d.clientWidth])).toEqual([0, 0]);
});

// Réglage « Taille du texte » de l'iPhone : -apple-system-body mesure 17 px par défaut ; on simule la plus grande taille, au-delà du plafond.
test('texte agrandi par l’iPhone : la page suit jusqu’à 1,35, la barre garde sa taille, rien ne déborde', async ({ page, context, baseURL }) => {
  if (process.env.PASSPORT_COOKIE) await context.addCookies([{ name: '__Secure-better-auth.session_token', value: process.env.PASSPORT_COOKIE, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await page.setViewportSize({ width: 375, height: 812 });
  await page.addInitScript(() => {
    const real = window.getComputedStyle.bind(window);
    window.getComputedStyle = ((el: Element, p?: string | null) => (el === document.documentElement && !document.body ? ({ fontSize: '40px' } as CSSStyleDeclaration) : real(el, p))) as typeof getComputedStyle;
  });
  for (const [name, path] of [...PAGES, ['passeport', '/fr/passport/'], ['journal', '/fr/passport/journal/'], ['connexion', '/fr/connexion/']] as const) {
    await page.goto(path);
    expect(await page.evaluate(() => document.documentElement.style.fontSize), name).toBe('135%');
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth), name).toBeLessThanOrEqual(0);
    const tab = page.locator('[data-variant="nav"] .tab').first();
    if (await tab.count()) expect(await tab.evaluate((t) => getComputedStyle(t).fontSize), name).toBe('12px');
  }
});

// Pont natif : un faux window.Capacitor note les appels ; exposeFunction survit aux changements de page.
const fakeCapacitor = () => {
  const rec = (plugin: string, methods: string[]) => Object.fromEntries(methods.map((m) => [m, (a?: unknown) => { (window as any).__native(`${plugin}.${m} ${JSON.stringify(a ?? null)}`); return Promise.resolve({}); }]));
  (window as any).Capacitor = { Plugins: {
    StatusBar: rec('StatusBar', ['setStyle', 'setBackgroundColor']), SplashScreen: rec('SplashScreen', ['hide']), Intro: rec('Intro', ['ready']),
    Haptics: rec('Haptics', ['impact', 'notification']), App: rec('App', ['addListener', 'exitApp']), Share: rec('Share', ['share']),
  } };
  delete (Navigator.prototype as any).share; // comme la WebView Android
};

test('pont natif : barre d’état, splash, écouteurs, partage de repli, haptique', async ({ page }) => {
  const calls: string[] = [];
  await page.exposeFunction('__native', (c: string) => { calls.push(c); });
  await page.addInitScript(fakeCapacitor);
  await page.goto('/fr/explore/');
  await expect.poll(() => calls).toContain('SplashScreen.hide null');
  expect(calls).toContain('Intro.ready null');
  expect(calls).toContain('StatusBar.setStyle {"style":"LIGHT"}');
  expect(calls).toContain('StatusBar.setBackgroundColor {"color":"#F5EDDA"}');
  expect(calls).toContain('App.addListener "backButton"');
  expect(calls).toContain('App.addListener "appUrlOpen"');

  await page.evaluate(() => navigator.share({ title: 'Liège complétée' }));
  await expect.poll(() => calls).toContain('Share.share {"title":"Liège complétée"}');

  // Un composant annonce son moment : l'app répond et annule l'événement (dispatchEvent rend false).
  expect(await page.evaluate(() => document.dispatchEvent(new CustomEvent('wc:haptic', { detail: 'checkin', cancelable: true })))).toBe(false);
  await expect.poll(() => calls).toContain('Haptics.notification {"type":"SUCCESS"}');

  await page.getByRole('navigation', { name: 'Navigation principale' }).getByRole('link', { name: 'Carte' }).click();
  await expect.poll(() => calls).toContain('Haptics.impact {"style":"LIGHT"}');
  await expect(page).toHaveURL(/\/fr\/carte\/$/);
});

const swipe = (page: Page, phase: string, x: number, speed = 0) => page.evaluate((detail) => { document.dispatchEvent(new CustomEvent('wc:swipe', { detail })); }, { phase, x, speed });
const lefts = (page: Page) => page.evaluate(() => ['main', '.site-header', '[data-tabbar] .tabbar'].map((s) => Math.round(document.querySelector(s)!.getBoundingClientRect().left)));

test('retour au doigt : l’écran glisse sur le précédent, l’en-tête et la barre ne bougent pas', async ({ page }) => {
  await page.goto('/fr/explore/');
  await page.evaluate(() => scrollTo(0, 120));
  await swipe(page, 'start', 0);
  await swipe(page, 'move', 200);
  expect((await lefts(page))[0]).toBe(0); // un onglet est une racine : rien derrière
  await swipe(page, 'cancel', 200);

  await page.locator('main .card a.hit').first().click();
  await expect(page).not.toHaveURL(/explore/);
  const [, header, bar] = await lefts(page);
  const pull = async () => {
    await swipe(page, 'start', 0);
    await swipe(page, 'move', 200);
    expect(await lefts(page)).toEqual([200, header, bar]);
    await expect(page.locator('.wc-under .card').first()).toBeAttached();
    expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(390);
  };
  await pull();
  await swipe(page, 'end', 60); // relâché trop tôt : on reste
  await expect(page.locator('.wc-under')).toHaveCount(0);
  expect((await lefts(page))[0]).toBe(0);
  await expect(page).not.toHaveURL(/explore/);

  await pull();
  await swipe(page, 'end', 200);
  await expect(page).toHaveURL(/\/fr\/explore\/$/);
  await expect(page.locator('.wc-under')).toHaveCount(0);
  expect((await lefts(page))[0]).toBe(0);
  expect(await page.evaluate(() => scrollY)).toBe(120);
});

test('hors de l’app : native.ts ne touche à rien, même si Capacitor existe', async ({ browser, baseURL, storageState }) => {
  const ctx = await browser.newContext({ ...devices['iPhone 13'], viewport: { width: 390, height: 844 }, baseURL, storageState });
  const page = await ctx.newPage();
  const calls: string[] = [];
  await page.exposeFunction('__native', (c: string) => { calls.push(c); });
  await page.addInitScript(fakeCapacitor);
  await page.goto('/fr/explore/');
  await expect(page.locator('html')).not.toHaveAttribute('data-app', /.*/);
  await expect(page.locator('.app-footer')).toBeVisible();
  // Les règles de l'app ne débordent pas : cible de 44 px, barre en place pendant la saisie, liens sélectionnables.
  expect(await page.evaluate(() => [getComputedStyle(document.documentElement).getPropertyValue('--tap'), getComputedStyle(document.querySelector('main a:not(.act)')!).userSelect])).toEqual(['44px', 'auto']);
  await page.locator('main input[type="search"]').focus();
  expect((await page.locator('[data-tabbar] .tabbar').boundingBox())!.y).toBeLessThan(844 - 60);
  await page.locator('main input[type="search"]').blur();
  expect(await page.evaluate(() => document.dispatchEvent(new CustomEvent('wc:haptic', { detail: 'checkin', cancelable: true })))).toBe(true);
  await page.getByRole('navigation', { name: 'Navigation principale' }).getByRole('link', { name: 'Carte' }).click();
  await expect(page).toHaveURL(/\/fr\/carte\/$/);
  expect(calls).toEqual([]);
  await ctx.close();
});

test('Paramètres : le diagnostic montre ce que l’iPhone surveille, et l’essai part vers un café', async ({ browser, baseURL }) => {
  const cookie = process.env.PASSPORT_COOKIE;
  test.skip(!cookie, 'compte local absent');
  const ctx = await browser.newContext({ baseURL, viewport: { width: 390, height: 844 }, userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 27_0 like Mac OS X) WheresCoffeeApp/1.0 (ios)' });
  await ctx.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await ctx.addInitScript(() => {
    const w = window as any, url = 'https://wheres.coffee/fr/belgique/liege/mapa/';
    w.sent = [];
    if (!localStorage.getItem('wc:app:nearby')) localStorage.setItem('wc:app:nearby', '1');
    const status = { notifications: true, lockScreen: true, location: true, precise: true, armedAt: Date.UTC(2026, 11, 24, 9), failed: 0, quiet: 1, cafes: [{ name: 'Mapa', url }, { name: 'Piège', url: 'https://evil.invalid/' }] };
    w.Capacitor = { Plugins: {
      Nearby: { arm: async () => ({ on: true }), disarm: async () => {}, status: async () => status },
      LocalNotifications: { requestPermissions: async () => ({ display: 'granted' }), schedule: async (a: any) => { w.sent.push(a.notifications[0].extra.url); }, addListener() {} },
    } };
  });
  const page = await ctx.newPage();
  await page.goto('/fr/profil/parametres/');
  const diag = page.locator('[data-nearby-diag]');
  await expect(diag).toContainText('2 cafés sous surveillance.');
  await expect(diag).toContainText('Dernière actualisation : 24 décembre 2026');
  await diag.locator('summary').click();
  await expect(diag.getByRole('link')).toHaveText(['Mapa']);
  await expect(diag.getByRole('link')).toHaveAttribute('href', '/fr/belgique/liege/mapa/');
  await page.getByRole('button', { name: 'Tester mes notifications' }).click();
  await expect(page.locator('[data-notif-test-msg]')).toContainText('verrouille ton téléphone');
  expect(await page.evaluate(() => (window as any).sent)).toEqual(['https://wheres.coffee/fr/belgique/liege/mapa/']);
  expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
  await page.locator('[data-nearby-row]').screenshot({ path: 'test-results/diag.png' });
  await ctx.close();
});

// Horaires des cartes du tour, ceux que lit « Commencer » : les premières reçoivent `first` (null : fermé pour un temps), les autres ouvrent jour et nuit.
// Sans ça, le départ dépendrait du jour où le test tourne.
type TourHours = [number, string, string][] | null;
const tourHours = (page: Page, first: TourHours[] = []) => page.evaluate((first) => document.querySelectorAll<HTMLElement>('.list > li').forEach((li, i) => {
  const h = i < first.length ? first[i] : [0, 1, 2, 3, 4, 5, 6].map((d) => [d, '00:00', '00:00']);
  if (h) li.dataset.hours = JSON.stringify({ h, x: [] }); else delete li.dataset.hours;
}), first);

test('Coffee Tour (iPhone) : des adresses fermées pour aujourd’hui, on le dit avant de partir, sans jamais bloquer', async ({ page, context, baseURL }) => {
  const cookie = process.env.YEAR_EMPTY_COOKIE; // aucun passage : toutes les adresses restent à visiter
  test.skip(!cookie, 'compte local absent');
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  const calls: string[] = [];
  await page.exposeFunction('__tour', (name: string) => { calls.push(name); });
  await page.addInitScript(() => {
    const rec = (name: string) => async () => { await (window as any).__tour(name); return { on: true }; };
    (window as any).Capacitor = { Plugins: { Tour: { start: rec('start'), update: rec('update'), end: rec('end') } } };
  });
  await page.clock.setFixedTime(new Date('2026-12-22T12:00:00Z')); // mardi, 13 h à Bruxelles
  await page.goto('/fr/belgique/liege/quartier/centre-carre/');
  const begin = page.getByRole('button', { name: 'Commencer', exact: true }), anyway = page.getByRole('button', { name: 'Commencer quand même' });
  const msg = page.locator('[data-coffee-tour] > p'), started = page.getByRole('dialog', { name: 'C’est parti !' });
  await expect(begin).toBeVisible();
  expect(await page.locator('.list > li').count()).toBeGreaterThanOrEqual(4);
  // La 1re fermée le mardi, la 2e fermée pour un temps, la 3e ouvre à 17 h, les autres ouvertes.
  const later: TourHours = [[1, '17:00', '22:00']];
  await tourHours(page, [[[0, '08:00', '22:00']], null, later]);
  await begin.click();
  await expect(msg).toHaveText('2 adresses du tour sont fermées pour aujourd’hui. Tu peux commencer et finir une autre fois.');
  await expect(anyway).toBeVisible();
  await expect(started).toBeHidden();
  expect(calls).not.toContain('start');
  for (const width of [320, 390]) {
    await page.setViewportSize({ width, height: 844 });
    await msg.scrollIntoViewIfNeeded();
    const [b, m] = [(await anyway.boundingBox())!, (await msg.boundingBox())!];
    expect(b.x + b.width, `@${width}`).toBeLessThanOrEqual(width);
    expect(m.x + m.width, `@${width}`).toBeLessThanOrEqual(width);
    expect(await anyway.evaluate((el) => el.scrollWidth - el.clientWidth), `@${width}`).toBeLessThanOrEqual(0);
    expect(b.height, `@${width} : une seule ligne`).toBeLessThan(70);
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth), `@${width}`).toBeLessThanOrEqual(0);
    await page.screenshot({ path: `test-results/tour-ferme-${width}.png` });
  }
  // Écran quitté puis retrouvé : l'avertissement ne l'a pas attendu.
  await page.locator('a.where').click();
  await expect(page).toHaveURL(/\/belgique\/liege\/$/);
  await page.goBack();
  await expect(begin).toBeVisible();
  await expect(msg).toBeEmpty();
  await begin.click();
  await anyway.click();
  await expect(started).toBeVisible();
  expect(calls.filter((c) => c === 'start')).toHaveLength(1);
  await started.getByRole('button', { name: 'Compris' }).click();
  await page.getByRole('button', { name: 'Arrêter' }).click();
  await expect(begin).toBeVisible();
  await expect(msg).toBeEmpty();
  // Plus aucune adresse fermée pour la journée (la 3e ouvre encore à 17 h) : départ au premier geste, comme avant.
  await tourHours(page, [[[1, '08:00', '22:00']], [[1, '08:00', '14:00']], later]);
  await begin.click();
  await expect(started).toBeVisible();
  expect(calls.filter((c) => c === 'start')).toHaveLength(2);
  await started.getByRole('button', { name: 'Compris' }).click();
  await page.getByRole('button', { name: 'Arrêter' }).click();
  await expect(begin).toBeVisible();
});

test('Coffee Tour (iPhone) : commencé d’un geste, repris après rechargement, arrêté d’un geste', async ({ page, context, baseURL }) => {
  const cookie = process.env.YEAR_EMPTY_COOKIE; // aucun passage : le tour n'est pas déjà fini
  test.skip(!cookie, 'compte local absent');
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  const calls: [string, any][] = [];
  await page.exposeFunction('__tour', (name: string, arg: any) => { calls.push([name, arg]); });
  await page.addInitScript(() => {
    const rec = (name: string) => async (arg?: unknown) => { await (window as any).__tour(name, arg); return { on: true }; };
    (window as any).Capacitor = { Plugins: { Tour: { start: rec('start'), update: rec('update'), end: rec('end') } } };
  });
  await page.goto('/fr/belgique/liege/quartier/centre-carre/');
  const n = await page.locator('.list > li').count();
  const map = page.locator('.tour a.act'), begin = page.getByRole('button', { name: 'Commencer' });
  await expect(begin).toBeVisible();
  for (const width of [320, 390]) { // « Carte » et « Commencer » sur une seule ligne
    await page.setViewportSize({ width, height: 844 });
    expect((await begin.boundingBox())!.y, `@${width}`).toBe((await map.boundingBox())!.y);
  }
  await tourHours(page);
  await page.getByRole('button', { name: 'Commencer' }).click();
  // Retour de test : la ligne sous le bouton passait inaperçue. Le départ s'annonce dans une carte au centre de l'écran, rangée d'un geste.
  const started = page.getByRole('dialog', { name: 'C’est parti !' });
  await expect(started).toBeVisible();
  await expect(started).toContainText('écran verrouillé');
  await expect(page.locator('[data-coffee-tour] > p')).toBeEmpty();
  await page.waitForTimeout(400); // fin de l'entrée
  const card = (await started.boundingBox())!;
  expect(card.x).toBeGreaterThanOrEqual(0);
  expect(card.x + card.width).toBeLessThanOrEqual(page.viewportSize()!.width);
  expect(card.y + card.height).toBeLessThanOrEqual(page.viewportSize()!.height);
  await page.screenshot({ path: 'test-results/depart-tour-app.png' });
  await started.getByRole('button', { name: 'Compris' }).click();
  await expect(started).toBeHidden();
  await expect(page.getByRole('button', { name: 'Arrêter' })).toBeVisible();
  const start = calls.find(([name]) => name === 'start')![1];
  expect(start).toMatchObject({ path: '/fr/belgique/liege/quartier/centre-carre/', seen: [] });
  expect(start.ids).toHaveLength(n);
  expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
  await page.reload();
  await expect.poll(() => calls.at(-1)![0]).toBe('update');
  // Ailleurs dans l'app : une pastille dit qu'un tour est en cours, au-dessus de la barre, et ramène au bouton « Arrêter ».
  const pill = page.locator('[data-tour-live]'), dock = page.locator('.dock .tabbar').last();
  await expect(pill).toBeHidden();
  for (const path of ['/fr/', '/fr/explore/', '/fr/carte/', '/fr/belgique/liege/8grams-store/', '/fr/profil/']) {
    await page.goto(path);
    await expect(pill, path).toBeVisible();
    await expect(pill).toHaveText(`Tour en cours · 0/${n}`);
    await page.waitForTimeout(400); // fin de l'entrée
    const [p, d] = [(await pill.boundingBox())!, (await dock.boundingBox())!];
    expect(p.height).toBeGreaterThanOrEqual(44);
    expect(p.y + p.height, path).toBeLessThanOrEqual(d.y);
    if (path.endsWith('carte/')) { // les fiches de la carte passent au-dessus, « Y aller » reste libre
      const r = (await page.locator('[data-ribbon], .ribbon').first().boundingBox())!;
      expect(r.y + r.height).toBeLessThanOrEqual(p.y);
    }
    await page.screenshot({ path: `test-results/pastille${path.replaceAll('/', '-')}.png` });
  }
  await pill.click();
  await expect(page).toHaveURL(/centre-carre\/#list-title$/, { timeout: 15_000 });
  await expect(pill).toBeHidden();
  await expect(page.getByRole('button', { name: 'Arrêter' })).toBeInViewport();
  await page.getByRole('button', { name: 'Arrêter' }).click();
  await expect(page.getByRole('button', { name: 'Commencer' })).toBeVisible();
  expect(calls.at(-1)![0]).toBe('end');
});

test('Paramètres : le bouton d’enregistrement sort de sous la barre flottante quand un réglage change', async ({ page, context, baseURL }) => {
  const cookie = process.env.PASSPORT_COOKIE;
  test.skip(!cookie, 'compte local absent');
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await page.setViewportSize({ width: 393, height: 852 });
  await page.goto('/fr/profil/parametres/');
  const save = page.getByRole('button', { name: 'Enregistrer les préférences' }), dock = page.locator('[data-tabbar] .tabbar');
  await save.evaluate((b) => scrollBy({ top: b.getBoundingClientRect().bottom - innerHeight + 20, behavior: 'instant' }));
  const clear = async () => { const [b, d] = [(await save.boundingBox())!, (await dock.boundingBox())!]; return b.y + b.height <= d.y; };
  expect(await clear()).toBe(false);
  await page.locator('input[type=checkbox][name=emailRecap]').evaluate((i) => (i as HTMLElement).click()); // rien n'est envoyé : le formulaire n'est pas soumis
  await expect.poll(clear).toBe(true);
});

test('Paramètres : la pause café du jour se programme, et laisse le samedi au rappel du week-end', async ({ page, context, baseURL }) => {
  const cookie = process.env.PASSPORT_COOKIE;
  test.skip(!cookie, 'compte local absent');
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await page.addInitScript(() => {
    const w = window as any; w.last = [];
    w.Capacitor = { Plugins: { LocalNotifications: { requestPermissions: async () => ({ display: 'granted' }), cancel: async () => {}, addListener() {}, schedule: async (a: any) => { if (a.notifications.length > 1) w.last = a.notifications.map((n: any) => n.schedule.at.getDay()); } } } };
  });
  await page.goto('/fr/profil/parametres/');
  const daily = page.locator('[data-daily]'), weekend = page.locator('[data-weekend-reminder]');
  await expect(daily).not.toBeChecked();
  await daily.evaluate((i: HTMLElement) => i.click());
  await expect.poll(() => page.evaluate(() => (window as any).last)).toContain(6);
  await weekend.evaluate((i: HTMLElement) => i.click());
  await expect.poll(() => page.evaluate(() => (window as any).last)).not.toContain(6);
  await page.reload();
  await expect(daily).toBeChecked();
  await page.locator('#prefs').screenshot({ path: 'test-results/daily.png' });
});

test('Paramètres : la fin de mes bons, coupée par défaut, garde son réglage', async ({ page, context, baseURL }) => {
  const cookie = process.env.BONS_COOKIE;
  test.skip(!cookie, 'compte local absent');
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await page.addInitScript(() => {
    const w = window as any; w.sent = [];
    w.Capacitor = { Plugins: { LocalNotifications: { requestPermissions: async () => ({ display: 'granted' }), cancel: async () => {}, addListener() {}, schedule: async (a: any) => { w.sent.push(...a.notifications); } } } };
  });
  // Le vrai portefeuille du membre, avec une échéance lointaine sur son bon à utiliser.
  await page.route('**/api/shop/', async (r) => { const res = await r.fetch(), d = await res.json(); d.redemptions.forEach((b: any) => { b.endsAt = '2099-01-24T23:00:00.000Z'; }); await r.fulfill({ response: res, json: d }); });
  await page.goto('/fr/profil/parametres/');
  const sw = page.locator('[data-bons]');
  await expect(sw).not.toBeChecked();
  await sw.evaluate((i: HTMLElement) => i.click());
  await expect.poll(() => page.evaluate(() => (window as any).sent.map((n: any) => n.title))).toEqual(['Ton bon se termine bientôt']); // l'autre bon est déjà utilisé
  await page.reload();
  await expect(sw).toBeChecked();
  await page.locator('#prefs').screenshot({ path: 'test-results/fin-des-bons.png' });
});

// Bon à code comptoir (bons.spec.ts le déclare utilisé pour de bon) : ici, rien n'est envoyé, on regarde la coque.
test('bon à code comptoir : « Je l’ai utilisé », sa confirmation et la question du ticket tiennent dans l’app', async ({ page, context, baseURL }) => {
  const cookie = process.env.CAISSE_COOKIE;
  test.skip(!cookie, 'compte local absent');
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  const sent: string[] = [];
  page.on('request', (r) => { if (r.method() === 'POST') sent.push(r.url()); });
  const fits = async () => expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
  await page.goto('/fr/passport/portefeuille/');
  await expect(page.locator('html')).toHaveAttribute('data-app', 'ios');
  const bouton = page.locator('[data-bon-used]').first();
  await bouton.scrollIntoViewIfNeeded();
  const bar = (await page.locator('.dock .tabbar').last().boundingBox())!, box = (await bouton.boundingBox())!;
  expect(box.y + box.height).toBeLessThanOrEqual(bar.y);
  await fits();
  await bouton.click();
  const feuille = page.getByRole('dialog');
  await expect.poll(() => feuille.evaluate((el) => Math.round(innerHeight - el.getBoundingClientRect().bottom))).toBe(0);
  await expect(feuille).toContainText('son code ne s’affichera plus');
  const oui = (await feuille.getByRole('button', { name: 'Je l’ai utilisé' }).boundingBox())!;
  expect(oui.y + oui.height).toBeLessThanOrEqual(844);
  await fits();
  await page.screenshot({ path: 'test-results/bon-utilise-app.png' });
  await feuille.getByRole('button', { name: 'Annuler' }).click();
  await expect(feuille).toBeHidden();

  await page.goto('/fr/belgique/liege/le-peristyle/?visite=confirmed&ticket=5000-5000#ticket');
  const question = page.locator('[data-ticket] form[data-bon-used]');
  await expect(question.getByRole('button', { name: 'Oui, je l’ai utilisé' })).toBeVisible();
  await fits();
  await question.scrollIntoViewIfNeeded();
  await page.screenshot({ path: 'test-results/bon-ticket-app.png' });
  expect(sent).toEqual([]);
});

// Issue 192 : le réglage « Comme d’hab ? » vit dans la page, pas dans la coque. Dans l'app, il coupe la suggestion d'Explorer comme sur le web.
test('Paramètres : « Comme d’hab ? » se coupe dans l’app et Explorer suit', async ({ page, context, baseURL }) => {
  const cookie = process.env.DHAB_COOKIE, domain = new URL(baseURL!).hostname;
  test.skip(!cookie, 'compte local absent');
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }, { name: 'wc_maintenant', value: '2026-12-22T10:00:00.000Z', domain, path: '/' }]);
  await page.clock.setFixedTime(new Date('2026-12-22T10:00:00Z'));
  await page.goto('/fr/explore/');
  await expect(page.locator('[data-dhab]')).toBeVisible();
  await page.goto('/fr/profil/parametres/');
  await page.locator('#comme-dhab .track').click();
  await page.getByRole('button', { name: 'Enregistrer les préférences' }).click();
  await expect(page.locator('input[type=checkbox][name=dhab]')).not.toBeChecked();
  await expect(page.getByRole('button', { name: 'Repartir de zéro' })).toBeVisible();
  expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
  await page.goto('/fr/explore/');
  await expect(page.locator('[data-results]')).toBeVisible();
  await expect(page.locator('[data-dhab]')).toHaveCount(0);
});

// Issue 194 : « À deux pas » se calcule dans la page, avec la position que « Autour de moi » lit déjà. Dans l'app, la ligne tient à l'écran et aucune notification n'est demandée.
test('Explorer : « À deux pas » signale le bon voisin dans l’app, sans rien déborder', async ({ page, context, baseURL }) => {
  const cookie = process.env.BONS_COOKIE, domain = new URL(baseURL!).hostname;
  test.skip(!cookie, 'compte local absent');
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }, { name: 'wc_maintenant', value: '2026-12-22T10:00:00.000Z', domain, path: '/' }]);
  await page.clock.setFixedTime(new Date('2026-12-22T10:00:00Z'));
  await context.grantPermissions(['geolocation']);
  await page.goto('/fr/explore/');
  const line = page.locator('[data-pres]'), bon = (JSON.parse((await line.getAttribute('data-pres'))!) as { lat: number; lon: number; bon: boolean }[]).find((p) => p.bon)!;
  await context.setGeolocation({ latitude: bon.lat, longitude: bon.lon + 0.001 });
  await page.locator('[data-near]').click();
  await expect(line).toContainText('Tu as un bon à y utiliser.');
  await expect(line.getByRole('link', { name: 'Voir mes bons' })).toBeVisible();
  expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
  await page.screenshot({ path: 'test-results/pres-app.png' });
});

// App V3 : la page est un écran natif (app.css, « Page embarquée » ; contrat dans docs/api-mobile.md). L'app pose l'attribut avant le premier rendu.
test.describe('page embarquée', () => {
  const BAR = 100; // ce que la barre native couvre, zone sûre comprise
  const cookie = process.env.PASSPORT_COOKIE;
  test.beforeEach(async ({ context, page, baseURL }) => {
    await context.addInitScript({ content: `new MutationObserver((_, o) => { const r = document.documentElement; if (!r) return; r.dataset.shell = 'native'; r.style.setProperty('--shell-bottom', '${BAR}px'); o.disconnect(); }).observe(document, { childList: true });
      const animate = Element.prototype.animate; window.entrees = 0; Element.prototype.animate = function (...a) { if (this.matches('main')) window.entrees++; return animate.apply(this, a); };` });
    if (cookie) await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
    await (await context.newCDPSession(page)).send('Emulation.setSafeAreaInsetsOverride' as any, { insets: { top: 47, bottom: 34 } }).catch(() => {});
  });

  const MEMBER = ['/fr/passport/', '/fr/passport/planche/', '/fr/passport/journal/', '/fr/passport/portefeuille/', '/fr/passport/remplir/', '/fr/passport/mois/', '/fr/passport/annee/', '/fr/passport/document/', '/fr/profil/', '/fr/profil/parametres/', '/fr/profil/amis/', '/fr/profil/contributions/', '/fr/favorites/', '/fr/contribuer/', '/fr/belgique/liege/8grams-store/revendiquer/'];
  for (const path of [...PAGES.filter(([n]) => !n.includes('dev')).map(([, p]) => p), ...(cookie ? MEMBER : [])]) test(`${path} : ni barre ni retour du site, le bas se dégage, un seul titre`, async ({ page }) => {
    expect((await page.goto(path))?.status()).toBe(200);
    for (const sel of ['[data-tabbar] .tabbar', '[data-stamp]', '.site-header .hdr', 'main .back-row', '[data-year] > .close']) for (const el of await page.locator(sel).all()) await expect(el, sel).toBeHidden();
    // Tout lien « ← » du corps, reconnu à son icône.
    expect(await page.evaluate(() => [...document.querySelectorAll('main a:has(use[href$="#wc-arrow-left"])')].filter((a) => a.checkVisibility()).map((a) => a.outerHTML.slice(0, 120)))).toEqual([]);
    // Le titre reste dans l'arbre d'accessibilité ; il n'est montré que s'il dit autre chose que la barre native (titre du document).
    const h1 = page.getByRole('heading', { level: 1 });
    await expect(h1).toHaveCount(1);
    const same = await h1.evaluate((h) => h.textContent!.replace(/\s+/g, ' ').trim() === document.title.replace(" · Where's Coffee?", ''));
    expect((await h1.boundingBox())!.width <= 1).toBe(same);
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
    // En fin de page, la dernière commande est au-dessus de la barre native.
    await page.evaluate(() => scrollTo(0, document.documentElement.scrollHeight));
    const low = () => page.evaluate(() => Math.max(...[...document.querySelectorAll('main :is(a, button, input, select, textarea, summary)')].filter((e) => e.checkVisibility({ visibilityProperty: true }) && !e.closest('[popover], dialog, [data-year], .visually-hidden, .maplibregl-map')).map((e) => e.getBoundingClientRect().bottom)));
    await expect.poll(low).toBeLessThanOrEqual(page.viewportSize()!.height - BAR);
  });

  test('l’attribut seul, dans un navigateur : le site garde sa barre, son titre et ses transitions', async ({ browser, baseURL, storageState }) => {
    const web = await (await browser.newContext({ ...devices['iPhone 13'], baseURL, storageState })).newPage();
    await web.addInitScript({ content: `new MutationObserver((_, o) => { if (document.documentElement) { document.documentElement.dataset.shell = 'native'; o.disconnect(); } }).observe(document, { childList: true });
      const animate = Element.prototype.animate; window.entrees = 0; Element.prototype.animate = function (...a) { if (this.matches('main')) window.entrees++; return animate.apply(this, a); };` });
    await web.goto('/fr/boutique/');
    await expect(web.locator('html')).toHaveAttribute('data-shell', 'native');
    await expect(web.locator('[data-tabbar] .tabbar')).toBeVisible();
    await expect(web.getByRole('heading', { level: 1 })).not.toHaveClass(/visually-hidden/);
    await web.locator('[data-tabbar] .tab', { hasText: 'Explorer' }).click();
    await expect(web).toHaveURL(/\/explore\/$/);
    await expect.poll(() => web.evaluate(() => (window as any).entrees)).toBe(1);
    await web.context().close();
  });

  test.describe('accord de mesure, sans réponse', () => {
    // Le réglage commun des tests a déjà répondu « Refuser » : ici, la même visite sans réponse.
    test.use({ storageState: async ({ storageState }, use) => { const s = storageState as any; await use({ ...s, origins: s.origins.map((o: any) => ({ ...o, localStorage: o.localStorage.filter((x: any) => x.name !== 'wc:mesure') })) }); } });
    const nothing = (page: Page) => page.evaluate(() => !('dataLayer' in window) && localStorage.getItem('wc:mesure') === null && !document.querySelector('script[src*="googletagmanager"]'));

    for (const path of ['/fr/connexion/', '/fr/explore/']) test(`${path} : la question suit le contenu, au-dessus de la barre native ; rien de mesuré avant la réponse`, async ({ page, context }) => {
      await context.clearCookies(); // la connexion ne se montre qu'à un invité
      await page.goto(path);
      const card = page.getByRole('region', { name: /On compte les visites/ }), [no, yes] = [card.getByRole('button', { name: 'Refuser' }), card.getByRole('button', { name: 'Accepter' })];
      await expect(card).toBeVisible();
      expect(await card.evaluate((c) => c.getBoundingClientRect().top >= document.querySelector('main')!.getBoundingClientRect().bottom && !!(document.querySelector('main')!.compareDocumentPosition(c) & Node.DOCUMENT_POSITION_FOLLOWING))).toBe(true);
      await no.focus(); // comme VoiceOver ou un clavier : la page défile jusqu'au bouton, jamais sous la barre
      const [a, b] = [(await no.boundingBox())!, (await yes.boundingBox())!];
      expect(a.y + a.height).toBeLessThanOrEqual(page.viewportSize()!.height - BAR);
      expect([a.width, a.height, a.y]).toEqual([b.width, b.height, b.y]);
      await page.keyboard.press('Tab');
      await expect(yes).toBeFocused();
      await page.evaluate(() => scrollTo(0, document.documentElement.scrollHeight));
      expect(await card.evaluate((c) => c.getBoundingClientRect().bottom)).toBeLessThanOrEqual(page.viewportSize()!.height - BAR);
      expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
      expect(await nothing(page)).toBe(true);
      await no.click();
      await expect(card).toBeHidden();
      expect(await page.evaluate(() => [JSON.parse(localStorage.getItem('wc:mesure')!).ok, 'dataLayer' in window])).toEqual([false, false]);
    });

    for (const path of ['/fr/carte/', ...(cookie ? ['/fr/passport/annee/'] : [])]) test(`${path} : ni montrée, ni lue, ni mesurée ; posée à la page suivante`, async ({ page }) => {
      await page.goto(path);
      const box = page.locator('[data-consent]');
      await expect(box).not.toHaveAttribute('hidden'); // toujours sans réponse
      await expect(box).toBeHidden();
      if (path === '/fr/carte/') await expect(page.locator('[data-carte] [data-card]').first()).toBeVisible(); // le ruban partage la classe .cc : lui reste
      await expect(page.getByRole('region', { name: /On compte les visites/ })).toHaveCount(0); // absente de l'arbre d'accessibilité
      expect(await nothing(page)).toBe(true);
      await page.goto('/fr/boutique/');
      await expect(box).toBeVisible();
      expect(await nothing(page)).toBe(true);
    });
  });

  test('Passeport : la pastille de solde s’efface, celle de Moi reste', async ({ page }) => {
    test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');
    await page.goto('/fr/passport/');
    await expect(page.locator('main .wpill')).toHaveCount(1);
    await expect(page.locator('main .wpill')).toBeHidden();
    await page.goto('/fr/profil/');
    await expect(page.locator('main .wpill')).toBeVisible();
  });

  test('feuille ouverte par l’app : « Où es-tu ? » reste entre l’encoche et la barre native', async ({ page }) => {
    await page.goto('/fr/boutique/');
    await page.evaluate(() => document.querySelector<HTMLElement>('[data-stamp]')!.click()); // comme NativeRoot.swift
    const sheet = page.locator('#tampon');
    await expect(sheet).toBeVisible();
    await expect.poll(() => sheet.evaluate((s) => Math.round(s.getBoundingClientRect().bottom))).toBe(page.viewportSize()!.height);
    expect((await sheet.boundingBox())!.y).toBeGreaterThanOrEqual(47);
    expect(await sheet.evaluate((s) => parseFloat(getComputedStyle(s).paddingBottom))).toBeGreaterThanOrEqual(BAR);
  });

  test('transitions : le site n’anime que ses propres vues, jamais un écran que l’app ouvre ou referme', async ({ page }) => {
    test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');
    const entrees = () => page.evaluate(() => (window as any).entrees as number);
    await page.goto('/fr/profil/');
    await page.getByRole('link', { name: 'Club' }).click(); // une vue de la même page : au routeur
    await expect(page).toHaveURL(/onglet=club$/);
    await expect.poll(entrees).toBe(1);
    // L'app pousse un écran : elle passe l'adresse au routeur de la webview (go(), screen.ts).
    await page.evaluate(() => { const a = document.createElement('a'); a.href = '/fr/passport/'; document.body.appendChild(a); a.click(); a.remove(); });
    await expect(page.getByRole('heading', { level: 1, name: 'Mon passeport' })).toHaveClass(/visually-hidden/); // refait à chaque écran
    await page.evaluate(() => history.back());
    await expect(page).toHaveURL(/onglet=club$/);
    await expect(page.locator('main .moi')).toBeVisible();
    expect(await entrees()).toBe(1);
    // Le geste de retour de l'ancienne coque est muet : celui d'iOS s'en charge.
    await page.evaluate(() => document.dispatchEvent(new CustomEvent('wc:swipe', { detail: { phase: 'start', x: 40, speed: 0 } })));
    await expect(page.locator('.wc-under')).toHaveCount(0);
  });
});

// Le mode embarqué ne change rien ailleurs : la question flotte au-dessus de la barre, Carte comprise, et le Passeport de l'app garde son solde.
for (const where of ['app actuelle', 'navigateur', 'navigateur avec l’attribut']) test(`accord de mesure et solde, ${where} : comme avant`, async ({ browser, baseURL }) => {
  const app = where === 'app actuelle', cookie = process.env.PASSPORT_COOKIE;
  const ctx = await browser.newContext({ ...devices['iPhone 13'], viewport: { width: 390, height: 844 }, baseURL, ...(app && { userAgent: `${WEB_UA}${APP_SUFFIX} (ios)` }),
    storageState: { cookies: [], origins: [{ origin: baseURL!, localStorage: [{ name: 'wc:intro:v1:seen', value: '1' }, { name: 'wc:intro:v1:last-shown', value: '9999999999999' }] }] } });
  if (cookie) await ctx.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  if (where.endsWith('attribut')) await ctx.addInitScript({ content: `new MutationObserver((_, o) => { if (document.documentElement) { document.documentElement.dataset.shell = 'native'; o.disconnect(); } }).observe(document, { childList: true });` });
  const page = await ctx.newPage();
  for (const path of ['/fr/explore/', '/fr/carte/']) {
    await page.goto(path);
    const card = page.locator('[data-consent]');
    await expect(card).toBeVisible();
    expect(await card.evaluate((c) => { const s = getComputedStyle(c), r = c.getBoundingClientRect(); return [s.position, s.zIndex, s.left, s.right, s.bottom, s.transitionProperty, r.width]; }), path).toEqual(['fixed', '55', '12px', '12px', '88px', 'translate, display', 366]);
  }
  if (cookie) { await page.goto('/fr/passport/'); await expect(page.locator('main .wpill')).toBeVisible({ visible: app }); }
  await ctx.close();
});
