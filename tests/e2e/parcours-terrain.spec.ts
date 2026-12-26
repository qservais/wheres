import { test, expect, type Page } from '@playwright/test';

// Recette du parcours sur le terrain (issue 149) : Explorer filtré → fiche → tampon, quand le réseau, la position ou le téléphone lâchent.
// L'API des visites est simulée : rien n'est écrit, aucun faux passage. Les règles du serveur (un seul gain par jour, précision,
// rayon) sont prouvées par tests/integration/gamification.test.ts et check-in-integrity.test.ts.
// Grille des résultats par support et essais qui restent à faire sur un vrai téléphone : docs/recette-parcours-mobile.md.
const FICHE = '/fr/belgique/liege/8grams-store/';
const OK = { visit: { visitedOn: '2000-01-01' }, newBadges: [], woffees: 0, confirmed: false, ticket: { status: 'declared', from: 1, to: 2 } };
const visitSheet = (page: Page) => page.locator('[popover].sheet:popover-open');
const overflow = (page: Page) => page.evaluate(() => document.documentElement.scrollWidth - innerWidth);

/** Tout ce qui se touche dans une feuille ouverte fait au moins 44 px, tient dans la largeur, et la feuille tient dans l'écran. */
async function touchable(page: Page, sheet: ReturnType<typeof visitSheet>, label: string) {
  const vw = page.viewportSize()!;
  const box = (await sheet.boundingBox())!;
  expect(box.y, `${label} : haut de la feuille`).toBeGreaterThanOrEqual(0);
  expect(box.y + box.height, `${label} : bas de la feuille`).toBeLessThanOrEqual(vw.height + 1);
  const small = await sheet.locator(':is(button, a, input:not([type=hidden]), textarea):visible:not(.visually-hidden)').evaluateAll((els) => els
    .map((e) => ({ r: e.getBoundingClientRect(), n: (e.getAttribute('aria-label') || e.textContent || (e as HTMLInputElement).name || e.tagName).trim().slice(0, 30) }))
    .filter(({ r }) => r.height < 44 || r.width < 44 || r.left < 0 || r.right > innerWidth + 1).map(({ r, n }) => `${n} ${Math.round(r.width)}×${Math.round(r.height)}`));
  expect(small, `${label} : cibles trop petites ou hors écran`).toEqual([]);
  expect(await overflow(page), `${label} : défilement horizontal`).toBeLessThanOrEqual(0);
}

// Texte à 135 % : le plus grand que l'app applique (Base.astro). 320 px : un iPhone en « Zoom de l'écran ».
const SIZES = [[320, 568, '100%'], [320, 568, '135%'], [375, 667, '135%'], [390, 844, '135%']] as const;

for (const [width, height, text] of SIZES) {
  test(`${width} px, texte à ${text}, mouvement réduit : « Où es-tu ? » reste entière, touchable, et se ferme au clavier`, async ({ page, browserName }) => {
    await page.setViewportSize({ width, height });
    await page.emulateMedia({ reducedMotion: 'reduce' });
    await page.goto('/fr/explore/');
    await page.evaluate((f) => { document.documentElement.style.fontSize = f; }, text);
    expect(await overflow(page), 'Explorer : défilement horizontal').toBeLessThanOrEqual(0);
    const stamp = page.getByRole('button', { name: 'Enregistrer un passage' });
    if (browserName === 'chromium') { await stamp.focus(); await page.keyboard.press('Enter'); } else await stamp.click(); // Safari ne donne pas le focus à un bouton
    const sheet = page.getByRole('dialog', { name: 'Où es-tu ?' });
    await expect(sheet).toBeVisible();
    await sheet.getByRole('searchbox').fill('rue');
    await expect(sheet.locator('[data-list] a').first()).toBeVisible();
    await touchable(page, sheet, `où es-tu ${width}`);
    // La dernière action reste atteignable : la feuille défile, elle ne coupe rien.
    const past = sheet.getByRole('link', { name: 'Ajouter une visite passée' });
    await past.scrollIntoViewIfNeeded();
    const b = (await past.boundingBox())!;
    expect(b.y + b.height).toBeLessThanOrEqual(page.viewportSize()!.height + 1);
    await page.keyboard.press('Escape');
    if (await sheet.isVisible()) await page.keyboard.press('Escape'); // Chromium : le premier vide le champ
    await expect(sheet).toBeHidden();
    if (browserName === 'chromium') await expect(stamp).toBeFocused();
  });
}

