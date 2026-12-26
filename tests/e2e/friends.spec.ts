import { test, expect, type Browser, type Page } from '@playwright/test';
import { execFileSync } from 'node:child_process';

// Amis, parcours complet à deux comptes : sessions locales dans PASSPORT_COOKIE (A) et REVEAL_COOKIE (B), deux comptes différents.
// L'état de départ est posé dans la D1 locale (wrangler --local) et remis comme avant à la fin. Jamais la prod.
const A = process.env.PASSPORT_COOKIE, B = process.env.REVEAL_COOKIE;
const sql = <T = Record<string, unknown>>(command: string) =>
  JSON.parse(execFileSync('npx', ['wrangler', 'd1', 'execute', 'DB', '--local', '--json', '--command', command], { stdio: 'pipe' }).toString()).flatMap((r: { results: T[] }) => r.results) as T[];
const SEES = /Une fois amis, chacun voit les cafés où l’autre a un tampon/;
const UNKNOWN = 'e2e-ami-inconnu';

test('sans session : « Mes amis » renvoie à la connexion, la route aussi', async ({ page, request }) => {
  await page.goto('/fr/profil/amis/');
  await expect(page).toHaveURL(/\/fr\/connexion\/\?next=%2Ffr%2Fprofil%2Famis%2F/);
  // La route : 401 pour un appel de script ; un formulaire HTML est renvoyé à la connexion, avec retour sur la page d'où il vient.
  const origin = new URL(page.url()).origin, form = { action: 'request', handle: 'lea' };
  expect((await request.post('/api/friends/', { form, maxRedirects: 0, headers: { origin } })).status()).toBe(401);
  const res = await request.post('/api/friends/', { form, maxRedirects: 0, headers: { origin, accept: 'text/html', referer: `${origin}/fr/profil/amis/` } });
  expect([res.status(), res.headers().location]).toEqual([303, '/fr/connexion/?next=%2Ffr%2Fprofil%2Famis%2F']);
});

