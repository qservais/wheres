// Le grand tampon : une visite confirmée frappe la page du passeport, puis laisse la place au ticket. Réponse de l'API simulée, rien n'est écrit.
import { expect, test, type Page } from '@playwright/test';

const cookie = process.env.PASSPORT_COOKIE, FICHE = '/fr/belgique/liege/8grams-store/';
test.skip(!cookie, 'PASSPORT_COOKIE manquant');

test.beforeEach(async ({ page, context, baseURL, browserName }) => {
  if (browserName !== 'webkit') return context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await page.route((u) => u.origin === new URL(baseURL!).origin && /^\/(fr|api)\//.test(u.pathname), async (r) =>
    r.fulfill({ response: await r.fetch({ headers: { ...r.request().headers(), cookie: `__Secure-better-auth.session_token=${cookie}` } }) }));
});
test.afterEach(({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }));

const jour = new Date().toLocaleDateString('en-CA', { timeZone: 'Europe/Brussels' });
/** Confirme une visite au comptoir : position et réponse simulées. Les vibrations demandées sont comptées avec leur instant. */
async function tamponne(page: Page, confirmed = true, newBadges: string[] = []) {
  await page.route('**/api/visits/', (r) => (r.request().method() !== 'POST' ? r.fallback() : r.fulfill({
    json: { visit: { id: 'e2e-x', visitedOn: jour, confirmedAt: confirmed ? Date.parse('2026-12-31T10:36:00Z') : null }, newBadges, woffees: 0, confirmed, secrets: 0, ticket: { status: confirmed ? 'confirmed' : 'far', from: 1, to: 2 } },
  })));
  await page.goto(FICHE);
  await page.evaluate(() => {
    const el = document.querySelector<HTMLElement>('[data-cafe-actions]')!;
    navigator.geolocation.getCurrentPosition = (ok) => ok({ coords: { latitude: Number(el.dataset.lat), longitude: Number(el.dataset.lon), accuracy: 10 } } as GeolocationPosition);
    const w = window as unknown as { coups: number }; w.coups = 0;
    document.addEventListener('wc:haptic', (e) => { if ((e as CustomEvent).detail === 'checkin') w.coups++; });
  });
  await page.locator('.trio .visit-btn.go').click();
  await page.locator('[popover].sheet:popover-open').getByRole('button', { name: /Confirmer sur place/ }).click();
}
const coups = (page: Page) => page.evaluate(() => (window as unknown as { coups: number }).coups);
const scene = (page: Page) => page.locator('.grand-tampon'), ticket = (page: Page) => page.locator('.cafe-actions [data-ticket]');

test('il imprime la vraie visite, vibre une fois, puis le ticket arrive', async ({ page }) => {
  await tamponne(page);
  await expect(scene(page)).toBeVisible();
  await expect(scene(page)).toHaveAttribute('aria-hidden', 'true');
  await expect(scene(page).locator('text', { hasText: 'VISITE CONFIRMÉE' })).toHaveCount(1);
  await expect(scene(page).locator('text', { hasText: /^11\s?h\s?36$/ })).toHaveCount(1); // l'heure du café
  await expect(scene(page).locator('[data-gt="nom"]')).toHaveText(['8GRAMS', 'STORE']);
  await expect(scene(page)).toHaveCount(0);
  expect(await coups(page)).toBe(1);
  await expect(ticket(page)).toHaveCount(1, { timeout: 60_000 });
});

test('le ticket attend sous la page du passeport : quand elle se lève, rien ne défile', async ({ page }) => {
  // La page relue après la visite répond tout de suite : le ticket est donc là avant la fin de la scène.
  const url = `${FICHE}?visite=confirmed&ticket=1-2`, body = await (await page.request.get(url, { headers: { cookie: `__Secure-better-auth.session_token=${cookie}` } })).text();
  await page.route((u) => u.searchParams.has('ticket'), (r) => r.fulfill({ body, contentType: 'text/html' }));
  await tamponne(page);
  await expect(ticket(page)).toHaveAttribute('data-dessous', '');
  const y = await page.evaluate(() => new Promise<number>((ok) => { const v = () => { const g = document.querySelector<HTMLElement>('.grand-tampon'); if (!g || 'leve' in g.dataset) ok(scrollY); else requestAnimationFrame(v); }; v(); }));
  await expect(scene(page)).toHaveCount(0);
  await expect(ticket(page)).toBeInViewport();
  expect(await page.evaluate(() => scrollY)).toBe(y);
});

test('un toucher ou Échap passe tout de suite, sans perdre la vibration ni le ticket', async ({ page }) => {
  await tamponne(page);
  await expect(scene(page)).toBeVisible();
  const url = page.url();
  await page.keyboard.press('Escape');
  await expect(scene(page)).toHaveCount(0, { timeout: 900 });
  expect(await coups(page)).toBe(1);
  expect(page.url()).toBe(url);
  await expect(ticket(page)).toHaveCount(1, { timeout: 60_000 });
});

test('mouvement réduit : la page tamponnée, posée, sans tampon qui bouge', async ({ page }) => {
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await tamponne(page);
  await expect(scene(page).locator('[data-gt="nom"]').first()).toBeVisible();
  await expect(scene(page).locator('[data-gt="tampon"]')).toBeHidden();
  expect(await scene(page).evaluate((el) => el.getAnimations({ subtree: true }).length)).toBe(0);
  await expect(scene(page)).toHaveCount(0);
  await expect(ticket(page)).toHaveCount(1, { timeout: 60_000 });
});

test('une visite notée, pas confirmée, ne reçoit pas de tampon', async ({ page }) => {
  await tamponne(page, false);
  await expect(ticket(page)).toHaveCount(1, { timeout: 60_000 });
  await expect(scene(page)).toHaveCount(0);
  expect(await coups(page)).toBe(0);
});

test('les stickers attendent que le papier soit reparti', async ({ page }) => {
  await page.addInitScript(() => {
    const w = window as unknown as { ensemble: boolean }; w.ensemble = false;
    const voir = () => { if (document.querySelector('.grand-tampon') && document.querySelector('dialog[open]')) w.ensemble = true; requestAnimationFrame(voir); };
    requestAnimationFrame(voir);
  });
  await tamponne(page, true, ['first-sip']);
  await expect(scene(page)).toBeVisible();
  await expect(page.locator('dialog[open]')).toBeVisible({ timeout: 8000 });
  await expect(scene(page)).toHaveCount(0);
  expect(await page.evaluate(() => (window as unknown as { ensemble: boolean }).ensemble)).toBe(false);
});

test('arrivée avec la page : une fois, pas au rechargement ; téléphone tourné : il s’efface', async ({ page }) => {
  const u = `${FICHE}?visite=confirmed&ticket=5000-5000`;
  await page.goto(u, { waitUntil: 'commit' });
  await expect(scene(page)).toBeVisible();
  await page.setViewportSize({ width: 844, height: 390 });
  await expect(scene(page)).toHaveCount(0, { timeout: 900 });
  await page.reload();
  await expect(ticket(page)).toHaveCount(1);
  await page.waitForTimeout(400);
  await expect(scene(page)).toHaveCount(0);
});
