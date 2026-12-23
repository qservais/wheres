import { test, expect, type Page } from '@playwright/test';

// « Ton année en cafés » (/fr/passport/annee/) : page privée, un écran par donnée réelle, récapitulatif partageable.
// Session locale dans PASSPORT_COOKIE (compte avec au moins une visite datée de l'année en cours, sinon ces tests sont sautés) ;
// YEAR_EMPTY_COOKIE : session d'un compte sans visite cette année, pour l'état vide.
const PAGE = '/fr/passport/annee/';
const session = (value: string, baseURL: string) => ({ name: '__Secure-better-auth.session_token', value, domain: new URL(baseURL).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' as const });
const screens = (page: Page) => page.locator('[data-year] .scr');
const overflowX = (page: Page) => page.evaluate(() => { const r = document.querySelector('[data-year]')!; return Math.max(r.scrollWidth - r.clientWidth, document.documentElement.scrollWidth - innerWidth); });
/** Écran actuellement calé en haut du défilement. */
const shown = (page: Page) => page.evaluate(() => { const r = document.querySelector('[data-year]')!; return [...r.querySelectorAll<HTMLElement>('.scr')].findIndex((s) => Math.abs(s.offsetTop - r.scrollTop) < 4) + 1; });

test('sans session : la page de l’année renvoie à la connexion', async ({ page }) => {
  await page.goto(PAGE);
  await expect(page).toHaveURL(/\/fr\/connexion\/\?next=%2Ffr%2Fpassport%2Fannee%2F/);
});

test.describe('année racontée', () => {
  const cookie = process.env.PASSPORT_COOKIE;
  test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');
  test.beforeEach(async ({ context, baseURL, page }) => {
    await context.addCookies([session(cookie!, baseURL!)]);
    const res = await page.goto(PAGE);
    expect(res!.headers()['cache-control']).toBe('private, no-store');
    test.skip((await screens(page).count()) < 2, 'ce compte n’a aucune visite datée de cette année');
  });

  test('entrée depuis le passeport ; page privée, jamais indexée', async ({ page }) => {
    await expect(page.locator('meta[name="robots"]')).toHaveAttribute('content', /noindex/);
    await page.goto('/fr/passport/');
    const link = page.locator('[data-year-link]');
    await expect(link).toContainText('Ton année en cafés');
    expect((await link.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await link.click();
    await expect(page).toHaveURL(/\/fr\/passport\/annee\/$/);
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Ton année en cafés');
  });

  test('un écran plein par donnée : un titre chacun, jamais un zéro, rien ne déborde', async ({ page }) => {
    const n = await screens(page).count();
    expect(n).toBeGreaterThanOrEqual(3); // ouverture, au moins les cafés, récapitulatif
    const vh = page.viewportSize()!.height;
    for (const s of await screens(page).all()) {
      await expect(s.getByRole('heading')).toHaveCount(1);
      expect((await s.boundingBox())!.height).toBeGreaterThanOrEqual(vh - 1);
    }
    for (const el of await page.locator('[data-count], .figs dd').all()) expect(Number(await el.textContent())).toBeGreaterThan(0);
    await expect(screens(page).last().locator('.card')).toContainText('Mon année en cafés');
    await expect(screens(page).last().locator('.card')).toContainText('wheres.coffee');
    expect(await overflowX(page)).toBeLessThanOrEqual(0);
    // Le site reste dessous : ni barre du bas ni en-tête par-dessus l'affiche.
    await expect(page.locator('[data-tabbar]')).toHaveCount(0);
    expect(await page.evaluate(() => document.elementFromPoint(innerWidth / 2, 4)?.closest('[data-year]') !== null)).toBe(true);
    // Ce que l'affiche recouvre n'est plus atteignable, ni au lecteur d'écran ni au clavier : « Fermer » vient en premier.
    await expect(page.getByRole('banner')).toHaveCount(0);
    await expect(page.getByRole('contentinfo')).toHaveCount(0);
    await expect(page.locator('.skip')).toBeHidden();
    await page.keyboard.press('Tab');
    await expect(page.getByRole('link', { name: 'Fermer' })).toBeFocused();
  });

  test('on avance au toucher, par « Suite », au clavier et au défilement ; l’avancée est annoncée ; le chiffre se compte', async ({ page }) => {
    const n = await screens(page).count();
    const count = page.locator('[data-year-count]'), status = page.locator('[data-year-status]');
    await expect(count).toHaveText(`1 / ${n}`);
    await expect(status).toHaveText(`Écran 1 sur ${n} : Ton année en cafés`);
    // Toucher l'affiche (hors bouton) : écran suivant.
    await screens(page).first().click({ position: { x: 20, y: 300 } });
    await expect(count).toHaveText(`2 / ${n}`);
    await expect.poll(() => shown(page)).toBe(2);
    await expect(status).toHaveText(new RegExp(`^Écran 2 sur ${n} : .+`));
    // Le chiffre part de zéro et s'arrête sur la valeur rendue par le serveur.
    const figure = screens(page).nth(1).locator('[data-count]');
    const html = await (await page.request.get(PAGE)).text();
    const want = html.match(/data-count[^>]*>(\d+)</)![1];
    await expect(figure).toHaveText(want, { timeout: 10_000 });
    if (n > 2) {
      const next = screens(page).nth(1).getByRole('link', { name: 'Suite' });
      expect((await next.boundingBox())!.height).toBeGreaterThanOrEqual(44);
      await next.focus();
      await page.keyboard.press('Enter');
      await expect(count).toHaveText(`3 / ${n}`);
    }
    // Défilement : le dernier écran se cale, le compteur suit.
    await page.evaluate(() => { const r = document.querySelector('[data-year]')!; r.scrollTo({ top: r.scrollHeight, behavior: 'instant' }); });
    await expect(count).toHaveText(`${n} / ${n}`);
    await expect(status).toHaveText(`Écran ${n} sur ${n} : Mon année en cafés`);
    await expect(page.getByRole('link', { name: 'Fermer' })).toHaveAttribute('href', '/fr/passport/');
  });

  test('mouvement : l’aplat monte, le titre se dévoile par le bas, le papier se pose ; jamais un simple fondu', async ({ page }) => {
    await expect(page.locator('[data-year]')).toHaveAttribute('data-live', '');
    const anim = (sel: string) => page.locator(sel).first().evaluate((el) => getComputedStyle(el).animationName);
    expect(await screens(page).first().evaluate((el) => getComputedStyle(el, '::before').animationName)).toBe('yr-rise');
    expect(await shown(page)).toBe(1); // l'aplat qui monte ne déplace pas le défilement
    await expect(screens(page).first()).toHaveClass(/is-in/);
    expect(await anim('.scr.is-in .t')).toBe('unveil-up');
    expect(await anim('.scr.is-in .paper')).toBe('yr-land');
    expect(await anim('.scr.is-in .disc')).toBe('yr-slap');
    // Un écran pas encore atteint garde son contenu en réserve, puis le fait arriver.
    const second = screens(page).nth(1);
    await expect(second.locator('.paper')).toHaveCSS('opacity', '0');
    await expect(second.getByRole('heading')).toHaveCount(1); // en réserve, mais toujours lu
    await screens(page).first().getByRole('link', { name: 'Commencer' }).click();
    await expect(second).toHaveClass(/is-in/);
    await expect(second.locator('.paper')).toHaveCSS('opacity', '1');
  });

  test('partage : un texte et l’adresse du site, jamais une page personnelle', async ({ page }) => {
    await page.addInitScript(() => { Object.defineProperty(navigator, 'share', { configurable: true, value: (d: ShareData) => { (window as any).__shared = d; return Promise.resolve(); } }); });
    await page.goto(PAGE);
    await page.evaluate(() => { const r = document.querySelector('[data-year]')!; r.scrollTo({ top: r.scrollHeight, behavior: 'instant' }); });
    const share = page.getByRole('button', { name: 'Partager' });
    await expect(share).toBeVisible();
    expect((await share.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await share.click();
    const shared = await page.evaluate(() => (window as any).__shared as ShareData);
    expect(shared.url).toBe(`${new URL(page.url()).origin}/fr/`);
    expect(shared.text).toMatch(/^Mon année \d{4} en cafés : \d+ caf/);
    expect(JSON.stringify(shared)).not.toMatch(/passport|membres|@/);
  });

  test.describe('mouvement réduit', () => {
    test.use({ reducedMotion: 'reduce' });
    test('tout est posé d’emblée, les chiffres sont là, on avance sans glissement', async ({ page }) => {
      await expect(page.locator('[data-year]')).not.toHaveAttribute('data-live', /.*/);
      for (const el of await page.locator('.scr .paper, .scr .card').all()) await expect(el).toBeAttached();
      expect(await page.locator('.scr .paper').evaluateAll((els) => els.every((e) => getComputedStyle(e).visibility === 'visible' && getComputedStyle(e).animationName === 'none'))).toBe(true);
      const html = await (await page.request.get(PAGE)).text();
      await expect(screens(page).nth(1).locator('[data-count]')).toHaveText(html.match(/data-count[^>]*>(\d+)</)![1]);
      await screens(page).first().getByRole('link', { name: 'Commencer' }).click();
      expect(await shown(page)).toBe(2);
    });
  });

  test('sans JS : tous les écrans sont lisibles et les liens « Suite » mènent à l’écran suivant', async ({ browser, baseURL }) => {
    const ctx = await browser.newContext({ javaScriptEnabled: false, baseURL, viewport: { width: 390, height: 844 } });
    await ctx.addCookies([session(cookie!, baseURL!)]);
    const page = await ctx.newPage();
    await page.goto(PAGE);
    expect(await page.locator('.scr .paper').evaluateAll((els) => els.every((e) => getComputedStyle(e).visibility === 'visible'))).toBe(true);
    await expect(page.getByRole('button', { name: 'Partager' })).toBeHidden(); // sans navigator.share, pas de bouton mort
    await page.getByRole('link', { name: 'Commencer' }).click();
    await expect(page).toHaveURL(/#e-2$/);
    await expect(page.locator('#e-2')).toBeInViewport({ ratio: 0.9 });
    await ctx.close();
  });
});

test.describe('année vide', () => {
  const cookie = process.env.YEAR_EMPTY_COOKIE;
  test.skip(!cookie, 'YEAR_EMPTY_COOKIE absent : pas de compte sans visite cette année');
  test.beforeEach(async ({ context, baseURL }) => { await context.addCookies([session(cookie!, baseURL!)]); });

  test('un état vide sobre qui renvoie vers Explorer : ni chiffre, ni zéro, ni récapitulatif', async ({ page }) => {
    await page.goto(PAGE);
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Ton année en cafés');
    await expect(screens(page)).toHaveCount(1);
    await expect(page.locator('.paper')).toContainText('attend son premier café');
    await expect(page.locator('[data-count], .card, [data-year-count], [data-share]')).toHaveCount(0);
    await expect(page.locator('[data-year]')).not.toContainText(/\b0\b/);
    const go = page.getByRole('link', { name: 'Explorer les cafés' });
    await expect(go).toHaveAttribute('href', '/fr/explore/');
    expect((await go.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    expect(await overflowX(page)).toBeLessThanOrEqual(0);
  });

  test('le passeport ne propose pas l’année tant qu’elle est vide', async ({ page }) => {
    await page.goto('/fr/passport/');
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Mon passeport');
    await expect(page.locator('[data-year-link]')).toHaveCount(0);
  });
});
