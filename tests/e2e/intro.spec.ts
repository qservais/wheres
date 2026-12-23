import { devices, expect, test, type Page } from '@playwright/test';

// Règles de déclenchement de l'intro animée (Intro.astro) : nouveau navigateur, retours, garde-fous.
test.use({ storageState: { cookies: [], origins: [] } });

const host = (p: Page) => p.locator('.wc-intro-host');
const DAY = 24 * 3600 * 1000;
/** Attend que l'intro se soit décidée (apparue ou non) : ~120 ms de budget après le chargement. */
const settle = async (p: Page) => { await p.waitForLoadState('load'); await p.waitForTimeout(600); };
const seed = (p: Page, lastShown: number) => p.addInitScript((t) => {
  localStorage.setItem('wc:intro:v1:seen', '1');
  localStorage.setItem('wc:intro:v1:last-shown', String(t));
}, lastShown);
/** Les SVG en cache, comme pour un visiteur dont le navigateur les a déjà : le budget de 120 ms se joue sur le décodage. */
const warm = async (p: Page) => { await p.goto('/fr/explore/'); await p.evaluate(() => Promise.all(['/brand/motion/walk-sprite.svg', '/brand/motion/stamp-sprite.svg', '/brand/logos/logo-primary-inverse.svg', '/brand/stickers/31-tour-liege.svg', '/brand/stickers/01-first-sip.svg', '/brand/stickers/10-coffee-traveller.svg', '/brand/stickers/14-cafe-dabord.svg', '/brand/stickers/22-pepites.svg', '/brand/logos/mark-w-question.svg', '/brand/logos/mark-w-question-crema.svg', '/brand/stickers/12-tamponne.svg'].map((u) => fetch(u)))); };
// L'accueil ouvert « directement » : sans référent du site (la page explore préchauffe le cache mais ne doit pas compter).
// Sans attendre la fin du chargement : sur une machine chargée, l'intro (1,1 s) pouvait être finie avant que le test regarde.
const openHome = (p: Page) => p.goto('/fr/', { referer: '', waitUntil: 'domcontentloaded' });

test('nouveau navigateur : le grain tamponne le carnet, « Passer » visible tout de suite, puis plus rien', async ({ page }) => {
  await warm(page);
  await page.evaluate(() => sessionStorage.clear());
  await openHome(page);
  await expect(page.locator('.wc-intro[data-mode="return"]')).toBeVisible();
  await expect(page.locator('.wc-intro__return-text')).toHaveText('Le prochain café t’attend.');
  const skip = page.getByRole('button', { name: 'Passer' });
  await expect(skip).toBeVisible();
  const box = (await skip.boundingBox())!;
  expect(box.width).toBeGreaterThanOrEqual(44);
  expect(box.height).toBeGreaterThanOrEqual(44);
  await expect(host(page)).toHaveCount(0, { timeout: 2000 }); // ≤ 1,1 s puis nettoyée
  expect(await page.evaluate(() => document.querySelectorAll('style').length)).toBeGreaterThan(0);
  expect(await page.evaluate(() => [...document.querySelectorAll('style')].some((s) => s.textContent?.includes('wc-intro')))).toBe(false);
  // Le site est navigable aussitôt.
  await page.reload();
  await settle(page);
  await expect(host(page)).toHaveCount(0); // refresh : jamais
});

test('« Passer », Échap et défilement ferment immédiatement', async ({ page }) => {
  await warm(page);
  for (const close of [
    () => page.getByRole('button', { name: 'Passer' }).click(),
    () => page.keyboard.press('Escape'),
    () => page.mouse.wheel(0, 400),
  ]) {
    await page.evaluate(() => { localStorage.clear(); sessionStorage.clear(); });
    await openHome(page);
    await expect(host(page)).toBeVisible();
    await close();
    await expect(host(page)).toHaveCount(0);
  }
});