test.describe('à deux comptes', () => {
  test.skip(!A || !B || A === B, 'PASSPORT_COOKIE et REVEAL_COOKIE (deux comptes) absents : pas de session locale');
  test.describe.configure({ mode: 'serial' });

  type Member = { id: string; handle: string | null; pub: number; hide: number };
  let a: Member, b: Member, cafe: { id: string; slug: string; name: string };
  const who = (cookie: string) => sql<Member>(`SELECT u.id, u.handle, u.profile_public AS pub, u.friends_hide_visits AS hide FROM session s JOIN "user" u ON u.id = s.user_id
    WHERE s.token = '${decodeURIComponent(cookie).split('.')[0].replace(/[^\w-]/g, '')}'`)[0];
  const clean = () => sql(`DELETE FROM friendships WHERE (from_id = '${a.id}' AND to_id = '${b.id}') OR (from_id = '${b.id}' AND to_id = '${a.id}') OR (from_id = '${a.id}' AND to_handle = '${UNKNOWN}');
    DELETE FROM user_blocks WHERE (blocker_id = '${a.id}' AND blocked_id = '${b.id}') OR (blocker_id = '${b.id}' AND blocked_id = '${a.id}');
    DELETE FROM visits WHERE id LIKE 'e2e-ami-%'`);
  const stamp = (id: string, userId: string, at = Date.now()) => sql(`INSERT INTO visits (id, user_id, cafe_id, visited_on, confirmation, created_at, confirmed_at)
    VALUES ('${id}', '${userId}', '${cafe.id}', '${new Date(at).toLocaleDateString('en-CA', { timeZone: 'Europe/Brussels' })}', 'confirmed', ${at}, ${at})`);
  const as = async (browser: Browser, cookie: string, baseURL: string) => {
    const ctx = await browser.newContext();
    await ctx.addCookies([{ name: '__Secure-better-auth.session_token', value: cookie, domain: new URL(baseURL).hostname, path: '/', secure: true, httpOnly: true, sameSite: 'Lax' }]);
    return ctx.newPage();
  };
  const fiche = () => `/fr/belgique/liege/${cafe.slug}/`;
  const tall = async (page: Page, name: string | RegExp) => expect((await page.getByRole('button', { name }).first().boundingBox())!.height, String(name)).toBeGreaterThanOrEqual(44);

  test.beforeAll(() => {
    [a, b] = [who(A!), who(B!)];
    // Un café de Liège où personne n'a de visite : « premier de tes amis » y est vrai quels que soient les autres amis du compte.
    [cafe] = sql<typeof cafe>(`SELECT c.id, c.slug, c.name FROM cafes c JOIN cities ci ON ci.id = c.city_id WHERE ci.slug = 'liege' AND c.status = 'published' AND c.id NOT IN (SELECT cafe_id FROM visits) ORDER BY c.slug LIMIT 1`);
    clean();
    sql(`UPDATE "user" SET handle = COALESCE(handle, 'e2e-ami-a'), friends_hide_visits = 0 WHERE id = '${a.id}';
      UPDATE "user" SET handle = COALESCE(handle, 'e2e-ami-b'), profile_public = 1, friends_hide_visits = 0 WHERE id = '${b.id}'`);
    a.handle ??= 'e2e-ami-a';
    b.handle ??= 'e2e-ami-b';
  });
  test.afterAll(() => {
    if (!a || !b) return;
    clean();
    sql(`UPDATE "user" SET handle = NULLIF(handle, 'e2e-ami-a'), friends_hide_visits = ${a.hide} WHERE id = '${a.id}';
      UPDATE "user" SET handle = NULLIF(handle, 'e2e-ami-b'), profile_public = ${b.pub}, friends_hide_visits = ${b.hide} WHERE id = '${b.id}'`);
  });

  test('demande depuis la page membre : la phrase d’abord, puis « en attente » dans Mes amis', async ({ browser, baseURL }) => {
    const page = await as(browser, A!, baseURL!);
    const res = await page.goto(`/fr/membres/${b.handle}/`);
    expect(res!.headers()['cache-control']).toBe('private, no-store');
    await expect(page.locator('[data-friend-ask]')).toHaveAttribute('data-friend-ask', 'none');
    await expect(page.locator('[data-friend-ask]').getByText(SEES)).toBeVisible();
    await tall(page, 'Demander en ami');
    await page.getByRole('button', { name: 'Demander en ami' }).click();
    await expect(page).toHaveURL(/\/fr\/profil\/amis\/$/); // le code de retour quitte l'URL
    await expect(page.locator('[data-friend-msg]')).toContainText(`Demande envoyée à ${b.handle}.`);
    await expect(page.locator('[data-outgoing] [data-row]', { hasText: b.handle! })).toContainText('En attente');
    await expect(page.locator('meta[name=robots]')).toHaveAttribute('content', /noindex/);
    // Tant que l'autre n'a pas accepté : rien de lui, nulle part.
    await expect(page.locator('[data-friends] [data-row]', { hasText: b.handle! })).toHaveCount(0);
    await page.goto(`/fr/membres/${b.handle}/`);
    await expect(page.locator('[data-friend-ask]')).toHaveAttribute('data-friend-ask', 'out');
    await page.context().close();
  });

  test('l’autre : signal discret sur Moi et le passeport, phrase avant d’accepter, puis amis', async ({ browser, baseURL }) => {
    const page = await as(browser, B!, baseURL!);
    await page.goto('/fr/profil/');
    await expect(page.getByRole('link', { name: /^Club\s*\d+ en attente$/ })).toBeVisible(); // le signal se voit dès l'ouverture
    for (const path of ['/fr/profil/?onglet=club', '/fr/passport/']) {
      await page.goto(path);
      await expect(page.locator('[data-friends-link]')).toContainText(/demandes? en attente/);
      await expect(page.locator('[data-friends-link]')).toHaveAttribute('href', '/fr/profil/amis/');
    }
    const res = await page.goto('/fr/profil/amis/');
    expect(res!.headers()['cache-control']).toBe('private, no-store');
    const ask = page.locator('[data-incoming]');
    await expect(ask.getByText(SEES)).toBeVisible();
    const row = ask.locator('[data-row]', { hasText: a.handle! });
    for (const name of [/^Accepter/, /^Refuser/, /^Bloquer/]) expect((await row.getByRole('button', { name }).boundingBox())!.height).toBeGreaterThanOrEqual(44);
    for (const w of [320, 375, 390]) {
      await page.setViewportSize({ width: w, height: 800 });
      expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth), `@${w}`).toBeLessThanOrEqual(0);
    }
    await row.getByRole('button', { name: /^Accepter/ }).click();
    await expect(page.locator('[data-friend-msg]')).toContainText(`${a.handle} et toi êtes amis.`);
    await expect(page.locator('[data-friends] [data-row]', { hasText: a.handle! })).toBeVisible();
    await expect(page.locator('[data-incoming]')).toHaveCount(0);
    await page.goto('/fr/profil/?onglet=club');
    await expect(page.locator('[data-friends-link]')).not.toContainText('en attente');
    await page.goto('/fr/passport/');
    await expect(page.locator('[data-friends-link]')).toHaveCount(0); // plus de demande : plus de signal
    await page.context().close();
  });

  test('fiche café : « … a un tampon ici » pour l’ami seulement, sans date ; la fiche d’un invité ne change pas', async ({ browser, baseURL, page: guest }) => {
    test.skip(!cafe, 'aucun café sans visite dans la base locale');
    stamp('e2e-ami-b1', b.id);
    const page = await as(browser, A!, baseURL!);
    await page.goto(fiche());
    const line = page.locator('[data-friends-here]');
    expect((await line.innerText()).trim()).toBe(`${b.handle} a un tampon ici. Mes amis`); // rien d'autre : ni date, ni heure
    const anon = await guest.goto(fiche());
    expect(anon!.headers()['cache-control']).toBe('public, s-maxage=300');
    expect(await guest.content()).not.toMatch(/data-friends-here|a un tampon ici/);

    // Mes amis : le café et la semaine, jamais le jour.
    await page.goto('/fr/profil/amis/');
    const friend = page.locator('[data-friends] [data-row]', { hasText: b.handle! });
    await expect(friend.getByRole('link', { name: cafe.name })).toHaveAttribute('href', fiche());
    await expect(friend).toContainText('cette semaine');
    await expect(page.locator('[data-board]')).toContainText(b.handle!);
    await expect(page.locator('[data-board] li', { hasText: b.handle! })).toHaveText(/^\s*Rang \d+\s*\S+\s*\d+ cafés?\s*$/); // rang, pseudo, cafés : pas de woffees
    // L'export, depuis le lien des paramètres : l'ami par son pseudo, rien d'autre de lui.
    await page.goto('/fr/profil/parametres/');
    const data = await (await page.request.get((await page.getByRole('link', { name: /Exporter mes données/ }).getAttribute('href'))!)).json();
    expect(data.friends).toContainEqual({ handle: b.handle, since: expect.any(String) });
    expect(JSON.stringify(data.friends)).not.toContain(b.id);
    await page.context().close();
  });

  test('« Cacher mes passages à mes amis » dans Paramètres : plus rien chez l’ami, l’amitié reste', async ({ browser, baseURL }) => {
    test.skip(!cafe, 'aucun café sans visite dans la base locale');
    const mine = await as(browser, B!, baseURL!);
    await mine.goto('/fr/profil/parametres/#amis');
    const hide = mine.getByRole('switch', { name: /Cacher mes passages à mes amis/ });
    await expect(hide).not.toBeChecked();
    await hide.check({ force: true }); // la case est sous sa piste dessinée
    await mine.getByRole('button', { name: 'Enregistrer la confidentialité' }).click();
    await expect(mine.getByRole('switch', { name: /Cacher mes passages à mes amis/ })).toBeChecked();
    await mine.goto('/fr/profil/amis/'); // réciproque : son ami reste, sans tampon ni classement
    await expect(mine.locator('[data-friends] [data-row]').first()).toBeVisible();
    await expect(mine.locator('[data-board]')).toHaveCount(0);
    await expect(mine.getByText('Tes passages sont cachés')).toBeVisible();
    const page = await as(browser, A!, baseURL!);
    await page.goto(fiche());
    await expect(page.locator('[data-friends-here]')).toHaveCount(0);
    await page.goto('/fr/profil/amis/');
    const friend = page.locator('[data-friends] [data-row]', { hasText: b.handle! });
    await expect(friend).toBeVisible();
    await expect(friend).not.toContainText(cafe.name);
    await expect(page.locator('[data-board]')).not.toContainText(b.handle!);
    sql(`UPDATE "user" SET friends_hide_visits = 0 WHERE id = '${b.id}'`);
    await mine.context().close();
    await page.context().close();
  });

  test('ticket de tampon : « Tu es le premier de tes amis à tamponner ici », sans points', async ({ browser, baseURL }) => {
    test.skip(!cafe, 'aucun café sans visite dans la base locale');
    sql(`DELETE FROM visits WHERE id = 'e2e-ami-b1'`);
    const at = Date.now();
    stamp('e2e-ami-a1', a.id, at);
    const page = await as(browser, A!, baseURL!);
    await page.goto(`${fiche()}?visite=confirmed&ticket=${at - 1000}-${at + 1000}-e2e-ami-a1#ticket`);
    const note = page.locator('[data-ticket] .tk-notes li', { hasText: 'Tu es le premier de tes amis à tamponner ici.' });
    await expect(note).toBeVisible();
    await expect(note).not.toContainText('+');
    // L'ami qui tamponne ensuite au même endroit n'a pas la phrase.
    stamp('e2e-ami-b2', b.id, at + 5000);
    const other = await as(browser, B!, baseURL!);
    await other.goto(`${fiche()}?visite=confirmed&ticket=${at + 4000}-${at + 6000}-e2e-ami-b2#ticket`);
    await expect(other.locator('[data-ticket]')).toBeVisible();
    await expect(other.locator('[data-ticket]')).not.toContainText('premier de tes amis');
    await other.context().close();
    await page.context().close();
  });

  test('pseudo exact dans « Mes amis » : même réponse pour un pseudo inconnu ; annuler, puis retirer un ami', async ({ browser, baseURL }) => {
    const page = await as(browser, A!, baseURL!);
    await page.goto('/fr/profil/amis/');
    await expect(page.getByText(SEES).first()).toBeVisible();
    await page.getByLabel('Son pseudo exact').fill(UNKNOWN);
    await page.getByLabel('Son pseudo exact').press('Enter'); // au clavier
    await expect(page.locator('[data-friend-msg]')).toContainText(`Demande envoyée à ${UNKNOWN}. Si ce pseudo existe`);
    const sent = page.locator('[data-outgoing] [data-row]', { hasText: UNKNOWN });
    await expect(sent).toHaveAttribute('data-fresh', '');
    await tall(page, /^Annuler/);
    await sent.getByRole('button', { name: /^Annuler/ }).click();
    await expect(page.locator('[data-friend-msg]')).toContainText('Demande annulée.');
    await expect(page.locator('[data-outgoing]')).toHaveCount(0);

    const friend = page.locator('[data-friends] [data-row]', { hasText: b.handle! });
    await friend.getByRole('button', { name: /^Retirer/ }).click();
    await expect(page.locator('[data-friend-msg]')).toContainText('Retiré de tes amis.');
    await expect(page.locator('[data-friends] [data-row]', { hasText: b.handle! })).toHaveCount(0);
    const other = await as(browser, B!, baseURL!);
    await other.goto('/fr/profil/amis/');
    await expect(other.locator('[data-row]', { hasText: a.handle! })).toHaveCount(0); // retiré des deux côtés, sans message
    await expect(other.locator('[data-friend-msg]')).toHaveCount(0);
    await other.context().close();
    await page.context().close();
  });
});
