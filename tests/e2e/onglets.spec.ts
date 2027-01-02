import { expect, test, type Page } from '@playwright/test';

// Navigation d'app (src/scripts/router.ts) dans le moteur de Safari et de l'app iPhone : un seul document, des écrans gardés en vie.
test.use({ viewport: { width: 390, height: 844 } });

const tab = (p: Page, name: string) => p.locator('[data-tabbar] .tab', { hasText: name });
/** Compte les vraies pages ouvertes et note les écrans lus. */
const watch = (p: Page) => {
  const seen = { pages: 0, reads: [] as string[] };
  p.on('request', (r) => {
    if (r.isNavigationRequest() && r.frame() === p.mainFrame()) seen.pages++;
    else if (r.headers()['x-wc-nav'] || r.headers()['x-wc-ahead']) seen.reads.push(new URL(r.url()).pathname);
  });
  return seen;
};
/** Page ouverte, et les trois autres onglets lus d'avance. */
const prepared = async (page: Page, path = '/fr/explore/') => {
  const got = new Set<string>();
  const all = page.waitForResponse((r) => { if (r.request().headers()['x-wc-ahead']) got.add(r.url()); return got.size >= 3; }, { timeout: 45_000 });
  await page.goto(path); await all; await page.waitForTimeout(700);
};

test('onglets : sans recharger ni relire, l’en-tête et la barre sont les mêmes ; titre, canonical et onglet courant suivent', async ({ page }) => {
  await prepared(page);
  const seen = watch(page);
  await page.evaluate(() => { (window as any).__shell = [document.querySelector('.site-header'), document.querySelector('.dock')]; });
  for (const [name, path, title] of [['Passeport', '/fr/passport/', /passeport/i], ['Moi', '/fr/profil/', /^Moi/], ['Explorer', '/fr/explore/', /^Explorer/]] as const) {
    await tab(page, name).click();
    await expect(page).toHaveURL(new RegExp(`${path}$`));
    await expect(page).toHaveTitle(title);
    await expect(page.locator('main')).toHaveCount(1);
    await expect(page.locator('.dock .tab[aria-current="page"]')).toHaveText(new RegExp(name));
    expect(await page.locator('link[rel="canonical"]').evaluateAll((l) => l.map((x) => new URL((x as HTMLLinkElement).href).pathname))).toEqual([path]);
  }
  expect(await page.evaluate(() => { const [h, d] = (window as any).__shell; return h === document.querySelector('.site-header') && d === document.querySelector('.dock'); })).toBe(true);
  expect(seen).toEqual({ pages: 0, reads: [] });
});

