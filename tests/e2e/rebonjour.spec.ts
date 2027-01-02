import { test, expect, type Page } from '@playwright/test';
import { execFileSync } from 'node:child_process';
import { backCopy, backState, REBONJOUR_FAIL } from '../../src/lib/rebonjour';

// « Rebonjour ! » (issue 177) : sur un café déjà tamponné aujourd'hui, « Tamponné » rouvre une feuille qui dit quand repasser,
// puis propose de tamponner à nouveau ; le retour confirmé révèle le sticker.
// L'API des visites est simulée pour les gestes : rien n'est écrit. La règle du serveur (2 h, confirmé sur place, une seule fois)
// est prouvée par tests/integration/badges-v3.test.ts. Seul le dernier test pose une visite dans la D1 locale, et l'enlève.
const cookie = process.env.PASSPORT_COOKIE;
test.skip(!cookie, 'PASSPORT_COOKIE absent : pas de session locale');

const FICHE = '/fr/belgique/liege/8grams-store/';
const MIN = 60_000;
const today = () => new Date().toLocaleDateString('en-CA', { timeZone: 'Europe/Brussels' });
/** Minutes écoulées depuis minuit à Bruxelles : juste après minuit, un tampon « d'il y a 10 minutes » ou « d'il y a 3 h » est de la veille. */
const sinceMidnight = () => { const [h, m] = new Intl.DateTimeFormat('en-GB', { timeZone: 'Europe/Brussels', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' }).format(new Date()).split(':').map(Number); return h * 60 + m; };
const sheet = (page: Page) => page.locator('[data-rb]:popover-open');
const pill = (page: Page) => page.locator('.trio .stamped');
const result = (confirmedAt: number, newBadges: string[] = [], back = newBadges.length > 0) => ({
  visit: { id: 'e2e-x', visitedOn: today(), confirmedAt }, back, newBadges, woffees: newBadges.length * 50, confirmed: true, secrets: 0, ticket: { status: 'confirmed', from: 1, to: 2 },
});

// WebKit n'envoie pas un cookie « Secure » en http (ecrans.spec.ts) : la session y est posée sur chaque requête vers nos pages et notre API.
test.beforeEach(async ({ page, context, baseURL, browserName }) => {
  if (browserName !== 'webkit') return context.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie!, domain: new URL(baseURL!).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
  await page.route((u) => u.origin === new URL(baseURL!).origin && /^\/(fr|api)\//.test(u.pathname), async (r) =>
    r.fulfill({ response: await r.fetch({ headers: { ...r.request().headers(), cookie: `__Secure-better-auth.session_token=${cookie}` } }) }));
});
test.afterEach(({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }));

/** Réponses simulées de l'API des visites, dans l'ordre des envois. Renvoie les corps reçus. */
async function api(page: Page, ...answers: object[]) {
  const posts: string[] = [];
  await page.route('**/api/visits/', (r) => {
    if (r.request().method() !== 'POST') return r.fallback();
    posts.push(r.request().postData() ?? '');
    return r.fulfill({ json: answers[Math.min(posts.length, answers.length) - 1] });
  });
  return posts;
}

/** La position lue par la page : au comptoir, loin (delta en degrés), ou refusée. Simulée dans la page : les permissions de Playwright n'existent pas dans WebKit. */
const position = (page: Page, delta: number | null = 0) => page.evaluate((d) => {
  const el = document.querySelector<HTMLElement>('[data-cafe-actions]')!;
  navigator.geolocation.getCurrentPosition = (ok, ko) => (d === null
    ? ko?.({ code: 1, message: '', PERMISSION_DENIED: 1, POSITION_UNAVAILABLE: 2, TIMEOUT: 3 })
    : ok({ coords: { latitude: Number(el.dataset.lat) + d, longitude: Number(el.dataset.lon), accuracy: 10 } } as GeolocationPosition));
}, delta);

/** Arrive sur la fiche et pose le premier tampon du jour, confirmé il y a `ago` minutes (réponse simulée). */
async function stamped(page: Page, ago: number, ...next: object[]) {
  const first = Date.now() - ago * MIN;
  const posts = await api(page, result(first), ...next);
  await page.goto(FICHE);
  await position(page);
  await page.locator('.trio .visit-btn.go').click();
  await page.locator('[popover].sheet:popover-open').getByRole('button', { name: /Confirmer sur place/ }).click();
  await expect(page.locator('.cafe-actions [data-ticket]')).toHaveCount(1, { timeout: 60_000 });
  await expect(page.locator('[data-moment]')).toHaveCount(0);
  await expect(pill(page)).toBeVisible();
  return { first, posts };
}

for (const [width, height] of [[390, 844], [320, 568]] as const) {
  test.skip(() => sinceMidnight() < 15, 'juste après minuit, le tampon simulé est de la veille');
  test(`${width} px · trop tôt : « Tamponné » rouvre une feuille qui dit quand repasser, sans rien envoyer`, async ({ page }) => {
    await page.setViewportSize({ width, height });
    const { first, posts } = await stamped(page, 10);
    const copy = backCopy(backState(first, false), first); // « à partir de 11 h 10 », ou « demain » après 22 h
    expect(copy.go).toBeUndefined();
    // La pastille de la rangée et celle de la barre du bas ouvrent la même feuille.
    expect(await page.locator('.bar .stamped').getAttribute('popovertarget')).toBe(await pill(page).getAttribute('popovertarget'));
    await pill(page).click();
    const dlg = page.getByRole('dialog', { name: copy.title });
    await expect(dlg).toBeVisible();
    await expect(dlg.locator('[data-rb-text]')).toHaveText(copy.text);
    await expect(dlg.getByRole('button', { name: 'Tamponner à nouveau' })).toBeHidden();
    await expect(dlg.getByRole('link', { name: 'Voir mon journal' })).toBeHidden();
    await page.waitForTimeout(400); // feuille posée
    const vw = page.viewportSize()!, box = (await dlg.boundingBox())!;
    expect(box.y).toBeGreaterThanOrEqual(0);
    expect(box.y + box.height).toBeLessThanOrEqual(vw.height + 1);
    expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
    const close = dlg.getByRole('button', { name: 'Fermer' });
    expect((await close.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await close.click();
    await expect(sheet(page)).toHaveCount(0);
    expect(posts).toHaveLength(1); // le premier tampon seulement
  });
}

test.describe('deux heures après le premier tampon', () => {
  test.skip(() => sinceMidnight() < 185, 'avant 3 h du matin, un tampon vieux de 3 h est de la veille');

  test('« Tamponner à nouveau » lit la position, le sticker se révèle, puis la feuille dit qu’il est acquis', async ({ page }) => {
    const first = Date.now() - 180 * MIN;
    const { posts } = await stamped(page, 180, result(first, ['rebonjour']));
    await pill(page).click();
    const dlg = page.getByRole('dialog', { name: backCopy('ready', 0).title });
    await expect(dlg).toBeVisible();
    const go = dlg.getByRole('button', { name: 'Tamponner à nouveau' });
    expect((await go.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await go.click();
    const reveal = page.locator('dialog[data-sticker-reveal]');
    await expect(reveal).toBeVisible({ timeout: 15_000 });
    await expect(reveal.getByRole('heading')).toHaveText('Rebonjour !');
    await expect(reveal.locator('[data-rv-art] img')).toHaveAttribute('src', /49-rebonjour\.svg/);
    await page.getByRole('button', { name: 'Continuer' }).click();
    await expect(reveal).toBeHidden();
    expect(posts).toHaveLength(2);
    expect(posts[1]).toMatch(/name="mode"\r\n\r\nonsite/);
    expect(posts[1]).toMatch(/name="lat"\r\n\r\n\d/);
    await expect(sheet(page)).toHaveCount(0);
    // Sticker acquis : plus de bouton, plus de demande de position.
    await pill(page).click();
    const held = page.getByRole('dialog', { name: backCopy('held', 0).title });
    await expect(held.locator('[data-rb-text]')).toHaveText(backCopy('held', 0).text);
    await expect(held.getByRole('link', { name: 'Voir mon journal' })).toBeVisible();
    await expect(held.getByRole('button', { name: /Tamponner à nouveau|Réessayer/ })).toBeHidden();
  });

  test('retour pas confirmé par le serveur : le message le dit, « Réessayer », ni cachet ni ticket de plus', async ({ page }) => {
    const first = Date.now() - 180 * MIN;
    const { posts } = await stamped(page, 180, result(first));
    await pill(page).click();
    await position(page, 1); // à une centaine de kilomètres
    await sheet(page).getByRole('button', { name: 'Tamponner à nouveau' }).click();
    await expect(sheet(page).locator('[data-status]')).toHaveText(REBONJOUR_FAIL);
    await expect(sheet(page).getByRole('button', { name: 'Réessayer' })).toBeEnabled();
    expect(posts).toHaveLength(2);
    await expect(page.locator('[data-moment]')).toHaveCount(0);
    await expect(page.locator('.cafe-actions [data-ticket]')).toHaveCount(1); // celui du premier tampon
    await expect(page.locator('dialog[data-sticker-reveal]')).toBeHidden();
  });

  test('réponse perdue, puis nouvel essai : le sticker était déjà gagné, la feuille le dit au lieu de proposer de réessayer', async ({ page }) => {
    const first = Date.now() - 180 * MIN;
    await stamped(page, 180, result(first, [], true)); // un retour reconnu par le serveur, sans nouveau sticker
    await pill(page).click();
    await sheet(page).getByRole('button', { name: 'Tamponner à nouveau' }).click();
    const held = page.getByRole('dialog', { name: backCopy('held', 0).title });
    await expect(held.locator('[data-rb-text]')).toHaveText(backCopy('held', 0).text);
    await expect(held.locator('[data-status]')).toBeEmpty();
    await expect(held.getByRole('button', { name: /Tamponner à nouveau|Réessayer/ })).toBeHidden();
    await expect(held.getByRole('link', { name: 'Voir mon journal' })).toBeVisible();
  });

  test('position refusée : même message, rien n’est envoyé', async ({ page }) => {
    const { posts } = await stamped(page, 180);
    await pill(page).click();
    await position(page, null);
    await sheet(page).getByRole('button', { name: 'Tamponner à nouveau' }).click();
    await expect(sheet(page).locator('[data-status]')).toHaveText(REBONJOUR_FAIL);
    await expect(sheet(page).getByRole('button', { name: 'Réessayer' })).toBeEnabled();
    expect(posts).toHaveLength(1);
  });
});

/** Base locale de test (wrangler --local), jamais la prod. Un café que ce compte n'a jamais visité, différent par projet : mobile et webkit tournent en même temps. */
const sql = <T = Record<string, unknown>>(command: string) =>
  JSON.parse(execFileSync('npx', ['wrangler', 'd1', 'execute', 'DB', '--local', '--json', '--command', command], { stdio: 'pipe' }).toString()).flatMap((r: { results: T[] }) => r.results) as T[];
const unvisited = (project: string) => {
  const [me] = sql<{ id: string }>(`SELECT user_id AS id FROM session WHERE token = '${decodeURIComponent(cookie!).split('.')[0].replace(/[^\w-]/g, '')}'`);
  const [cafe] = sql<{ id: string; path: string }>(`SELECT c.id, '/fr/' || k.slug || '/' || v.slug || '/' || c.slug || '/' AS path FROM cafes c JOIN cities v ON v.id = c.city_id JOIN countries k ON k.id = v.country_id
    WHERE c.status = 'published' AND v.status = 'published' AND c.slug <> '8grams-store' AND c.id NOT IN (SELECT cafe_id FROM visits WHERE user_id = '${me.id}') ORDER BY c.slug DESC LIMIT 1 OFFSET ${project === 'webkit' ? 1 : 0}`);
  return { me, cafe };
};

test('café jamais visité, visite notée aujourd’hui : la fiche passe à « Notée aujourd’hui » et propose de confirmer sur place', async ({ page }, info) => {
  const { cafe } = unvisited(info.project.name);
  await api(page, { ...result(0), confirmed: false, visit: { id: 'e2e-x', visitedOn: today(), confirmedAt: null }, ticket: { status: 'declared', from: 1, to: 2 } });
  await page.goto(cafe.path);
  await expect(page.locator('.trio')).toHaveAttribute('data-bar', 'new');
  await page.locator('.trio .visit-btn.go').click();
  await page.locator('[popover].sheet:popover-open').getByRole('button', { name: /Noter ma visite/ }).click();
  await expect(page.locator('.trio')).toHaveAttribute('data-bar', 'declared');
  await expect(page.locator('.trio').getByRole('button', { name: 'Confirmer sur place' })).toBeVisible();
  await expect(pill(page)).toBeHidden();
});

test('tampon du menu sur un café déjà tamponné aujourd’hui : la feuille s’ouvre d’elle-même (rendu du serveur)', async ({ page }, info) => {
  const { me, cafe } = unvisited(info.project.name);
  const id = `e2e-rebonjour-${info.project.name}`, at = Date.now();
  const clean = () => sql(`DELETE FROM visits WHERE id = '${id}'`);
  clean();
  sql(`INSERT INTO visits (id, user_id, cafe_id, visited_on, confirmation, created_at, confirmed_at) VALUES ('${id}', '${me.id}', '${cafe.id}', '${today()}', 'confirmed', ${at}, ${at})`);
  try {
    await page.goto(`${cafe.path}?tampon=1`);
    const copy = backCopy(backState(at, false), at);
    const dlg = page.getByRole('dialog', { name: copy.title });
    await expect(dlg).toBeVisible();
    await expect(dlg.locator('[data-rb-text]')).toHaveText(copy.text);
    await expect(pill(page)).toBeVisible();
    await expect(page.getByRole('dialog', { name: 'Ma visite' })).toBeHidden(); // pas la feuille du premier tampon
  } finally {
    clean();
  }
});
