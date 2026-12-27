import { execFileSync } from 'node:child_process';
import { test, expect } from '@playwright/test';

// Fiche café : retour contextuel, galerie réservée, repli sans photo, ordre mobile, une seule H1.
const BALIO = '/fr/belgique/liege/balio-cafe/';
const NO_PHOTO = '/fr/belgique/liege/mockamore/';

test('retour : « Liège » par défaut (accès direct), libellé et history.back() depuis Explorer', async ({ page }) => {
  await page.goto(BALIO);
  const back = page.locator('.dock [data-context-back]'); // mobile : le retour vit dans la barre du bas (kit V8 § 2)
  await expect(back).toHaveText('Liège');
  await expect(back).toHaveAttribute('href', '/fr/belgique/liege/');
  expect((await back.boundingBox())!.height).toBeGreaterThanOrEqual(44);
  await expect(page.getByRole('link', { name: /Tous les cafés de Liège/ })).toHaveCount(1); // seulement en bas, après « Dans le même esprit »
  await expect(page.locator('section[aria-labelledby="spirit"] li .away').first()).toHaveText(/^En commun\s: /); // la raison du rapprochement est dite, dans la carte

  await page.goto('/fr/explore/');
  await page.locator(`a[href$="${BALIO}"]`).first().click();
  await expect(page).toHaveURL(BALIO);
  await expect(back).toHaveText('Explorer');
  await back.click();
  await expect(page).toHaveURL(/\/fr\/explore\/$/);
});

test('retour : référent externe → page ville, jamais history.back()', async ({ page }) => {
  await page.goto(BALIO, { referer: 'https://www.google.com/' });
  await expect(page.locator('.dock [data-context-back]')).toHaveText('Liège');
  await page.locator('.dock [data-context-back]').click();
  await expect(page).toHaveURL(/\/fr\/belgique\/liege\/$/);
});

test('ordre mobile : galerie, H1 unique, disponibilité, deux actions, adresse, attributs, horaires, infos pratiques ; état et actions sans défiler', async ({ page }) => {
  await page.goto(BALIO);
  await expect(page.locator('h1')).toHaveCount(1);
  // 390 × 844 : la ligne de disponibilité et les deux actions sont à l'écran à l'arrivée, au-dessus de la barre.
  const dock = (await page.locator('.dock .tabbar').boundingBox())!;
  for (const s of ['[data-open-row]', '.trio .act >> nth=0', '.trio .act:visible >> nth=1']) { const b = (await page.locator(s).first().boundingBox())!; expect(b.y + b.height, s).toBeLessThanOrEqual(dock.y); }
  expect((await page.locator('[data-open-row]').boundingBox())!.height).toBeGreaterThanOrEqual(44);
  const ys = await Promise.all(['.gallery', 'h1', '[data-open-row]', '.trio', '.addr-row', '.tags', '.rows', '#infos'].map(
    async (s) => (await page.locator(s).first().boundingBox())!.y));
  expect([...ys].sort((a, b) => a - b)).toEqual(ys);
  // Galerie : place réservée, image principale prioritaire, aucune annotation sur le nom.
  const img = page.locator('.gallery img').first();
  await expect(img).toHaveAttribute('loading', 'eager');
  await expect(img).toHaveAttribute('fetchpriority', 'high');
  await expect(page.locator('.head .annotation, .head .hand')).toHaveCount(0);
});

test('photo en erreur : place gardée et mention « pour le moment »', async ({ page }) => {
  await page.route(/\/media\//, (r) => r.abort());
  await page.goto(BALIO);
  const fig = page.locator('[data-photo]').first();
  await expect(fig).toHaveClass(/is-broken/);
  expect((await fig.boundingBox())!.height).toBeGreaterThan(200);
});

test('sans photo : petite illustration (≤ 160 px), « Photo non disponible », une seule H1', async ({ page }) => {
  await page.goto(NO_PHOTO);
  const fig = page.locator('.no-photo');
  await expect(fig).toContainText('Photo non disponible');
  const h = (await fig.locator('img').boundingBox())!.height;
  expect(h).toBeGreaterThanOrEqual(100);
  expect(h).toBeLessThanOrEqual(160);
  await expect(page.locator('h1')).toHaveCount(1);
  await expect(page.locator('h1')).toHaveText(/Mockamore/i);
});

test('320 px : aucun débordement horizontal', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 640 });
  for (const url of [BALIO, NO_PHOTO]) {
    await page.goto(url);
    expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(320);
  }
});