test('retour < 24 h : rien ; retour > 24 h : intro courte, une seule fois par session', async ({ browser }) => {
  const recent = await browser.newPage();
  await warm(recent);
  await seed(recent, Date.now() - 2 * 3600 * 1000);
  await openHome(recent);
  await settle(recent);
  await expect(host(recent)).toHaveCount(0);
  await recent.close();

  const later = await browser.newPage();
  await warm(later);
  await seed(later, Date.now() - 2 * DAY);
  await openHome(later);
  await expect(later.locator('.wc-intro[data-mode="return"]')).toBeVisible();
  await expect(later.locator('.wc-intro__return-text')).toHaveText('On repart en exploration ?');
  await expect(host(later)).toHaveCount(0, { timeout: 2000 }); // ≤ 1,1 s
  await later.addInitScript(() => localStorage.setItem('wc:intro:v1:last-shown', '0'));
  await openHome(later); // même onglet, même session : jamais deux fois
  await settle(later);
  await expect(host(later)).toHaveCount(0);
  await later.close();
});

test('navigation interne, lien profond, retour de connexion : jamais', async ({ page }) => {
  await warm(page);
  await page.goto('/fr/explore/');
  await page.locator('a[href="/fr/"]').first().click(); // référent du site
  await settle(page);
  await expect(host(page)).toHaveCount(0);
  await page.goto('/fr/connexion/');
  await page.evaluate(() => sessionStorage.clear());
  await openHome(page);
  await settle(page);
  await expect(host(page)).toHaveCount(0);
});

test('réduction des animations, SVG manquant, stockage bloqué : jamais, et rien ne reste', async ({ browser }) => {
  const rm = await browser.newPage({ reducedMotion: 'reduce' });
  await warm(rm);
  await openHome(rm);
  await settle(rm);
  await expect(host(rm)).toHaveCount(0);
  await rm.close();

  const missing = await browser.newPage();
  await missing.route('**/brand/stickers/12-tamponne.svg', (r) => r.fulfill({ status: 404, body: '' }));
  await openHome(missing);
  await settle(missing);
  await expect(host(missing)).toHaveCount(0);
  await expect(missing.locator('h1')).toBeVisible();
  await missing.close();

  const blocked = await browser.newPage();
  await warm(blocked);
  await blocked.addInitScript(() => Object.defineProperty(window, 'localStorage', { get() { throw new Error('bloqué'); } }));
  await openHome(blocked);
  await settle(blocked);
  await expect(host(blocked)).toHaveCount(0);
  await blocked.close();
});

// Voile d'attente (première visite seulement) : un aplat Crema couvre l'accueil tant que l'intro n'est pas prête, 2 s au plus.
const veiled = (p: Page) => p.evaluate(() => !!document.querySelector('[data-intro-veil]'));
const slow = (p: Page, file: string, ms: number) => p.route(`**/brand/${file}`, async (r) => { await new Promise((ok) => setTimeout(ok, ms)); await r.continue(); });

test('première visite, image lente : l’accueil attend sous le voile, puis l’intro joue', async ({ page }) => {
  await slow(page, 'stickers/12-tamponne.svg', 500); // bien au-delà des 120 ms laissés à un retour
  await page.goto('/fr/', { referer: '', waitUntil: 'commit' });
  await expect.poll(() => veiled(page)).toBe(true);
  await expect(page.locator('.wc-intro[data-mode="return"]')).toBeVisible();
  expect(await veiled(page)).toBe(false);
});

test('première visite, image qui n’arrive pas : le voile tombe à l’échéance, l’intro ne surgit pas ensuite', async ({ page }) => {
  await slow(page, 'stickers/12-tamponne.svg', 4000);
  await page.goto('/fr/', { referer: '', waitUntil: 'commit' });
  await expect.poll(() => veiled(page)).toBe(true);
  await expect.poll(() => veiled(page), { timeout: 4000 }).toBe(false);
  await expect(host(page)).toHaveCount(0);
  await page.waitForTimeout(2500); // l'image est arrivée entre-temps
  await expect(host(page)).toHaveCount(0);
  expect(await page.evaluate(() => localStorage.getItem('wc:intro:v1:seen'))).toBeNull(); // pas vue : elle jouera à la prochaine visite
});

