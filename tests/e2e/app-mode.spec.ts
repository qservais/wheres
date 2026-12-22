import { test, expect, devices, type Page } from '@playwright/test';

// Mode app : les mêmes pages, vues avec l'User-Agent de la coque Capacitor (projet « app » de playwright.config.ts).
// Règle de parité (docs/superpowers/specs/2026-12-22-app-mobile-design.md) : toute nouvelle page s'ajoute à PAGES.
const PAGES = [
  ['accueil', '/fr/'],
  ['explore', '/fr/explore/'],
  ['carte', '/fr/carte/'],
  ['fiche café', '/fr/belgique/liege/8grams-store/'],
  ['classement', '/fr/classement/'],
  ['boutique', '/fr/boutique/'],
] as const;
const WEB_UA = devices['iPhone 13'].userAgent;
const APP_SUFFIX = ' WheresCoffeeApp/1.0';

/** Le chrome de l'app : data-app posé, pied de page éditorial masqué, en-tête allégé, barre flottante en bas, rien qui déborde. */
async function expectAppChrome(page: Page, { footer = true } = {}) {
  await expect(page.locator('html')).toHaveAttribute('data-app', 'ios');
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

test('passeport anonyme : envoi vers la connexion, toujours en mode app', async ({ page }) => {
  await page.goto('/fr/passport/');
  await expect(page).toHaveURL(/\/fr\/connexion\/\?next=%2Ffr%2Fpassport%2F/);
  await expectAppChrome(page);
  await expect(page.getByRole('navigation', { name: 'Navigation principale' }).getByRole('link')).toHaveText([/Explorer/, /Carte/, /Passeport/, /Moi/]);
});

test('Moi : la ligne légale compacte reste (confidentialité accessible dans l’app)', async ({ page }) => {
  await page.goto('/fr/profil/');
  await expect(page.locator('html')).toHaveAttribute('data-app', 'ios');
  await expect(page.locator('.app-footer.compact').getByRole('link', { name: 'Confidentialité' })).toBeVisible();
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
  expect(await css('main a', '-webkit-tap-highlight-color')).toBe('rgba(0, 0, 0, 0)');
  expect(await css('html', 'overscroll-behavior-x')).toBe('none');
});

test('Android : data-app="android"', async ({ browser, baseURL, storageState }) => {
  const ctx = await browser.newContext({ ...devices['Pixel 7'], userAgent: `${devices['Pixel 7'].userAgent}${APP_SUFFIX} (android)`, baseURL, storageState });
  const page = await ctx.newPage();
  await page.goto('/fr/');
  await expect(page.locator('html')).toHaveAttribute('data-app', 'android');
  await expect(page.locator('.app-footer')).toBeHidden();
  await ctx.close();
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
  expect(await page.evaluate(() => document.dispatchEvent(new CustomEvent('wc:haptic', { detail: 'checkin', cancelable: true })))).toBe(true);
  await page.getByRole('navigation', { name: 'Navigation principale' }).getByRole('link', { name: 'Carte' }).click();
  await expect(page).toHaveURL(/\/fr\/carte\/$/);
  expect(calls).toEqual([]);
  await ctx.close();
});