test('carte des prix à 320 px : aucun débordement, compteur sur une ligne, chevron entier ; interligne des titres qui laisse passer les accents', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 700 });
  await page.goto('/fr/belgique/liege/get-your-mug-carmes/?vue=prix'); // l'onglet « Les prix » (issue 207)
  await page.evaluate(() => document.fonts.ready);
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(320);
  const rows = await page.locator('.menu summary').evaluateAll((els) => els.map((s) => {
    const box = s.getBoundingClientRect(), n = s.querySelector('.s-n')!.getBoundingClientRect(), chev = s.querySelector('svg')!.getBoundingClientRect();
    return { count: Math.round(n.height), chevron: Math.round(chev.width), inside: n.right <= box.right && chev.right <= box.right };
  }));
  expect(rows.length).toBeGreaterThan(3);
  for (const r of rows) { expect(r.count).toBeLessThan(24); expect(r.chevron).toBe(20); expect(r.inside).toBe(true); }
  // Bowlby One : sous 1.1, l'accent d'une deuxième ligne touche la première.
  for (const sel of ['h1', '.menu .s-name']) {
    expect(await page.locator(sel).first().evaluate((el) => parseFloat(getComputedStyle(el).lineHeight) / parseFloat(getComputedStyle(el).fontSize))).toBeGreaterThanOrEqual(1.1);
  }
});

test('menu relevé sans aucun prix : « Au menu », jamais « Les prix »', async ({ page }) => {
  // L'onglet porte le même nom que le titre de sa vue ; les prix restent dans le HTML de la fiche canonique, vue fermée.
  await page.goto('/fr/belgique/liege/grand-maison/');
  await expect(page.locator('.seg').getByRole('link', { name: 'Au menu' })).toHaveAttribute('href', '/fr/belgique/liege/grand-maison/?vue=prix#vues');
  await expect(page.locator('.seg').getByRole('link', { name: 'Les prix' })).toHaveCount(0);
  await expect(page.locator('.menu')).toBeHidden();
  await page.locator('.seg').getByRole('link', { name: 'Au menu' }).click();
  await expect(page.locator('.menu h2')).toBeVisible();
  await expect(page.locator('.menu h2')).toHaveText('Au menu');
  await expect(page.locator('.menu .price')).toHaveCount(0);
  await expect(page.locator('.seg a[aria-current="page"]')).toHaveText('Au menu');
  await page.goBack();
  await expect(page.locator('.seg a[aria-current="page"]')).toHaveText('Infos');
  await page.goto('/fr/belgique/liege/get-your-mug-carmes/?vue=prix');
  await expect(page.locator('.menu h2')).toBeVisible();
  await expect(page.locator('.menu h2')).toHaveText('Les prix');
  await expect(page.locator('link[rel="canonical"]')).toHaveAttribute('href', /\/get-your-mug-carmes\/$/);
  expect(await (await page.request.get('/fr/belgique/liege/get-your-mug-carmes/')).text()).toMatch(/class="[^"]*price/);
  // Ancienne ancre de la carte des prix : elle rouvre sa vue, sans le paramètre.
  await page.goto('/fr/belgique/liege/get-your-mug-carmes/#carte');
  await expect(page.locator('.menu h2')).toBeVisible();
});

