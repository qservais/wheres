import { devices, expect, test, type Page } from '@playwright/test';

// « Le grain colle la une » : quand elle joue, comment elle s'efface, et ce qu'elle laisse (Intro.astro, scripts/intro.ts). La partition : tests/unit/intro.test.ts.
test.use({ storageState: { cookies: [], origins: [] } });

const host = (p: Page) => p.locator('.wc-intro-host');
const DAY = 24 * 3600 * 1000;
const settle = async (p: Page) => { await p.waitForLoadState('load'); await p.waitForTimeout(700); };
const vue = (p: Page, quand: number) => p.addInitScript((t) => { localStorage.setItem('wc:intro:v1:seen', '1'); localStorage.setItem('wc:intro:v1:last-shown', String(t)); }, quand);
/** Note ce que la couche devient, image par image, sans dépendre de la vitesse de la machine. */
const noter = (p: Page) => p.addInitScript(() => {
  const n = ((window as any).__note = { jouees: [] as { mode: string; duree: number }[], voile: false, bouge: 0, grainCache: true });
  let depuis = 0, place = '';
  new MutationObserver((l) => {
    for (const m of l) {
      for (const x of m.addedNodes) if (x instanceof HTMLElement) {
        if ('introVeil' in x.dataset) n.voile = true;
        if (x.className === 'wc-intro-host') { depuis = performance.now(); n.jouees.push({ mode: x.dataset.intro!, duree: 0 }); requestAnimationFrame(tour); }
      }
      for (const x of m.removedNodes) if (x instanceof HTMLElement && x.className === 'wc-intro-host') n.jouees.at(-1)!.duree = performance.now() - depuis;
    }
  }).observe(document, { childList: true, subtree: true });
  // Pendant qu'elle joue, rien ne bouge dessous et un seul petit grain se voit.
  function tour() {
    if (!document.querySelector('.wc-intro-host')) return;
    const u = [...document.querySelectorAll('[data-une] :is(.act, h1, .tirage), .dock')].map((e) => { const r = e.getBoundingClientRect(); return [r.x, r.y, r.width].map(Math.round).join(); }).join('|');
    if (place && u !== place) n.bouge++;
    place = u;
    if (getComputedStyle(document.querySelector('[data-une] .pose')!).visibility !== 'hidden' && getComputedStyle(document.querySelector('.wc-intro-host')!).pointerEvents !== 'none') n.grainCache = false;
    requestAnimationFrame(tour);
  }
});
type Note = { jouees: { mode: string; duree: number }[]; voile: boolean; bouge: number; grainCache: boolean };
const note = (p: Page) => p.evaluate(() => (window as any).__note as Note);
const ouvrir = (p: Page, u = '/fr/', referer = '') => p.goto(u, { referer, waitUntil: 'domcontentloaded' });
const lent = (p: Page, ms: number) => p.route('**/*lecteur*', async (r) => { await new Promise((ok) => setTimeout(ok, ms)); await r.continue().catch(() => {}); }); // la page a pu partir entre-temps : sa requête est déjà close
/** Le moteur du grain déjà en cache, comme à la deuxième page vue : un lien direct ne joue pas l'intro, mais charge le grain de la une. */
const chaud = async (p: Page) => {
  await p.goto('/fr/?ville=liege');
  if (!(await p.evaluate(() => matchMedia('(prefers-reduced-motion: reduce)').matches))) await expect(p.locator('[data-une] [data-wc-joue]').first()).toBeAttached();
  await p.evaluate(() => Promise.all(['poses.json', 'logo.json'].map((f) => fetch(`/motion/intro/${f}`))));
  await p.goto('/fr/methode/');
};

test('première ouverture : environ deux secondes, la page immobile dessous, puis plus rien ; jamais au rechargement', async ({ page }) => {
  await noter(page); await chaud(page);
  await ouvrir(page);
  await expect.poll(async () => (await note(page)).jouees[0]?.duree ?? 0, { timeout: 8000 }).toBeGreaterThan(0);
  const n = await note(page);
  expect(n.jouees).toHaveLength(1);
  expect(n.jouees[0].mode).toBe('premiere');
  expect(n.jouees[0].duree).toBeGreaterThan(1700);
  expect(n.jouees[0].duree).toBeLessThan(4000);
  expect(n.bouge).toBe(0);
  expect(n.grainCache).toBe(true);
  await expect(page.locator('[data-une] .pose').first()).toBeVisible();
  expect(await page.evaluate(() => 'intro' in document.documentElement.dataset)).toBe(false);
  await page.reload(); await settle(page);
  expect((await note(page)).jouees).toHaveLength(0);
  // Le retour sur l'Accueil depuis un autre écran, l'onglet qui revient au premier plan : rien.
  await page.evaluate(() => { sessionStorage.clear(); localStorage.clear(); });
  await page.goto('/fr/explore/');
  await page.locator('a[href="/fr/"]:visible').first().click(); await settle(page);
  await page.evaluate(() => document.dispatchEvent(new Event('visibilitychange')));
  await page.waitForTimeout(300);
  expect((await note(page)).jouees).toHaveLength(0);
});