test('l’onglet touché est utilisable tout de suite, même si le réseau ne répond plus', async ({ page }) => {
  await prepared(page, '/fr/profil/');
  await page.route(/\/fr\//, () => {}); // plus aucune réponse
  await tab(page, 'Explorer').click();
  await page.locator('[data-explore] input[name="q"]').fill('grain', { timeout: 2000 });
  await expect.poll(() => page.url()).toContain('q=grain');
  await expect.poll(() => page.locator('[data-results] > li:not([hidden])').count()).toBeLessThan(10);
});

test('Explorer : filtre, recherche et défilement retrouvés après une fiche, et depuis un autre onglet', async ({ page }) => {
  await prepared(page);
  await page.locator('[data-explore] input[name="q"]').fill('cafe');
  await expect.poll(() => page.url()).toContain('q=cafe');
  await page.waitForTimeout(500);
  const link = page.locator('[data-results] > li:not([hidden]) a[href*="/belgique/liege/"]').nth(6);
  await link.scrollIntoViewIfNeeded();
  await page.waitForTimeout(300);
  const y = await page.evaluate(() => scrollY), n = await page.locator('[data-results] > li:not([hidden])').count();
  expect(y).toBeGreaterThan(200);
  await link.click();
  await expect(page).toHaveURL(/\/belgique\/liege\/.+/);
  expect(await page.evaluate(() => scrollY)).toBe(0);
  await page.goBack();
  const same = async () => {
    await expect(page).toHaveURL(/explore\/\?q=cafe/);
    await expect(page.locator('[data-explore] input[name="q"]')).toHaveValue('cafe');
    expect(await page.locator('[data-results] > li:not([hidden])').count()).toBe(n);
    await expect.poll(async () => Math.abs(await page.evaluate(() => scrollY) - y)).toBeLessThan(4);
  };
  await same();
  await tab(page, 'Moi').click();
  await expect(page).toHaveURL(/profil/);
  await tab(page, 'Explorer').click();
  await same();
});

test('carte : la même revient, au même endroit, sans se reconstruire', async ({ page }) => {
  await page.goto('/fr/carte/');
  await expect(page.locator('[data-carte][data-ready="true"]')).toBeAttached({ timeout: 30_000 });
  await page.evaluate(() => { const m = (window as any).__carte; m.jumpTo({ center: [5.571, 50.641], zoom: 15.2 }); (window as any).__avant = m; });
  await page.waitForTimeout(300);
  await tab(page, 'Moi').click();
  await expect(page).toHaveURL(/profil/);
  await tab(page, 'Carte').click();
  await expect(page).toHaveURL(/carte/);
  expect(await page.evaluate(() => {
    const m = (window as any).__carte, c = m.getCenter(), box = m.getCanvas().getBoundingClientRect();
    return [m === (window as any).__avant, c.lng.toFixed(3), c.lat.toFixed(3), m.getZoom().toFixed(1), box.width > 300 && box.height > 300];
  })).toEqual([true, '5.571', '50.641', '15.2', true]);
});

test('touchers rapides : le dernier onglet gagne, un seul écran, la barre d’accord', async ({ page }) => {
  await prepared(page);
  for (const name of ['Carte', 'Passeport', 'Moi', 'Explorer', 'Moi', 'Passeport']) { await tab(page, name).click({ noWaitAfter: true }); await page.waitForTimeout(40); }
  await expect(page).toHaveURL(/\/fr\/passport\/$/);
  await expect(page.locator('main')).toHaveCount(1);
  await expect(page.locator('.dock .tab.is-active')).toHaveText(/Passeport/);
  await expect(page.locator('main h1')).toContainText(/passeport/i);
});

test('réponses dans le désordre : une fiche lente ne remplace pas l’onglet choisi après elle', async ({ page }) => {
  await prepared(page);
  await page.route(/\/belgique\/liege\/[^/]+\/$/, async (r) => { await new Promise((ok) => setTimeout(ok, 1500)); await r.continue().catch(() => {}); });
  await page.locator('[data-results] > li a[href*="/belgique/liege/"]').first().click({ noWaitAfter: true });
  await expect(page.locator('html')).toHaveAttribute('data-loading', ''); // réseau lent : on le voit
  await tab(page, 'Moi').click();
  await expect(page).toHaveURL(/profil/);
  await page.waitForTimeout(2000);
  await expect(page).toHaveURL(/profil/);
  await expect(page.locator('html')).not.toHaveAttribute('data-loading', /.*/);
});

test('après une action (cookie wc_rev), un écran lu avant elle est relu', async ({ page }) => {
  await prepared(page);
  const seen = watch(page);
  await page.evaluate(() => { document.cookie = 'wc_rev=nouveau; path=/'; });
  await tab(page, 'Moi').click();
  await expect(page).toHaveURL(/profil/);
  expect(seen.reads).toContain('/fr/profil/');
  expect(seen.pages).toBe(0);
});

test('hors ligne : les onglets lus s’ouvrent, une page inconnue le dit et laisse l’écran utilisable', async ({ page, context }) => {
  await prepared(page);
  await context.setOffline(true);
  await tab(page, 'Moi').click();
  await expect(page).toHaveURL(/profil/);
  await tab(page, 'Explorer').click();
  await expect(page).toHaveURL(/explore/);
  await page.locator('[data-results] > li a[href*="/belgique/liege/"]').first().click();
  // Le bandeau répond s'il est à l'écran, sinon l'avis : la page défile plus ou moins selon le navigateur. Un seul des deux, et on le lit.
  const dit = page.locator('[data-net], [data-hors]').filter({ hasText: /Pas de connexion/ });
  await expect(dit).toHaveCount(1);
  await expect(dit).toBeInViewport({ ratio: 0.7 });
  await expect(page).toHaveURL(/explore/);
  await context.setOffline(false);
  await page.locator('[data-results] > li a[href*="/belgique/liege/"]').first().click();
  await expect(page).toHaveURL(/\/belgique\/liege\/.+/);
  await expect(page.locator('[data-net]')).toBeEmpty();
});

for (const name of ['wc-build', 'wc-me']) test(`autre ${name === 'wc-me' ? 'compte' : 'version du site'} : vraie page, rien de gardé`, async ({ page }) => {
  await prepared(page);
  await page.route(/\/belgique\/liege\/[^/]+\/$/, async (r) => {
    if (r.request().isNavigationRequest()) return r.continue();
    const res = await r.fetch();
    await r.fulfill({ response: res, body: (await res.text()).replace(new RegExp(`(<meta name="${name}" content)(="[^"]*")?`), '$1="autre"') });
  });
  const seen = watch(page);
  await page.locator('[data-results] > li a[href*="/belgique/liege/"]').first().click();
  await expect(page).toHaveURL(/\/belgique\/liege\/.+/);
  expect(seen.pages).toBe(1);
});

test('référencement : une fiche ouverte dans l’app a le même <head> qu’à son adresse', async ({ page }) => {
  const head = () => page.evaluate(() => [document.title, document.documentElement.lang, ...[...document.head.querySelectorAll('meta[name="description"], meta[name="robots"], meta[property], meta[name^="twitter"], link[rel="canonical"], link[rel="alternate"], script[type="application/ld+json"]')].map((e) => e.outerHTML.replace(/ data-astro[^ >]*/g, ''))].sort());
  await prepared(page);
  await page.locator('[data-results] > li a[href*="/belgique/liege/"]').first().click();
  await expect(page).toHaveURL(/\/belgique\/liege\/.+/);
  const inApp = await head();
  await page.reload();
  expect(inApp).toEqual(await head());
});

test('quarante changements d’écran : ni page, ni élément, ni annonce qui s’accumulent', async ({ page }) => {
  test.slow();
  await prepared(page);
  const seen = watch(page);
  const size = () => page.evaluate(() => [document.querySelectorAll('*').length, document.head.children.length, document.body.children.length]);
  const loop = async () => { for (const name of ['Passeport', 'Moi', 'Explorer', 'Passeport']) { await tab(page, name).click(); await page.waitForTimeout(60); } await tab(page, 'Explorer').click(); await expect(page).toHaveURL(/explore/); await page.waitForTimeout(400); };
  await loop();
  const before = await size();
  for (let i = 0; i < 8; i++) await loop();
  const now = await size();
  now.forEach((n, i) => expect(Math.abs(n - before[i])).toBeLessThanOrEqual(3));
  expect(seen).toEqual({ pages: 0, reads: [] });
});

test('sans JavaScript : la barre mène à de vraies pages', async ({ browser, baseURL }) => {
  const ctx = await browser.newContext({ javaScriptEnabled: false, baseURL, viewport: { width: 390, height: 844 } });
  const page = await ctx.newPage();
  await page.goto('/fr/explore/');
  await tab(page, 'Moi').click();
  await expect(page).toHaveURL(/profil/);
  await ctx.close();
});

test('relecture silencieuse après une longue absence : la page ne saute pas', async ({ page }) => {
  await prepared(page, '/fr/classement/');
  await page.evaluate(() => { document.querySelector<HTMLElement>('main')!.style.minHeight = '3000px'; scrollTo(0, 500); });
  await page.waitForTimeout(300);
  const read = page.waitForResponse((r) => r.url().endsWith('/fr/classement/') && Boolean(r.request().headers()['x-wc-nav']));
  await page.evaluate(() => {
    const now = Date.now;
    let hidden = true;
    Object.defineProperty(document, 'hidden', { get: () => hidden, configurable: true });
    document.dispatchEvent(new Event('visibilitychange'));
    Date.now = () => now() + 400_000;
    hidden = false;
    document.dispatchEvent(new Event('visibilitychange'));
  });
  await read;
  await page.waitForTimeout(800);
  expect(await page.evaluate(() => scrollY)).toBeGreaterThan(200); // la hauteur ajoutée par le test est partie avec l'ancien écran
});

test('une ancre touchée pendant qu’un écran se charge : le chargement s’arrête, la suite répond', async ({ page }) => {
  await prepared(page);
  await page.route(/\/belgique\/liege\/[^/]+\/$/, () => {});
  await page.locator('[data-results] > li a[href*="/belgique/liege/"]').first().click({ noWaitAfter: true });
  await expect(page.locator('html')).toHaveAttribute('data-loading', '');
  await page.evaluate(() => { const a = Object.assign(document.createElement('a'), { href: '#contenu' }); document.querySelector('main')!.appendChild(a); a.click(); });
  await expect(page.locator('html')).not.toHaveAttribute('data-loading', /.*/);
  await tab(page, 'Moi').click();
  await expect(page).toHaveURL(/profil/);
});

test('toucher le voile d’une feuille la ferme, sans ouvrir le lien caché dessous', async ({ page }) => {
  await page.goto('/fr/explore/'); // pas « Y aller » : son retour arrière annule le départ et cacherait la panne
  const url = page.url(), sheet = page.locator('[data-pick]').first(), logo = (await page.locator('.site-header a').first().boundingBox())!;
  const tapLogo = () => page.touchscreen.tap(logo.x + 10, logo.y + logo.height / 2);
  await page.locator(`[popovertarget="${await sheet.getAttribute('id')}"]:visible`).first().tap();
  await expect(sheet).toBeVisible();
  await tapLogo();
  await expect(sheet).toBeHidden();
  await page.waitForTimeout(1000); // le temps qu'un départ se voie
  expect(page.url()).toBe(url);
  await tapLogo(); // feuille fermée : le logo répond de nouveau
  await expect(page).toHaveURL(/\/fr\/$/);
});
