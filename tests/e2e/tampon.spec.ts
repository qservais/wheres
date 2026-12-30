import { test, expect, type Page } from '@playwright/test';

// Tampon central de la barre du bas (issue 135) : une action, pas un onglet. Il ouvre « Où es-tu ? », qui mène à la fiche du café
// où la feuille de visite habituelle s'ouvre (?tampon=1). Rien n'est enregistré ni localisé avant un geste explicite.
const LIEGE = { latitude: 50.6326, longitude: 5.5797 };
const stamp = (page: Page) => page.getByRole('button', { name: 'Enregistrer un passage' });
const sheet = (page: Page) => page.getByRole('dialog', { name: 'Où es-tu ?' });
const rows = (page: Page) => sheet(page).locator('[data-list] a');

/** Compte les demandes de position et les écritures de visite. */
async function watch(page: Page) {
  const seen = { visits: 0 };
  page.on('request', (r) => { if (r.method() === 'POST' && new URL(r.url()).pathname.startsWith('/api/visits')) seen.visits++; });
  await page.addInitScript(() => {
    (window as any).__geo = 0;
    const read = navigator.geolocation.getCurrentPosition.bind(navigator.geolocation);
    navigator.geolocation.getCurrentPosition = (...a: Parameters<Geolocation['getCurrentPosition']>) => { (window as any).__geo++; read(...a); };
  });
  return { visits: () => seen.visits, geo: () => page.evaluate(() => (window as any).__geo as number) };
}

test('ouvrir, chercher, fermer : ni visite ni position, l’onglet reste le même et le focus revient au bouton', async ({ page, browserName }) => {
  const seen = await watch(page);
  await page.goto('/fr/explore/');
  const nav = page.getByRole('navigation', { name: 'Navigation principale' });
  await expect(nav.locator('.tab')).toHaveText([/Explorer/, /Carte/, /Passeport/, /Moi/]);
  await stamp(page).click();
  await expect(sheet(page)).toBeVisible();
  await expect(sheet(page).getByRole('button', { name: 'Autour de moi' })).toBeVisible();
  await expect(rows(page)).toHaveCount(0); // invité : pas d'historique, la recherche suffit

  await sheet(page).getByRole('searchbox').fill('8grams');
  await expect(rows(page).first()).toHaveAttribute('href', /\/fr\/belgique\/liege\/8grams-[a-z-]+\/\?tampon=1$/);
  await sheet(page).getByRole('searchbox').fill('zzzz');
  await expect(sheet(page).getByRole('status')).toHaveText(/Aucun café à ce nom/);

  await page.keyboard.press('Escape'); // Chromium : le premier vide le champ, comme partout ; Safari ferme tout de suite
  if (await sheet(page).isVisible()) await page.keyboard.press('Escape');
  await expect(sheet(page)).toBeHidden();
  if (browserName === 'chromium') await expect(stamp(page)).toBeFocused(); // Safari ne donne pas le focus à un bouton touché
  await expect(nav.locator('.tab.is-active')).toHaveText(/Explorer/);
  expect(await seen.geo()).toBe(0);
  expect(seen.visits()).toBe(0);

  await stamp(page).click();
  await sheet(page).getByRole('button', { name: 'Fermer' }).click();
  await expect(sheet(page)).toBeHidden();
});

test('position refusée : un message, et la recherche marche toujours', async ({ page }) => {
  await page.addInitScript(() => { navigator.geolocation.getCurrentPosition = (_ok, ko) => ko?.({ code: 1, message: '', PERMISSION_DENIED: 1, POSITION_UNAVAILABLE: 2, TIMEOUT: 3 }); });
  await page.goto('/fr/explore/');
  await stamp(page).click();
  await sheet(page).getByRole('button', { name: 'Autour de moi' }).click();
  await expect(sheet(page).getByRole('status')).toHaveText('Localisation refusée. Cherche ton café par son nom.');
  await sheet(page).getByRole('searchbox').fill('8grams');
  await expect(rows(page)).not.toHaveCount(0);
});