test('Explorer filtré → fiche → retour : la recherche, les résultats et le défilement sont retrouvés', async ({ page }) => {
  await page.goto('/fr/explore/');
  const q = page.locator('main input[type=search]').first();
  await q.fill('rue');
  const results = page.locator('[data-results] > li:not([hidden])');
  await expect(results.first()).toBeVisible();
  await page.waitForTimeout(500); // le filtre suit la frappe avec un léger retard
  const n = await results.count();
  expect(n).toBeGreaterThan(1);
  await results.nth(n - 1).scrollIntoViewIfNeeded();
  const y = await page.evaluate(() => scrollY);
  const href = (await results.nth(n - 1).locator('a[href*="/belgique/"]').first().getAttribute('href'))!;
  await results.nth(n - 1).locator('a[href*="/belgique/"]').first().click();
  await expect(page).toHaveURL(new RegExp(href.replace(/[?].*$/, '')), { timeout: 30_000 });
  await page.goBack();
  await expect(page).toHaveURL(/\/fr\/explore\//);
  await expect(q).toHaveValue('rue');
  await expect(results).toHaveCount(n);
  await expect.poll(async () => Math.abs((await page.evaluate(() => scrollY)) - y)).toBeLessThan(8);
});

test.describe('membre', () => {
  const cookie = process.env.PASSPORT_COOKIE;
  test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');
  test.setTimeout(120_000); // le ticket est rendu par le serveur : lent au premier passage en dev
  let posts: string[];
  // WebKit n'envoie pas un cookie « Secure » en http : la session y est posée sur chaque requête (comme tampon.spec.ts).
  test.beforeEach(async ({ page, context, baseURL, browserName }) => {
    posts = [];
    page.on('request', (r) => { if (r.method() === 'POST' && new URL(r.url()).pathname.startsWith('/api/visits')) posts.push(r.postData() ?? ''); });
    if (browserName !== 'webkit') { await context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]); return; }
    await page.route((u) => u.origin === new URL(baseURL!).origin && /^\/(fr|api)\//.test(u.pathname), async (r) =>
      r.fulfill({ response: await r.fetch({ headers: { ...r.request().headers(), cookie: `__Secure-better-auth.session_token=${cookie}` } }) }));
  });
  test.afterEach(({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }));

  /** Arrive sur la fiche par le tampon : la feuille de visite est ouverte. */
  async function arrive(page: Page) {
    await page.goto(`${FICHE}?tampon=1`);
    test.skip(!(await page.locator('.trio .visit-btn.go').isVisible()), 'visite du jour déjà enregistrée');
    await expect(visitSheet(page)).toHaveCount(1);
    return visitSheet(page);
  }
  const state = (page: Page) => page.locator('[data-cafe-actions] [data-bar]').getAttribute('data-bar');
  /** La seule saisie de la feuille : un autre jour, déplié à la demande (la note et la photo se proposent dans le ticket). */
  const DAY = '2020-01-02';
  const pickDay = async (sheet: ReturnType<typeof visitSheet>) => { await sheet.getByText('Un autre jour ?').click(); await sheet.locator('input[name=visitedOn]').fill(DAY); };

  test('double toucher sur un réseau lent : un seul envoi, boutons en attente, un seul ticket', async ({ page }) => {
    let answer!: () => void;
    const slow = new Promise<void>((f) => { answer = f; }); // le réseau ne répond que quand le test a tout regardé
    await page.route('**/api/visits/', async (r) => { if (r.request().method() !== 'POST') return r.fallback(); await slow; await r.fulfill({ json: OK }); });
    const sheet = await arrive(page);
    const note = sheet.getByRole('button', { name: /Noter ma visite/ });
    await note.evaluate((b: HTMLButtonElement) => { b.click(); b.click(); }); // deux touchers dans la même image
    await expect(sheet.locator('form')).toHaveAttribute('aria-busy', 'true');
    await expect(sheet.locator('[data-status]')).toHaveText('Enregistrement de ta visite…');
    for (const b of await sheet.locator('[data-submit]').all()) await expect(b).toBeDisabled();
    await note.click({ force: true }).catch(() => {}); // un troisième, pendant l'attente
    answer();
    await expect(page.locator('.cafe-actions [data-ticket]')).toHaveCount(1, { timeout: 60_000 });
    await expect(visitSheet(page)).toHaveCount(0);
    expect(posts).toHaveLength(1);
  });

  test('réseau coupé à l’envoi : pas de faux succès, la date choisie reste, réessayer suffit', async ({ page }) => {
    let cut = true;
    await page.route('**/api/visits/', (r) => (r.request().method() !== 'POST' ? r.fallback() : cut ? r.abort('internetdisconnected') : r.fulfill({ json: OK })));
    const sheet = await arrive(page);
    const before = await state(page);
    await pickDay(sheet);
    await sheet.getByRole('button', { name: /Noter ma visite/ }).click();
    await expect(sheet.locator('[data-status]')).toHaveText('Connexion perdue : ta visite n’est pas encore enregistrée. Réessaie.');
    await expect(sheet).toBeVisible();
    await expect(page.locator('[data-ticket]')).toHaveCount(0);
    expect(await state(page)).toBe(before);
    await expect(sheet.locator('input[name=visitedOn]')).toHaveValue(DAY);
    for (const b of await sheet.locator('[data-submit]').all()) await expect(b).toBeEnabled();
    cut = false;
    await sheet.getByRole('button', { name: /Noter ma visite/ }).click();
    await expect(page.locator('.cafe-actions [data-ticket]')).toHaveCount(1, { timeout: 60_000 });
    expect(posts).toHaveLength(2);
    expect(posts[1]).toMatch(new RegExp(`name="visitedOn"\\r\\n\\r\\n${DAY}`));
  });

  for (const code of [429, 503]) test(`serveur en panne (${code}) : un message sur place, on reste sur la fiche, la saisie n’est pas perdue`, async ({ page }) => {
    await page.route('**/api/visits/', (r) => (r.request().method() !== 'POST' ? r.fallback() : r.fulfill({ status: code, contentType: 'text/plain', body: 'Trop de demandes' })));
    const sheet = await arrive(page);
    await pickDay(sheet);
    await sheet.getByRole('button', { name: /Noter ma visite/ }).click();
    await expect(sheet.locator('[data-status]')).toHaveText('Ça coince de notre côté : on n’a pas pu confirmer ta visite. Réessaie dans un instant, elle ne sera pas comptée deux fois.');
    await expect(sheet.locator('[data-status]')).toBeInViewport();
    await expect(page).toHaveURL(/\?tampon=1$/);
    await expect(sheet.locator('input[name=visitedOn]')).toHaveValue(DAY);
    await expect(page.locator('[data-ticket]')).toHaveCount(0);
    expect(posts).toHaveLength(1); // pas de second envoi par le formulaire classique
  });

  test('position imprécise : envoyée telle quelle, le serveur tranche, la page n’annonce pas un tampon', async ({ page, context, browserName }) => {
    test.skip(browserName === 'webkit', 'permissions de position : Chromium seulement dans Playwright');
    await page.route('**/api/visits/', (r) => (r.request().method() !== 'POST' ? r.fallback() : r.fulfill({ json: OK })));
    await context.grantPermissions(['geolocation']);
    await context.setGeolocation({ latitude: 50.6326, longitude: 5.5797, accuracy: 900 });
    const sheet = await arrive(page);
    await sheet.getByRole('button', { name: /Confirmer sur place/ }).click();
    await expect(page.locator('.cafe-actions [data-ticket]')).toHaveCount(1, { timeout: 60_000 });
    expect(posts).toHaveLength(1);
    expect(posts[0]).toMatch(/name="accuracy"\r\n\r\n900/);
    await expect(page.locator('.cafe-actions [data-ticket="confirmed"]')).toHaveCount(0);
    await expect(page.locator('.trio .stamped')).toBeHidden();
  });

  test('téléphone verrouillé pendant la recherche de position, puis repris : rien d’envoyé, la saisie reste, on peut noter', async ({ page }) => {
    // La position ne répond qu'au retour, par un délai dépassé : c'est ce que fait un iPhone verrouillé en cours de lecture.
    await page.addInitScript(() => {
      navigator.geolocation.getCurrentPosition = (_ok, ko) => { (window as any).__late = () => ko?.({ code: 3, message: '', PERMISSION_DENIED: 1, POSITION_UNAVAILABLE: 2, TIMEOUT: 3 }); };
      (window as any).__vis = (v: DocumentVisibilityState) => { Object.defineProperty(document, 'visibilityState', { configurable: true, get: () => v }); document.dispatchEvent(new Event('visibilitychange')); };
    });
    const sheet = await arrive(page);
    await pickDay(sheet);
    await sheet.getByRole('button', { name: /Confirmer sur place/ }).click();
    await expect(sheet.locator('[data-status]')).toHaveText('On cherche où tu es…');
    await page.evaluate(() => (window as any).__vis('hidden'));
    await page.evaluate(() => { (window as any).__vis('visible'); (window as any).__late(); });
    await expect(sheet.locator('[data-status]')).toHaveText('Position refusée ou introuvable. Tu peux la noter sans confirmation.');
    await expect(sheet).toBeVisible();
    await expect(sheet.locator('input[name=visitedOn]')).toHaveValue(DAY);
    await expect(sheet.getByRole('button', { name: /Noter ma visite/ })).toBeFocused();
    for (const b of await sheet.locator('[data-submit]').all()) await expect(b).toBeEnabled();
    expect(posts).toHaveLength(0);
    await expect(page.locator('[data-ticket]')).toHaveCount(0);
  });

  for (const [width, height, text] of SIZES) test(`${width} px, texte à ${text}, mouvement réduit : la feuille de visite reste entière et touchable, « Annuler » à portée`, async ({ page }) => {
    await page.setViewportSize({ width, height });
    await page.emulateMedia({ reducedMotion: 'reduce' });
    const sheet = await arrive(page);
    await page.evaluate((f) => { document.documentElement.style.fontSize = f; }, text);
    await touchable(page, sheet, `ma visite ${width}`);
    const cancel = sheet.getByRole('button', { name: 'Annuler' });
    await cancel.scrollIntoViewIfNeeded();
    const b = (await cancel.boundingBox())!;
    expect(b.y + b.height).toBeLessThanOrEqual(page.viewportSize()!.height + 1);
    await cancel.click();
    await expect(visitSheet(page)).toHaveCount(0);
    expect(posts).toHaveLength(0);
  });
});
