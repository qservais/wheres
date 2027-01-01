import { expect, test, type Page } from '@playwright/test';

// L'Accueil (src/pages/[lang]/index.astro) : la couverture d'un invité, celle d'un habitué, et ce qui ne bouge jamais autour.
// Les villes suivantes et l'affiche « Escale à » se jugent dans tests/integration/accueil.test.ts (la base de ces tests n'a qu'une ville publiée).
const geo = { latitude: 50.6455, longitude: 5.5734 };
const session = async (page: Page, value: string, baseURL: string) => page.context().addCookies([{ name: '__Secure-better-auth.session_token', value, domain: new URL(baseURL).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
const sansDebord = (page: Page) => page.evaluate(() => document.documentElement.scrollWidth - innerWidth);

test.describe('invité', () => {
  test('la une : le guide se présente, un café, une seule action Miel au premier écran, cache public', async ({ page }) => {
    const res = await page.goto('/fr/');
    expect(res?.headers()['cache-control']).toBe('public, s-maxage=300');
    await expect(page).toHaveTitle("Where's Coffee? Les meilleurs cafés et coffee shops, ville par ville");
    const une = page.locator('[data-une="magazine"]');
    await expect(page.getByRole('heading', { level: 1 })).toHaveAccessibleName(/Where's Coffee\?/);
    await expect(une.locator('.filets')).toHaveText(/^Le guide des cafés indépendants\s*N°\s\d\d$/);
    const cta = une.getByRole('link', { name: 'Voir le café', exact: true });
    await expect(cta).toHaveAttribute('href', /^\/fr\/belgique\/liege\/[^/]+\/$/);
    await expect(une.locator('.mag-photo')).toHaveAttribute('href', (await cta.getAttribute('href'))!);
    await expect(une.locator('.act-main')).toHaveCount(1);
    await expect(une.locator('[data-statut]')).not.toBeEmpty();
    if (page.viewportSize()!.height >= 800) await expect(cta).toBeInViewport({ ratio: 1 });
    expect(await sansDebord(page)).toBeLessThanOrEqual(0);
  });

  test('la suite : le premier tampon, la sélection, un quartier, les envies, le hasard, l’indépendance', async ({ page }) => {
    await page.goto('/fr/');
    const main = page.locator('main');
    const rappel = main.locator('.rappel');
    await expect(rappel).toHaveCount(1); // un seul rappel, jamais une pile
    await expect(rappel.getByRole('heading')).toHaveText('Ton premier tampon');
    await expect(rappel.getByRole('link', { name: 'Découvrir le passeport' })).toHaveAttribute('href', '/fr/passport/');
    for (const a of await main.locator('.s-photos li:not([hidden]) a').all()) await expect(a).toHaveAccessibleName(/\S+, \S+/); // le nom et la rue, même quand l'ordinateur ne montre que la photo
    const hrefs = await main.locator('.s-photos a').evaluateAll((l) => l.map((a) => a.getAttribute('href') ?? ''));
    expect(hrefs.length).toBeGreaterThan(0);
    for (const h of hrefs) expect(h).toMatch(/^\/fr\/belgique\/liege\/[^/]+\/$/);
    await expect(main.getByRole('link', { name: 'Tous les cafés de Liège' })).toHaveAttribute('href', '/fr/belgique/liege/');
    await expect(main.getByRole('link', { name: 'Aucun établissement ne paie pour figurer dans le guide.' })).toHaveAttribute('href', '/fr/methode/');
    for (const href of await main.locator('.themes a, .s-tete a, .quartier a').evaluateAll((l) => l.map((a) => a.getAttribute('href')!))) expect((await page.request.get(href)).status(), href).toBe(200);
    await main.getByRole('link', { name: 'Un café au hasard' }).click();
    await expect(page).toHaveURL(/\/fr\/belgique\/liege\/[a-z0-9-]+\/$/);
  });

  test('« Autour de moi » ne demande la position qu’au toucher, et ne la met jamais dans l’adresse', async ({ page, context }) => {
    await context.grantPermissions(['geolocation']);
    await context.setGeolocation(geo);
    await page.addInitScript(() => {
      (window as any).__geo = 0;
      const orig = navigator.geolocation.getCurrentPosition.bind(navigator.geolocation);
      navigator.geolocation.getCurrentPosition = (...a: Parameters<typeof orig>) => { (window as any).__geo++; return orig(...a); };
    });
    await page.goto('/fr/');
    await page.waitForTimeout(500);
    expect(await page.evaluate(() => (window as any).__geo)).toBe(0);
    await page.locator('[data-nearby]:visible').click();
    await page.waitForURL('**/fr/explore/');
    expect(page.url()).not.toMatch(/50\.64|5\.57/);
    await expect(page.getByText('Trié par distance')).toBeVisible();
  });

  test('stockage bloqué : « Autour de moi » mène quand même à Explorer', async ({ page, context }) => {
    await context.grantPermissions(['geolocation']);
    await context.setGeolocation(geo);
    await page.addInitScript(() => Object.defineProperty(window, 'sessionStorage', { get() { throw new DOMException('The operation is insecure.', 'SecurityError'); } }));
    await page.goto('/fr/');
    await page.locator('[data-nearby]:visible').click();
    await page.waitForURL('**/fr/explore/');
  });

  test('la loupe : le champ s’ouvre curseur dedans, « Liège » mène au guide, Échap referme', async ({ page }) => {
    await page.goto('/fr/');
    const champ = page.getByRole('combobox', { name: /Chercher un café/ });
    await expect(champ).toBeHidden();
    await page.locator('a[data-chercher]:visible').click();
    await expect(champ).toBeFocused();
    await page.keyboard.press('Escape');
    if (await champ.isVisible()) await page.keyboard.press('Escape'); // la première touche referme les propositions
    await expect(champ).toBeHidden();
    await page.locator('a[data-chercher]:visible').click();
    await champ.fill('liege');
    await page.keyboard.press('Enter');
    await page.waitForURL('**/fr/belgique/liege/');
  });

  test('chaque commande visible de la une fait 44 px, la barre du bas ne cache pas la fin de la page', async ({ page }) => {
    await page.goto('/fr/');
    for (const l of await page.locator('.ville-bar a:visible, .ville-bar button:visible, .une a:visible, .une button:visible').all()) expect((await l.boundingBox())!.height, await l.innerText()).toBeGreaterThanOrEqual(44);
    await page.getByRole('link', { name: 'Remonter à la une' }).scrollIntoViewIfNeeded();
    await page.getByRole('link', { name: 'Remonter à la une' }).click();
    await expect.poll(() => page.evaluate(() => scrollY)).toBe(0);
  });
});

test.describe('habitué', () => {
  const cookie = process.env.DHAB_COOKIE;
  test.skip(!cookie, 'DHAB_COOKIE absent : pas de membre avec une habitude');
  // Un mardi matin figé : sans lui, le premier test était ignoré selon l'heure du passage.
  const MARDI = '2026-12-22T10:00:00Z';
  test.beforeEach(async ({ page, baseURL }) => { await session(page, cookie!, baseURL!); await page.context().addCookies([{ name: 'wc_maintenant', value: MARDI, url: baseURL! }]); await page.clock.setFixedTime(new Date(MARDI)); });

  test('« Comme d’hab ? » ouvre l’Accueil ; « Surprends-moi » change le titre et le café, la ville et le cadre ne bougent pas', async ({ page }) => {
    const res = await page.goto('/fr/');
    expect(res?.headers()['cache-control']).toBe('private, no-store');
    const une = page.locator('[data-une="dhab"]'), h1 = page.getByRole('heading', { level: 1 });
    test.skip(await une.count() === 0, 'l’habitude du compte de test ne vaut pas à cette heure');
    await expect(h1).toHaveText(/Comme\s*d’hab \?/);
    await page.locator('.id-photo').evaluate((e) => Promise.all(e.getAnimations().map((x) => x.finished))); // la photo finit de se poser avant la mesure
    const cadre = () => page.locator('.id-photo .cadre').boundingBox(), avant = await cadre();
    const cafe = () => page.locator('.id-infos [data-on] h2').innerText(), premier = await cafe();
    const autre = page.locator('.id-gestes [data-on] button[data-envie]').last();
    const envie = await autre.getAttribute('data-envie');
    await autre.click();
    // Un bord déchiré qui monte, sur la photo d'avant seulement : tous les textes ont déjà changé, entiers, à la même image.
    expect(await page.evaluate(() => { const l = [...document.querySelectorAll('.id-photo [data-part], .id-photo [data-on]')]; return l.map((e) => getComputedStyle(e).animationName).sort(); })).toEqual(['ac-part', 'none']);
    expect(await page.evaluate(() => [...document.querySelectorAll('[data-une="dhab"] [data-idee]')].filter((e) => !e.closest('.id-photo') && !e.hasAttribute('data-on') && getComputedStyle(e).visibility !== 'hidden').length)).toBe(0);
    expect(await page.evaluate(() => [...document.querySelectorAll('[data-une="dhab"] [data-idee][data-on]')].filter((e) => !e.closest('.id-photo') && (getComputedStyle(e).clipPath !== 'none' || getComputedStyle(e).opacity !== '1')).length)).toBe(0);
    await expect(page.locator('.id-gestes [data-on] button').first()).toBeFocused(); // le bouton touché s'efface : le foyer suit
    await expect(page.locator('.id-infos [data-on]')).toHaveAttribute('data-idee', envie!);
    expect(await cafe()).not.toBe(premier);
    await page.waitForTimeout(500);
    expect(await cadre()).toEqual(avant); // même place au pixel près
    await expect(h1.locator('[data-on]')).not.toHaveText(/Comme/);
    await expect(page.locator('[data-idee]:not([data-on])').first()).toHaveJSProperty('inert', true);
    // Le retour est toujours proposé.
    await page.locator('.id-gestes [data-on] button[data-envie="dhab"]').click();
    expect(await cafe()).toBe(premier);
    expect(await sansDebord(page)).toBeLessThanOrEqual(0);
  });

  test('sans JavaScript, l’envie se choisit par l’adresse', async ({ browser, baseURL }) => {
    const ctx = await browser.newContext({ javaScriptEnabled: false, baseURL });
    const page = await ctx.newPage();
    await session(page, cookie!, baseURL!);
    await page.goto('/fr/');
    const b = page.locator('.id-gestes [data-on] button[data-envie]').last();
    if (await b.count()) {
      const envie = (await b.getAttribute('data-envie'))!;
      await b.click();
      await expect(page).toHaveURL(new RegExp(`[?&]envie=${envie}$`));
      await expect(page.locator('.id-infos [data-on]')).toHaveAttribute('data-idee', envie);
    }
    await ctx.close();
  });
});

// La base des tests n'a qu'une ville : le lien d'une autre est posé à la main dans « Mes villes ». Ce qui compte ici est le passage d'une page à l'autre.
for (const calme of [false, true]) test(`changer de ville : la page d’avant se déchire par-dessus la neuve${calme ? ', sauf mouvement réduit' : ''}`, async ({ page }) => {
  if (calme) await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.addInitScript(() => {
    new MutationObserver(() => { const v = document.querySelector('.ac-volet.ville'); if (v) { (window as any).__volet = v.querySelectorAll('[id], [data-accueil]').length; (window as any).__adhesif = getComputedStyle(v.querySelector('.essai')!).position; } }).observe(document, { childList: true, subtree: true });
  });
  await page.goto('/fr/', { waitUntil: 'load' });
  await expect(page.locator('[data-une]').first()).toBeVisible();
  await page.evaluate(() => {
    const villes = document.getElementById('villes') ?? document.body.appendChild(Object.assign(document.createElement('div'), { id: 'villes' }));
    villes.innerHTML = '<a data-ville="ailleurs" href="/fr/?ville=liege&d=1">Ailleurs</a>';
    document.querySelector('[data-une]:not([hidden])')!.insertAdjacentHTML('beforeend', '<i class="essai"></i>');
    villes.querySelector('a')!.click();
  });
  await expect(page).toHaveURL(/d=1/);
  await expect(page.locator('.ac-volet')).toHaveCount(0);
  await expect(page.locator('html')).not.toHaveAttribute('data-dechire', /.*/);
  expect(await page.evaluate(() => (window as any).__volet)).toBe(calme ? undefined : 0); // 0 : aucun identifiant en double pendant le passage
  expect(await page.evaluate(() => (window as any).__adhesif)).toBe(calme ? undefined : 'static'); // le voile ne s'étale pas sur l'adhésif de la feuille qui part
});