test('onglets : une vue inconnue retombe sur Infos, et « Horaires » mène au tableau des horaires depuis une autre vue', async ({ page }) => {
  await page.goto('/fr/belgique/liege/get-your-mug-carmes/?vue=nimporte');
  await expect(page.locator('.seg a[aria-current="page"]')).toHaveText('Infos');
  await expect(page.locator('[data-vue="infos"]')).toBeVisible();
  await page.goto('/fr/belgique/liege/get-your-mug-carmes/?vue=prix');
  await page.locator('[data-open-row]:visible').first().click();
  await expect(page).toHaveURL(/\/get-your-mug-carmes\/#horaires$/);
  await expect(page.locator('#horaires')).toHaveCount(1);
  await expect(page.locator('#horaires dt')).toHaveText('Horaires');
  await expect(page.locator('#horaires')).toBeInViewport();
});

test('carte des prix : les rubriques restent sous le titre de section, leurs heures passent en petit et ne se coupent pas', async ({ page }) => {
  await page.goto('/fr/belgique/liege/the-cap-liege/?vue=prix');
  const size = (sel: string) => page.locator(sel).first().evaluate((e) => parseFloat(getComputedStyle(e).fontSize));
  const [title, name, detail] = [await size('.menu h2'), await size('.menu .s-name'), await size('.menu .s-name small')];
  expect(title).toBeGreaterThan(name);
  expect(name).toBeGreaterThan(detail);
  await expect(page.locator('.menu .s-name').first()).toHaveText('Le matin8\u00a0h\u00a030 à 11\u00a0h\u00a030');
});

// Exception du jour (issue 141) : dite avant « Y aller ». Le calcul est prouvé dans tests/unit/open-day.test.ts ; ici, ce que la fiche livre.
const DARIUS = '/fr/belgique/liege/darius-cafe/'; // ouvert sept jours sur sept, absent des autres tests

test('férié sans annonce : « Horaires à confirmer » avant « Y aller », rien un jour normal ni le lendemain', async ({ page }) => {
  await page.clock.setFixedTime(new Date('2026-12-25T10:00:00Z'));
  await page.goto(DARIUS);
  const note = page.locator('[data-today]'), go = page.locator('[data-side] .trio .act').first();
  await expect(note.locator('strong')).toHaveText('Horaires à confirmer aujourd’hui');
  await expect(note.locator('[data-today-detail]')).toHaveText('vendredi 25 décembre');
  await expect(note.locator('a')).toBeHidden(); // pas d'annonce, pas de lien
  expect((await note.boundingBox())!.y).toBeLessThan((await go.boundingBox())!.y); // à l'écran
  expect(await note.evaluate((n, g) => !!(n.compareDocumentPosition(g!) & Node.DOCUMENT_POSITION_FOLLOWING), await go.elementHandle())).toBe(true); // et à la lecture
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);
  // Minuit passe sur une fiche restée ouverte : le lendemain est un jour comme les autres.
  await page.clock.setFixedTime(new Date('2026-12-26T10:00:00Z'));
  await page.evaluate(() => document.dispatchEvent(new Event('visibilitychange')));
  await expect(note).toBeHidden();
  await page.clock.setFixedTime(new Date('2026-12-22T10:00:00Z'));
  await page.reload();
  await expect(note).toBeHidden();
});