test('déjà vue, image lente : jamais de voile, l’accueil s’affiche tout de suite et sans intro', async ({ page }) => {
  await seed(page, Date.now() - 2 * DAY);
  await slow(page, 'motion/stamp-sprite.svg', 500);
  await page.goto('/fr/', { referer: '', waitUntil: 'domcontentloaded' });
  expect(await veiled(page)).toBe(false);
  await expect(page.locator('h1')).toBeVisible();
  await page.waitForTimeout(1200);
  await expect(host(page)).toHaveCount(0);
  expect(await veiled(page)).toBe(false);
});

test('pas de débordement horizontal de 320 à 430 px ni sur ordinateur', async ({ page }) => {
  await warm(page);
  for (const [w, h] of [[320, 640], [375, 812], [430, 932], [1280, 800], [1920, 1080]]) {
    await page.setViewportSize({ width: w, height: h });
    await page.evaluate(() => { localStorage.clear(); sessionStorage.clear(); });
    await openHome(page);
    await expect(host(page)).toBeVisible();
    await page.waitForTimeout(350); // carnet et grain en place
    const over = await page.evaluate(() => document.documentElement.scrollWidth - innerWidth);
    expect(over, `${w}px`).toBeLessThanOrEqual(0);
    const skip = (await page.getByRole('button', { name: 'Passer' }).boundingBox())!;
    expect(skip.x + skip.width, `${w}px`).toBeLessThanOrEqual(w);
    await page.keyboard.press('Escape');
  }
});

test('rejeu par l’adresse : ?intro=first même déjà vue, sans toucher aux marqueurs', async ({ page }) => {
  await seed(page, Date.now() - 60_000);
  await page.goto('/fr/?intro=first');
  await expect(page.locator('.wc-intro[data-mode="first"]')).toBeVisible();
  expect(await page.evaluate(() => localStorage.getItem('wc:intro:v1:last-shown'))).not.toBe(String(Date.now()));
  expect(await page.evaluate(() => sessionStorage.getItem('wc:intro:v1:session'))).toBeNull();
  await page.goto('/fr/?intro=return');
  await expect(page.locator('.wc-intro[data-mode="return"]')).toBeVisible();
});

test('app : à chaque ouverture, même vue il y a une minute ; jamais au retour sur l’accueil', async ({ browser, baseURL }) => {
  const ctx = await browser.newContext({ baseURL, userAgent: `${devices['iPhone 13'].userAgent} WheresCoffeeApp/1.0 (ios)`, viewport: { width: 390, height: 844 } });
  for (let launch = 0; launch < 2; launch++) { // un onglet neuf = une app relancée : le stockage local reste, la session repart de zéro
    const page = await ctx.newPage();
    await seed(page, Date.now() - 60_000);
    await slow(page, 'motion/stamp-sprite.svg', 400); // réseau de téléphone : l'accueil attend sous le voile
    await page.goto('/fr/', { waitUntil: 'commit' });
    await expect.poll(() => veiled(page)).toBe(true);
    await expect(page.locator('.wc-intro[data-mode="return"]')).toBeVisible();
    await page.evaluate(() => dispatchEvent(new Event('scroll'))); // la webview qui se cale ne coupe pas l'intro
    await page.waitForTimeout(100);
    await expect(host(page)).toHaveCount(1);
    await expect(host(page)).toHaveCount(0, { timeout: 2000 });
    expect(await veiled(page)).toBe(false);
    await page.goto('/fr/explore/');
    await page.goto('/fr/', { waitUntil: 'domcontentloaded' });
    await settle(page);
    await expect(host(page)).toHaveCount(0);
    await page.close();
  }
  await ctx.close();
});

test('app iPhone : le téléphone joue l’intro lui-même, le site ne la rejoue pas', async ({ browser, baseURL }) => {
  const ctx = await browser.newContext({ baseURL, userAgent: `${devices['iPhone 13'].userAgent} WheresCoffeeApp/1.0 (ios)`, viewport: { width: 390, height: 844 } });
  const page = await ctx.newPage();
  await page.addInitScript(() => { (window as any).Capacitor = { Plugins: { Intro: { ready: () => Promise.resolve() } } }; });
  await page.goto('/fr/', { waitUntil: 'domcontentloaded' });
  expect(await veiled(page)).toBe(false);
  await settle(page);
  await expect(host(page)).toHaveCount(0);
  await ctx.close();
});