for (const [name, at, unit] of [['sur place', LIEGE, /\sm$/], ['hors rayon', { latitude: 50.8467, longitude: 4.3525 }, /\skm$/]] as const) {
  test(`« Autour de moi », ${name} : cinq cafés du plus proche au plus loin, la position ne quitte pas la page`, async ({ page, context }) => {
    await context.grantPermissions(['geolocation']);
    await context.setGeolocation(at);
    const sent: string[] = [];
    await page.goto('/fr/explore/');
    await Promise.all([page.waitForResponse((r) => r.url().endsWith('/api/cafes.json')), stamp(page).click()]); // le guide est lu à l'ouverture, avant toute position
    // Après le toucher, seuls des fichiers statiques peuvent partir (vignettes, icônes) : aucun appel ne peut porter la position, même arrondie.
    page.on('request', (r) => { if (r.method() !== 'GET' || new URL(r.url()).pathname.startsWith('/api/')) sent.push(r.url()); });
    await sheet(page).getByRole('button', { name: 'Autour de moi' }).click();
    await expect(rows(page)).toHaveCount(5);
    const subs = await rows(page).locator('.s').allTextContents();
    for (const s of subs) expect(s).toMatch(unit);
    const m = subs.map((s) => parseFloat(s.split(' · ').pop()!.replace(',', '.')));
    expect(m).toEqual([...m].sort((a, b) => a - b));
    expect(sent).toEqual([]);
  });
}

test('barre repliée en grain : le tampon s’efface avec elle, la déplier n’ouvre rien', async ({ page }) => {
  const seen = await watch(page);
  await page.goto('/fr/explore/');
  const dock = page.locator('[data-tabbar]');
  // Par à-coups, comme le pouce (la molette n'existe pas dans WebKit mobile) : un seul saut pendant que la page se met en place est ignoré.
  await expect(async () => {
    await page.evaluate(() => scrollBy(0, 300));
    await expect(dock).toHaveClass(/is-collapsed/, { timeout: 500 });
  }).toPass();
  await expect(page.locator('[data-stamp]')).toHaveJSProperty('inert', true); // sorti du clavier et des lecteurs d'écran
  await expect(page.locator('[data-stamp]')).toHaveCSS('opacity', '0');
  await page.locator('[data-tabbar-open]').click();
  await expect(dock).not.toHaveClass(/is-collapsed/);
  await expect(stamp(page)).toBeVisible();
  await expect(sheet(page)).toBeHidden();
  expect(await seen.geo()).toBe(0);
  expect(seen.visits()).toBe(0);
});

for (const width of [320, 390]) test(`${width} px : le disque tient dans sa case, sans toucher les libellés voisins`, async ({ page }) => {
  await page.setViewportSize({ width, height: 700 });
  await page.goto('/fr/passport/');
  const box = (await stamp(page).boundingBox())!;
  expect(box.width).toBeGreaterThanOrEqual(44);
  expect(Math.abs(box.x + box.width / 2 - width / 2)).toBeLessThanOrEqual(1);
  for (const label of ['Carte', 'Passeport']) {
    const t = (await page.locator('[data-tabbar] .tab', { hasText: label }).locator('span').boundingBox())!;
    expect(t.x + t.width <= box.x || t.x >= box.x + box.width, `« ${label} » sous le disque`).toBe(true);
  }
  // La pastille de l'onglet actif est bien sous « Passeport », de l'autre côté du disque.
  const pill = (await page.locator('[data-tabbar] .pill').boundingBox())!, tab = (await page.locator('[data-tabbar] .tab.is-active').boundingBox())!;
  expect(Math.abs(pill.x + pill.width / 2 - (tab.x + tab.width / 2))).toBeLessThanOrEqual(2);
});

test('lâcher un glissé sur le tampon : rien ne s’ouvre, la pastille rentre', async ({ page }) => {
  await page.goto('/fr/explore/');
  const tab = (await page.locator('[data-tabbar] .tab.is-active').boundingBox())!, mid = (await stamp(page).boundingBox())!;
  const y = tab.y + tab.height - 4; // sous le disque, sur la barre
  await page.mouse.move(tab.x + tab.width / 2, y);
  await page.mouse.down();
  await page.mouse.move(mid.x + mid.width / 2, y, { steps: 8 });
  await page.mouse.up();
  await expect(page).toHaveURL(/\/fr\/explore\/$/);
  await expect(sheet(page)).toBeHidden();
  await expect(page.locator('[data-tabbar] .tab.is-active')).toHaveText(/Explorer/);
});

test('invité arrivé par le tampon : la fiche lui dit de se connecter, et il y reviendra', async ({ page }) => {
  await page.goto('/fr/explore/');
  await stamp(page).click();
  await sheet(page).getByRole('searchbox').fill('8grams');
  await rows(page).first().click();
  await expect(page).toHaveURL(/\?tampon=1$/);
  await expect(page.locator('.flash.scan a')).toHaveAttribute('href', /\/fr\/connexion\/\?next=.*tampon%3D1/);
  await expect(page.locator('[popover]:popover-open')).toHaveCount(0);
});

