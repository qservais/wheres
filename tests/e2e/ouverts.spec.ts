import { execFileSync } from 'node:child_process';
import { test, expect } from '@playwright/test';

// « Les cafés ouverts aujourd'hui à Liège » : une URL indexable, tout dans le HTML, les autres jours en vues non indexées de la même page.
// Le calcul lui-même (pause, minuit, fête) est prouvé dans tests/unit/open-day.test.ts ; ici, ce que la page livre vraiment.
const PATH = '/fr/belgique/liege/cafes/ouverts-aujourdhui/';
const d1 = (sql: string) => execFileSync('npx', ['wrangler', 'd1', 'execute', 'DB', '--local', '--command', sql], { stdio: 'pipe' });
const brussels = (plus = 0) => new Date(Date.parse(`${new Intl.DateTimeFormat('en-CA', { timeZone: 'Europe/Brussels' }).format(new Date())}T12:00:00Z`) + plus * 864e5).toISOString().slice(0, 10);

test('sans JavaScript : date locale, chaque café une fois, liens vers les fiches, indexable', async ({ request }) => {
  const res = await request.get(PATH);
  expect(res.status()).toBe(200);
  expect(res.headers()['cache-control']).toBe('public, s-maxage=300');
  const html = await res.text();
  expect(html).toContain('<h1');
  expect(html).toMatch(/Les cafés ouverts aujourd’hui à Liège/);
  expect(html).toContain(`<time datetime="${brussels()}"`);
  expect(html).toContain('heure de Bruxelles');
  expect(html).toContain(`<link rel="canonical" href="https://wheres.coffee${PATH}"`);
  expect(html).not.toContain('name="robots"');
  // La même liste que la page ville : aucun café oublié, aucun en double, deux adresses d'une même marque chacune à sa ligne.
  const rows = [...html.matchAll(/<a class="name"[^>]* href="\/fr\/belgique\/liege\/([^"/]+)\/"/g)].map((m) => m[1]);
  const city = await (await request.get('/fr/belgique/liege/')).text();
  const listed = [...city.matchAll(/<li id="([^"]+)" data-tags/g)].map((m) => m[1]);
  expect(listed.length).toBeGreaterThan(10);
  expect([...rows].sort()).toEqual([...listed].sort());
  expect(rows).toEqual(expect.arrayContaining(['get-your-mug-carmes', 'get-your-mug-guillemins']));
  const text = html.slice(html.indexOf('<main'), html.indexOf('</main>')).replace(/<(style|script)[\s\S]*?<\/\1>|<[^>]+>/g, ' ');
  expect(text).not.toMatch(/—|\b(AM|PM)\b/);
  // Reliée : la page ville y mène, le sitemap et llms.txt la portent.
  expect(city).toContain(`href="${PATH}"`);
  expect(await (await request.get('/sitemap.xml')).text()).toContain(`<loc>https://wheres.coffee${PATH}</loc>`);
  expect(await (await request.get('/llms.txt')).text()).toContain(`https://wheres.coffee${PATH}`);
});

test('un autre jour : vue non indexée de la même page ; jour passé, inconnu ou aujourd’hui : retour à la page du jour', async ({ page, request }) => {
  const tomorrow = brussels(1);
  await page.goto(`${PATH}?jour=${tomorrow}`);
  await expect(page.getByRole('heading', { level: 1 })).toHaveText(/^Les cafés ouverts le \S+ \d+ \S+ à Liège$/);
  await expect(page.locator('link[rel="canonical"]')).toHaveAttribute('href', `https://wheres.coffee${PATH}`);
  await expect(page.locator('meta[name="robots"]')).toHaveAttribute('content', /noindex/);
  await expect(page.locator('.days a[aria-current="page"]')).toHaveText(/^Demain/);
  await expect(page.locator('[data-group="now"], [data-group="later"]')).toHaveCount(0); // « maintenant » n'a de sens qu'aujourd'hui
  // Une semaine de pastilles au moins, aujourd'hui d'abord et sans paramètre.
  expect(await page.locator('.days a').count()).toBeGreaterThanOrEqual(7);
  await expect(page.locator('.days a').first()).toHaveAttribute('href', PATH);
  for (const jour of ['2020-01-01', brussels(), 'demain', brussels(200)]) {
    const res = await request.get(`${PATH}?jour=${jour}`, { maxRedirects: 0 });
    expect(res.status(), jour).toBe(302);
    expect(res.headers().location, jour).toBe(PATH);
  }
  expect((await request.get('/fr/belgique/nulle-part/cafes/ouverts-aujourdhui/')).status()).toBe(404);
});

test.describe('jour annoncé par le café', () => {
  test.describe.configure({ mode: 'serial' });
  const day = brussels(3), source = 'https://www.instagram.com/p/annonce-test/';
  const put = (closed: 0 | 1) => d1(`DELETE FROM opening_exceptions WHERE id='e2e-ouverts'; INSERT INTO opening_exceptions (id, cafe_id, date, closed, opens, closes, source, status) SELECT 'e2e-ouverts', id, '${day}', ${closed}, ${closed ? 'NULL, NULL' : "'07:00', '08:00'"}, '${source}', 'approved' FROM cafes WHERE slug='get-your-mug-carmes'`);
  test.afterAll(() => d1("DELETE FROM opening_exceptions WHERE id='e2e-ouverts'"));

  test('horaires annoncés : créneau du jour et lien vers l’annonce', async ({ page }) => {
    put(0);
    await page.goto(`${PATH}?jour=${day}`);
    const row = page.locator('[data-group="open"] > li').filter({ has: page.locator('a[href$="/get-your-mug-carmes/"]') });
    await expect(row.locator('.slot')).toHaveText(/^07\sh\s00–08\sh\s00$/);
    await expect(row.locator('.proof')).toContainText('Annoncé par le café');
    await expect(row.locator('.proof a')).toHaveAttribute('href', source);
  });
  test('fermeture annoncée : parmi les fermés, avec sa preuve, l’autre adresse de la marque inchangée', async ({ page }) => {
    put(1);
    await page.goto(`${PATH}?jour=${day}`);
    const row = page.locator('[data-group="closed"] > li').filter({ has: page.locator('a[href$="/get-your-mug-carmes/"]') });
    await expect(row.locator('.proof a')).toHaveAttribute('href', source);
    await expect(page.locator('[data-group="closed"] a[href$="/get-your-mug-guillemins/"] ~ .proof')).toHaveCount(0);
  });
});