test.describe('jour annoncé par le café', () => {
  // Les deux tests partagent les lignes « e2e-fiche- » : sur deux workers, le ménage de l'un effacerait celles de l'autre.
  test.describe.configure({ mode: 'default' });
  // D'autres fichiers écrivent dans la même base locale en même temps : une base occupée se retente.
  const d1 = (sql: string, left = 5): void => { try { execFileSync('npx', ['wrangler', 'd1', 'execute', 'DB', '--local', '--command', sql], { stdio: 'pipe' }); } catch (e) { if (!left) throw e; d1(sql, left - 1); } };
  const day = new Intl.DateTimeFormat('en-CA', { timeZone: 'Europe/Brussels' }).format(new Date()), source = 'https://www.instagram.com/p/annonce-fiche/';
  // Deux créneaux plutôt qu'une fermeture : le café reste « ouvert aujourd'hui » pour les tests qui tournent en même temps.
  test.beforeAll(() => d1(`DELETE FROM opening_exceptions WHERE id LIKE 'e2e-fiche-%'; ${[['a', '07:00', '08:00'], ['b', '21:00', '22:00']].map(([k, o, c]) => `INSERT INTO opening_exceptions (id, cafe_id, date, closed, opens, closes, source, status) SELECT 'e2e-fiche-${k}', id, '${day}', 0, '${o}', '${c}', '${source}', 'approved' FROM cafes WHERE slug='joie-social-club'`).join('; ')}`));
  test.afterAll(() => d1("DELETE FROM opening_exceptions WHERE id LIKE 'e2e-fiche-%'"));

  test('trois jours fermés d’affilée, même annonce : une seule ligne « du … au … »', async ({ page }) => {
    // Dans trois semaines : aucun autre test ne regarde ces jours-là.
    const jours = [21, 22, 23].map((n) => new Date(Date.now() + n * 864e5).toISOString().slice(0, 10));
    d1(jours.map((j, i) => `INSERT INTO opening_exceptions (id, cafe_id, date, closed, source, status) SELECT 'e2e-fiche-f${i}', id, '${j}', 1, '${source}', 'approved' FROM cafes WHERE slug='joie-social-club'`).join('; '));
    await page.goto('/fr/belgique/liege/joie-social-club/');
    const ligne = page.locator('.exceptions li', { has: page.locator(`time[datetime="${jours[0]}"]`) });
    await expect(ligne).toHaveText(/^du \S+ \d+ \S+( \d{4})? au \S+ \d+ \S+ \d{4}\s*: fermé · source$/);
    await expect(ligne.locator('time').last()).toHaveAttribute('datetime', jours[2]);
    await expect(page.locator(`.exceptions time[datetime="${jours[1]}"]`)).toHaveCount(0);
    expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);
  });

  test('fermé aujourd’hui : la reprise tient sur sa propre ligne, sans écart, même à 320 px', async ({ page }) => {
    // Dans un mois : un jour fermé, le lendemain annoncé ouvert, pour une reprise connue quel que soit le calendrier.
    const [ferme, apres] = [30, 31].map((n) => new Date(Date.now() + n * 864e5).toISOString().slice(0, 10));
    d1(`INSERT INTO opening_exceptions (id, cafe_id, date, closed, source, status) SELECT 'e2e-fiche-r0', id, '${ferme}', 1, '${source}', 'approved' FROM cafes WHERE slug='joie-social-club'; INSERT INTO opening_exceptions (id, cafe_id, date, closed, opens, closes, source, status) SELECT 'e2e-fiche-r1', id, '${apres}', 0, '08:30', '17:00', '${source}', 'approved' FROM cafes WHERE slug='joie-social-club'`);
    await page.setViewportSize({ width: 320, height: 568 });
    await page.clock.setFixedTime(new Date(`${ferme}T10:00:00Z`));
    await page.goto('/fr/belgique/liege/joie-social-club/');
    const note = page.locator('[data-today]'), date = note.locator('[data-today-detail]'), more = note.locator('[data-today-more]');
    await expect(note.locator('strong')).toHaveText('Fermé aujourd’hui');
    await expect(date).not.toContainText('Rouvre');
    await expect(more).toHaveText(/^Rouvre demain à 8\sh\s30$/);
    const [d, m, a] = [(await date.boundingBox())!, (await more.boundingBox())!, (await note.locator('a').boundingBox())!];
    expect(m.height).toBeLessThan(d.height * 1.5); // une seule ligne
    expect(Math.abs(m.y - d.y - d.height)).toBeLessThanOrEqual(2); // juste sous la date, le lien n'écarte rien
    expect(a.height).toBeGreaterThanOrEqual(44);
    expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);
  });

  test('sans JavaScript : les deux créneaux et l’annonce sont dans le HTML, une seule fois près des actions', async ({ request, page }) => {
    const JOIE = '/fr/belgique/liege/joie-social-club/'; // un autre café que le test du férié, qui tourne en même temps
    const html = await (await request.get(JOIE)).text();
    expect(html.match(/data-today-text/g)).toHaveLength(1);
    expect(html).toMatch(/Horaires particuliers aujourd’hui/);
    await page.goto(JOIE);
    const note = page.locator('[data-today]');
    await expect(note.locator('[data-today-more]')).toHaveText(/^07\sh\s00–08\sh\s00, 21\sh\s00–22\sh\s00$/);
    await expect(note.locator('a')).toHaveAttribute('href', source);
    expect((await note.locator('a').boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await expect(page.locator('.banner')).toHaveCount(0); // pas de bandeau de fermeture à côté
  });
});
