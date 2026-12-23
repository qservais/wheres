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
  ['fiche café scannée', '/fr/belgique/liege/8grams-store/?scan=1'],
  ['classement', '/fr/classement/'],
  ['boutique', '/fr/boutique/'],
] as const;
const WEB_UA = devices['iPhone 13'].userAgent;
const APP_SUFFIX = ' WheresCoffeeApp/1.0';

/** Le chrome de l'app : data-app posé, pied de page éditorial masqué, en-tête allégé, barre flottante en bas, rien qui déborde. */
async function expectAppChrome(page: Page, { footer = true } = {}) {
  await expect(page.locator('html')).toHaveAttribute('data-app', 'ios');
  await expect(page.locator('meta[name="viewport"]')).toHaveAttribute('content', /viewport-fit=cover,maximum-scale=1,user-scalable=no$/); // la page ne se zoome pas, seule la carte
  // Le pied de page est bien dans le HTML (le même que sur le web) ; c'est le CSS de l'app qui le retire.
  await expect(page.locator('.app-footer')).toHaveCount(footer ? 1 : 0);
  await expect(page.locator('.app-footer')).toBeHidden();
  await expect(page.getByRole('link', { name: "Accueil Where's Coffee?" })).toBeVisible();
  await expect(page.locator('.site-header .top-nav')).toBeHidden();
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

test('cache : le serveur rend le même HTML avec ou sans l’User-Agent de l’app', async ({ request }) => {
  const [app, web] = await Promise.all([request.get('/fr/explore/'), request.get('/fr/explore/', { headers: { 'user-agent': WEB_UA } })]);
  for (const html of [await app.text(), await web.text()]) {
    expect(html.match(/<html[^>]*>/)![0]).not.toContain('data-app'); // jamais rendu côté serveur
    expect(html).toContain('class="app-footer');
    expect(html).toContain('WheresCoffeeApp'); // le script du <head>, servi à tout le monde
  }
});

test('zones sûres : l’en-tête passe sous l’encoche, la barre reste au-dessus de la barre d’accueil', async ({ page }) => {
  const cdp = await page.context().newCDPSession(page);
  const ok = await cdp.send('Emulation.setSafeAreaInsetsOverride' as any, { insets: { top: 47, bottom: 34 } }).then(() => true, () => false);
  test.skip(!ok, 'ce Chromium ne sait pas simuler les zones sûres');
  await page.goto('/fr/explore/');
  const header = (await page.locator('.site-header').boundingBox())!;
  const logo = (await page.getByRole('link', { name: "Accueil Where's Coffee?" }).boundingBox())!;
  expect(header.y).toBe(0); // le papier couvre la zone de l'encoche
  expect(logo.y).toBeGreaterThanOrEqual(47);
  const bar = (await page.locator('[data-tabbar] .tabbar').boundingBox())!;
  expect(bar.y + bar.height).toBeLessThanOrEqual(page.viewportSize()!.height - 34);
  // Défilement : l'en-tête se resserre, mais jamais sous la barre d'état.
  await page.mouse.wheel(0, 600);
  await expect.poll(async () => (await page.getByRole('link', { name: "Accueil Where's Coffee?" }).locator('img:visible').boundingBox())!.y).toBeGreaterThanOrEqual(47);
});

test('chrome sans sélection ni voile au toucher, contenu texte sélectionnable', async ({ page }) => {
  await page.goto('/fr/');
  const css = (sel: string, prop: string) => page.locator(sel).first().evaluate((el, p) => getComputedStyle(el).getPropertyValue(p), prop);
  expect(await css('.site-header', 'user-select')).toBe('none');
  expect(await css('[data-tabbar]', 'user-select')).toBe('none');
  expect(await css('main .btn', 'user-select')).toBe('none');
  expect(await css('main p', 'user-select')).not.toBe('none');
  expect(await css('main a:not(.btn)', 'user-select')).toBe('none'); // un lien est une commande : pas de loupe de sélection à l'appui long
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
  expect((await page.locator('main button.chip').first().boundingBox())!.height).toBeGreaterThanOrEqual(48);
  expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
  await ctx.close();
});

/** Nom de l'animation d'entrée du contenu pendant une transition de vue lancée sur place (mêmes règles CSS qu'entre deux pages). */
const entryAnimation = (page: Page, types: string[] = []) => page.evaluate(async (types) => {
  const vt = (document as any).startViewTransition({ update: () => {}, types });
  await vt.ready;
  const out = [getComputedStyle(document.documentElement, '::view-transition-new(root)').animationName, getComputedStyle(document.documentElement).getPropertyValue('--nav-dir')];
  vt.skipTransition();
  await vt.finished;
  return out;
}, types);

test('transitions : fondu entre onglets, glissement vers une sous-page, sens inverse au retour', async ({ page }) => {
  await page.goto('/fr/explore/');
  expect(await entryAnimation(page)).toEqual(['vt-fade', '']); // onglet : fondu sur place, plus de montée de 8 px
  expect(await entryAnimation(page, ['back'])).toEqual(['app-nav-in', '-1']);
  // Sous-page (journal, paramètres… : derrière la connexion) : la barre y porte data-sub, c'est lui que la règle lit.
  await page.locator('.dock').evaluate((el) => el.setAttribute('data-sub', ''));
  expect(await entryAnimation(page)).toEqual(['app-nav-in', '']);
});

test('transitions, mouvement réduit : rien ne glisse, le fondu reste', async ({ page }) => {
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.goto('/fr/explore/');
  expect((await entryAnimation(page, ['back']))[0]).toBe('vt-fade');
});

test('retour dans l’historique : la transition d’arrivée porte le type « back »', async ({ page }) => {
  // Posé avant les scripts de la page : note les types de la transition d'arrivée, une fois celle-ci prête.
  await page.addInitScript(() => addEventListener('pagereveal', (e: any) => { const vt = e.viewTransition; vt?.ready.then(() => { (window as any).__types = [...vt.types]; }); }));
  await page.goto('/fr/profil/');
  await page.locator('main a.action-row', { hasText: 'Classement' }).click();
  await expect(page).toHaveURL(/\/fr\/classement\/$/);
  await page.goBack();
  await expect(page).toHaveURL(/\/fr\/profil\/$/);
  await expect.poll(() => page.evaluate(() => (window as any).__types)).toEqual(['back']);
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
  await hold('main a.act', () => expect(page.locator('main a.act').first()).toHaveCSS('opacity', '0.7'));
  await expect(page).toHaveURL(/\/fr\/explore\/$/);
  await expect(page.locator('main .card').first()).toHaveCSS('background-color', paper);
});

test('lien touché : il reste « appuyé » jusqu’à la page suivante, relâché au retour', async ({ page }) => {
  await page.goto('/fr/profil/');
  // La navigation est retenue par un écouteur placé après celui de l'app : on observe l'attente, sans dépendre du réseau ni du prérendu.
  await page.evaluate(() => addEventListener('click', (e) => e.preventDefault()));
  const link = page.locator('main a.action-row', { hasText: 'Classement' });
  const rest = await link.evaluate((el) => getComputedStyle(el).backgroundColor);
  await link.click();
  await expect(link).toHaveAttribute('data-going', '');
  await page.mouse.move(2, 2);
  expect(await link.evaluate((el) => getComputedStyle(el).backgroundColor)).not.toBe(rest);
  // Retour sur la page gardée en mémoire (pageshow) : plus rien n'est appuyé.
  await page.evaluate(() => dispatchEvent(new PageTransitionEvent('pageshow', { persisted: true })));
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
  await page.evaluate(() => { (window as any).__same = true; scrollTo(0, 900); });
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
  const cookie = process.env.PASSPORT_COOKIE;
  test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale pour le scanner');
  await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await context.grantPermissions(['geolocation']);
  await context.setGeolocation({ latitude: 0, longitude: 0, accuracy: 10 });
  await page.goto('/fr/passport/');
  await expect(page.locator('html')).toHaveAttribute('data-app', 'ios');
  await page.locator('header [data-scan-open]').click();
  const dlg = page.locator('dialog[data-scanner]');
  await dlg.getByRole('button', { name: 'Je suis sur place' }).click();
  await expect(dlg.getByRole('status')).toContainText('Aucun café à portée');
  await expect(dlg.locator('[data-qs-found] a')).toBeVisible();
  expect(await dlg.evaluate((d) => [document.documentElement.scrollWidth - innerWidth, d.scrollWidth - d.clientWidth])).toEqual([0, 0]);
});

// Pont natif : un faux window.Capacitor note les appels ; exposeFunction survit aux changements de page.
const fakeCapacitor = () => {
  const rec = (plugin: string, methods: string[]) => Object.fromEntries(methods.map((m) => [m, (a?: unknown) => { (window as any).__native(`${plugin}.${m} ${JSON.stringify(a ?? null)}`); return Promise.resolve({}); }]));
  (window as any).Capacitor = { Plugins: {
    StatusBar: rec('StatusBar', ['setStyle', 'setBackgroundColor']), SplashScreen: rec('SplashScreen', ['hide']),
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

test('hors de l’app : native.ts ne touche à rien, même si Capacitor existe', async ({ browser, baseURL, storageState }) => {
  const ctx = await browser.newContext({ ...devices['iPhone 13'], viewport: { width: 390, height: 844 }, baseURL, storageState });
  const page = await ctx.newPage();
  const calls: string[] = [];
  await page.exposeFunction('__native', (c: string) => { calls.push(c); });
  await page.addInitScript(fakeCapacitor);
  await page.goto('/fr/explore/');
  await expect(page.locator('html')).not.toHaveAttribute('data-app', /.*/);
  await expect(page.locator('.app-footer')).toBeVisible();
  // Les règles de l'app ne débordent pas : transitions du site entre deux pages (feuille qui monte, qui se retire au retour, qui arrive de côté entre onglets), cible de 44 px, barre en place pendant la saisie, liens sélectionnables.
  expect(await page.evaluate(() => document.querySelector('style[data-vt]')?.textContent)).toBe('@view-transition{navigation:none}'); // site : changement de page net, sans transition
  expect(await page.evaluate(() => [getComputedStyle(document.documentElement).getPropertyValue('--tap'), getComputedStyle(document.querySelector('main a:not(.btn)')!).userSelect])).toEqual(['44px', 'auto']);
  await page.locator('main input[type="search"]').focus();
  expect((await page.locator('[data-tabbar] .tabbar').boundingBox())!.y).toBeLessThan(844 - 60);
  await page.locator('main input[type="search"]').blur();
  expect(await page.evaluate(() => document.dispatchEvent(new CustomEvent('wc:haptic', { detail: 'checkin', cancelable: true })))).toBe(true);
  await page.getByRole('navigation', { name: 'Navigation principale' }).getByRole('link', { name: 'Carte' }).click();
  await expect(page).toHaveURL(/\/fr\/carte\/$/);
  expect(calls).toEqual([]);
  await ctx.close();
});