test('ensuite : une fois par jour, moins d’une seconde ; pas deux fois dans la même session', async ({ browser }) => {
  const recent = await browser.newPage();
  await noter(recent); await chaud(recent); await vue(recent, Date.now() - 2 * 3600 * 1000);
  await ouvrir(recent); await settle(recent);
  expect(await note(recent)).toMatchObject({ jouees: [], voile: false });
  await recent.close();
  const p = await browser.newPage();
  await noter(p); await chaud(p); await vue(p, Date.now() - 2 * DAY);
  await ouvrir(p);
  await expect.poll(async () => (await note(p)).jouees[0]?.duree ?? 0, { timeout: 6000 }).toBeGreaterThan(0);
  expect((await note(p)).jouees[0].mode).toBe('quotidienne');
  await ouvrir(p); await settle(p);
  expect((await note(p)).jouees).toHaveLength(0);
  await p.close();
});

test('un toucher, une touche ou un défilement l’arrête aussitôt, et ce toucher n’ouvre rien', async ({ page }) => {
  await noter(page); await chaud(page);
  for (const geste of [
    () => page.mouse.click(195, 640),
    () => page.keyboard.press('Escape'),
    () => page.mouse.wheel(0, 300),
  ]) {
    await ouvrir(page, '/fr/?intro=premiere');
    await expect(host(page)).toBeAttached();
    await geste();
    await expect(host(page)).toHaveCount(0, { timeout: 900 });
    expect((await note(page)).jouees[0].duree).toBeLessThan(1500);
    await expect(page).toHaveURL(/\/fr\/\?intro=premiere$/);
    await expect(page.locator('[data-une] .pose').first()).toBeVisible();
  }
  await page.locator('[data-voir]').click(); // le toucher suivant, lui, agit
  await expect(page).toHaveURL(/\/fr\/belgique\/liege\//);
});

test('au doigt, pendant le papier Crema : la page paraît et rien ne s’ouvre dessous ; l’essai du jour est compté', async ({ browser, baseURL }) => {
  const c = await browser.newContext({ ...devices['iPhone 13'], defaultBrowserType: undefined, baseURL } as object), p = await c.newPage();
  await noter(p); await lent(p, 6000);
  await ouvrir(p, '/fr/');
  await expect(p.locator('[data-intro-veil]')).toBeAttached();
  const b = (await p.locator('[data-voir]').first().boundingBox())!;
  await p.touchscreen.tap(b.x + b.width / 2, b.y + b.height / 2);
  await expect(p.locator('[data-intro-veil]')).toHaveCount(0);
  await p.waitForTimeout(500);
  await expect(p).toHaveURL(/\/fr\/$/);
  await expect(p.locator('[data-consent]')).toBeVisible(); // la question n'attend pas le grain qui ne vient pas
  await p.evaluate(() => sessionStorage.clear());
  await ouvrir(p, '/fr/'); await settle(p);
  expect(await note(p)).toMatchObject({ jouees: [], voile: false }); // pas de papier Crema à chaque ouverture
  await p.locator('[data-voir]').first().tap(); // le toucher suivant agit
  await expect(p).toHaveURL(/\/fr\/belgique\/liege\//);
  await c.close();
});

test('invité d’une autre ville : le relais vers sa ville (VilleInvite) reste une ouverture ; le même lien sans relais, non', async ({ page }) => {
  await noter(page); await chaud(page);
  await vue(page, Date.now() - 2 * DAY);
  await page.evaluate(() => sessionStorage.setItem('wc:intro:v1:relais', '')); // posé juste avant la redirection ; le guide de test n'a qu'une ville
  await ouvrir(page, '/fr/?ville=liege');
  await expect.poll(async () => (await note(page)).jouees.length, { timeout: 5000 }).toBe(1);
  expect(await page.evaluate(() => sessionStorage.getItem('wc:intro:v1:relais'))).toBeNull();
});

test('liens directs, retour de connexion, moins de mouvement, stockage bloqué : jamais, ni voile', async ({ browser }) => {
  const rien = async (prepare: (p: Page) => Promise<unknown>, u: string, o: object = {}) => {
    const p = await browser.newPage(o);
    await noter(p); await chaud(p); await prepare(p);
    await ouvrir(p, u); await settle(p);
    expect(await note(p), u).toMatchObject({ jouees: [], voile: false });
    await expect(p.getByRole('heading', { level: 1 })).toBeVisible();
    await p.close();
  };
  await rien(async () => {}, '/fr/?ville=liege');
  await rien(async () => {}, '/fr/#une');
  await rien(async (p) => { await p.goto('/fr/connexion/'); await p.evaluate(() => sessionStorage.clear()); }, '/fr/');
  await rien(async () => {}, '/fr/', { reducedMotion: 'reduce' });
  await rien((p) => p.addInitScript(() => Object.defineProperty(window, 'localStorage', { get() { throw new Error('bloqué'); } })), '/fr/');
});

test('le grain n’arrive pas : la page paraît à l’échéance, l’intro ne surgit pas ensuite', async ({ page }) => {
  await noter(page); await lent(page, 4000);
  await ouvrir(page);
  await expect(page.locator('[data-intro-veil]')).toHaveCount(0, { timeout: 2500 });
  await page.waitForTimeout(3500);
  expect((await note(page)).jouees).toHaveLength(0);
  expect(await page.evaluate(() => localStorage.getItem('wc:intro:v1:seen'))).toBeNull(); // la longue version attend un autre jour
  // Sa pose fixe manque : elle joue, et rend la page sans l'attendre.
  await page.unroute('**/*lecteur*');
  await page.route('**/motion/grain/photo-papier.svg', (r) => r.fulfill({ status: 404, body: '' }));
  await ouvrir(page, '/fr/?intro=quotidienne');
  await expect(host(page)).toHaveCount(0, { timeout: 5000 });
  await expect(page.locator('[data-une] .pose').first()).toBeVisible();
});

test('la photo n’est pas là quand elle doit entrer : la page, tout de suite, sans attente', async ({ page }) => {
  await noter(page); await chaud(page);
  await page.route('**/media/**', async (r) => { await new Promise((ok) => setTimeout(ok, 3000)); await r.continue().catch(() => {}); });
  await page.evaluate(async () => { for (const k of await caches.keys()) await caches.delete(k); });
  for (const [url, max] of [['/fr/?intro=quotidienne', 700], ['/fr/?intro=premiere', 1100]] as const) {
    await page.goto(url, { waitUntil: 'commit' });
    await expect.poll(async () => (await note(page)).jouees[0]?.duree ?? 0, { timeout: 8000 }).toBeGreaterThan(0);
    expect((await note(page)).jouees[0].duree, url).toBeLessThan(max);
    await expect(page.locator('[data-une] .pose').first()).toBeVisible();
  }
});

test('aucun débordement, de 320 px à l’ordinateur, et la question sur la mesure attend la fin', async ({ page }) => {
  await chaud(page);
  await page.evaluate(() => localStorage.removeItem('wc:mesure'));
  for (const [width, height] of [[320, 568], [430, 932], [1280, 800]]) {
    await page.setViewportSize({ width, height });
    await ouvrir(page, '/fr/?intro=quotidienne');
    await expect(host(page)).toBeAttached();
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
    await expect(page.locator('[data-consent]')).toBeHidden();
    await expect(host(page)).toHaveCount(0, { timeout: 5000 });
    await expect(page.locator('[data-consent]')).toBeVisible();
  }
});

test('app Android : à chaque lancement ; app iPhone : le téléphone la joue lui-même', async ({ browser, baseURL }) => {
  const o = (os: string) => ({ baseURL, userAgent: `${devices['iPhone 13'].userAgent} WheresCoffeeApp/1.0 (${os})`, viewport: { width: 390, height: 844 } });
  const ctx = await browser.newContext(o('android'));
  for (let lancement = 0; lancement < 2; lancement++) { // un onglet neuf : le stockage local reste, la session repart de zéro
    const p = await ctx.newPage();
    await noter(p); await vue(p, Date.now() - 60_000);
    await p.goto('/fr/', { waitUntil: 'domcontentloaded' });
    await expect.poll(async () => (await note(p)).jouees.length, { timeout: 5000 }).toBe(1);
    await expect(host(p)).toHaveCount(0, { timeout: 5000 });
    await p.goto('/fr/explore/'); await p.goto('/fr/', { waitUntil: 'domcontentloaded' }); await settle(p);
    expect((await note(p)).jouees).toHaveLength(0);
    await p.close();
  }
  await ctx.close();
  const ios = await browser.newContext(o('ios')), p = await ios.newPage();
  await noter(p);
  await p.addInitScript(() => { (window as any).Capacitor = { Plugins: { Intro: { ready: () => Promise.resolve() } } }; });
  await p.goto('/fr/', { waitUntil: 'domcontentloaded' }); await settle(p);
  expect(await note(p)).toMatchObject({ jouees: [], voile: false });
  await ios.close();
});