test.describe('membre', () => {
  const cookie = process.env.PASSPORT_COOKIE;
  test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');
  // WebKit n'envoie pas un cookie « Secure » en http (ecrans.spec.ts) : la session y est posée sur chaque requête vers nos pages et notre API.
  test.beforeEach(async ({ page, context, baseURL, browserName }) => {
    if (browserName !== 'webkit') return context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
    await page.route((u) => u.origin === new URL(baseURL!).origin && /^\/(fr|api)\//.test(u.pathname), async (r) =>
      r.fulfill({ response: await r.fetch({ headers: { ...r.request().headers(), cookie: `__Secure-better-auth.session_token=${cookie}` } }) }));
  });
  test.afterEach(({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }));

  test('dernières adresses, puis la feuille de visite de la fiche : rien n’est enregistré avant de confirmer', async ({ page }) => {
    const seen = await watch(page);
    await page.goto('/fr/explore/');
    await stamp(page).click();
    await expect(sheet(page).getByRole('heading', { name: 'Dernières adresses' })).toBeVisible();
    expect(await rows(page).count()).toBeLessThanOrEqual(3);
    await sheet(page).getByRole('searchbox').fill('8grams');
    await rows(page).first().click();
    await expect(page).toHaveURL(/\/8grams-[a-z-]+\/\?tampon=1$/);
    await expect(sheet(page)).toHaveCount(0); // la fiche a sa propre barre, sans second tampon
    await expect(page.locator('[popover].sheet:popover-open')).toHaveCount(1);
    await expect(page.locator('[popover].sheet:popover-open').getByRole('button', { name: /Confirmer sur place|Noter ma visite/ }).first()).toBeVisible();
    expect(await seen.geo()).toBe(0);
    expect(seen.visits()).toBe(0);

    // Le même café choisi une seconde fois : la feuille se rouvre, l'écran gardé en mémoire ne suffit pas. Au retour arrière, elle reste fermée.
    await page.keyboard.press('Escape');
    await expect(page.locator('[popover].sheet:popover-open')).toHaveCount(0);
    await page.goBack();
    await expect(page).toHaveURL(/\/fr\/explore\/$/);
    await stamp(page).click();
    await sheet(page).getByRole('searchbox').fill('8grams');
    await rows(page).first().click();
    await expect(page.locator('[popover].sheet:popover-open')).toHaveCount(1);
    await page.keyboard.press('Escape');
    await page.goBack();
    await page.goForward();
    await expect(page).toHaveURL(/\?tampon=1$/);
    await expect(page.locator('[popover].sheet:popover-open')).toHaveCount(0);
  });

  test('onglet → sous-page par un lien, puis retour : la pastille se pose sous le bon onglet sans traverser la barre', async ({ page }) => {
    await page.goto('/fr/passport/');
    // Les deux dans la même image : la barre se resserre en arrivant, l'onglet et sa pastille glissent alors ensemble.
    const ecart = () => page.evaluate(() => { const mid = (s: string) => { const r = document.querySelector(s)!.getBoundingClientRect(); return r.left + r.width / 2; }; return Math.abs(mid('[data-tabbar] .pill') - mid('[data-tabbar] .tab.is-active')); });
    await page.locator('main a[href="/fr/passport/journal/"]').first().click();
    await expect(page).toHaveURL(/\/journal\/$/);
    await expect(page.locator('[data-stamp]')).toBeHidden();
    // Mesurée tout de suite : un trajet depuis une autre case la montrerait ailleurs pendant 380 ms.
    expect(await ecart()).toBeLessThanOrEqual(2);
    await page.goBack();
    await expect(stamp(page)).toBeVisible();
    expect(await ecart()).toBeLessThanOrEqual(2);
  });

  test('« Ajouter une visite passée » mène au remplissage du passeport', async ({ page }) => {
    await page.goto('/fr/explore/');
    await stamp(page).click();
    await sheet(page).getByRole('link', { name: 'Ajouter une visite passée' }).click();
    await expect(page).toHaveURL(/\/fr\/passport\/remplir\/$/);
  });

  test('sous-page : retour et quatre onglets, sans tampon ; de retour sur un onglet, il revient', async ({ page }) => {
    await page.goto('/fr/passport/journal/');
    await expect(page.locator('[data-stamp]')).toBeHidden();
    const pill = (await page.locator('[data-tabbar] .pill').boundingBox())!, tab = (await page.locator('[data-tabbar] .tab.is-active').boundingBox())!;
    expect(Math.abs(pill.x + pill.width / 2 - (tab.x + tab.width / 2))).toBeLessThanOrEqual(2);
    await page.locator('[data-tabbar] .tab', { hasText: 'Explorer' }).click();
    await expect(page).toHaveURL(/\/fr\/explore\/$/);
    await expect(stamp(page)).toBeVisible();
  });
});
