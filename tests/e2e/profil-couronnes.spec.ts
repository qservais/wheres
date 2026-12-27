import { test, expect } from '@playwright/test';
import { execFileSync } from 'node:child_process';

// Profil public : une ligne par café couronné, tasse couronnée ou sticker du partenaire dont l'offre est active.
// Suppose l'offre de test du Yosh Club posée par scripts/e2e-prepare.ts.
// Comptes locaux @example.test posés dans la D1 locale (wrangler --local), supprimés à la fin. Jamais la prod.
// Un autre fichier de tests peut écrire dans la D1 locale au même instant (base verrouillée) : on réessaie.
const sql = (command: string) => {
  for (let i = 0; ; i++) try { return execFileSync('npx', ['wrangler', 'd1', 'execute', 'DB', '--local', '--command', command], { stdio: 'pipe' }); } catch (e) { if (i === 3) throw e; }
};
const clean = () => sql(`DELETE FROM user WHERE id LIKE 'e2e-crown-%'`); // visites en cascade
// quatre : en tête de quatre cafés (offre avec sticker, offre sans sticker, deux sans offre) ; une : un seul ; zero : derrière « quatre ».
const VISITS: Record<string, [slug: string, days: number][]> = {
  'e2e-crown-quatre': [['the-coffee-liege-yosh-club', 40], ['grain-liege', 40], ['slow-now', 40], ['mapa', 40]],
  'e2e-crown-une': [['le-peristyle', 40]],
  'e2e-crown-zero': [['slow-now', 1]],
};
const TASSE = '/brand/ornaments/tasse-couronnee.svg';

test.describe.configure({ mode: 'serial' });
test.beforeAll(() => {
  clean();
  const now = Date.now();
  sql(Object.entries(VISITS).map(([id, cafes]) => `INSERT INTO user (id, name, email, email_verified, created_at, updated_at, handle, profile_public, ranking_opt_in)
    VALUES ('${id}', '${id}', '${id}@example.test', 1, ${now}, ${now}, '${id}', 1, 0);
    ${cafes.map(([slug, days]) => Array.from({ length: days }, (_, d) => `INSERT INTO visits (id, user_id, cafe_id, visited_on, confirmation, created_at)
      SELECT '${id}-${slug}-${d}', '${id}', id, date('2020-01-01', '+${d} day'), 'confirmed', ${now} FROM cafes WHERE slug = '${slug}';`).join('\n')).join('\n')}`).join('\n'));
});
test.afterAll(clean);

test('zéro couronne : ni rubrique ni tasse dans l’en-tête', async ({ page }) => {
  await page.goto('/fr/membres/e2e-crown-zero/');
  await expect(page.getByRole('heading', { level: 1, name: 'e2e-crown-zero' })).toBeVisible();
  await expect(page.getByRole('heading', { name: /Couronnes du comptoir/ })).toHaveCount(0);
  await expect(page.locator(`img[src="${TASSE}"]`)).toHaveCount(0);
});

test('une couronne : une ligne, la tasse, le compteur', async ({ page }) => {
  await page.goto('/fr/membres/e2e-crown-une/');
  await expect(page.getByRole('heading', { name: 'Couronnes du comptoir 1' })).toBeVisible();
  await expect(page.getByText('En tête du classement des habitués.')).toHaveCount(0); // le titre suffit (issue 198)
  await expect(page.locator('.crowns li')).toHaveCount(1);
  await expect(page.locator('.crowns img')).toHaveAttribute('src', TASSE);
});

test('quatre couronnes : sticker du partenaire à l’offre active, tasse ailleurs, la ligne ouvre la fiche et on en revient', async ({ page, browser, baseURL }) => {
  await page.goto('/fr/membres/e2e-crown-quatre/');
  const rows = page.locator('.crowns li');
  await expect(rows).toHaveCount(4);
  const art = (slug: string) => page.locator(`.crowns a[href$="/${slug}/"] img`);
  await expect(art('the-coffee-liege-yosh-club')).toHaveAttribute('src', '/brand/stickers/partenaires/sticker-yoshclub.svg');
  await expect(art('the-coffee-liege-yosh-club')).toHaveAttribute('width', '60');
  for (const slug of ['grain-liege', 'slow-now', 'mapa']) await expect(art(slug)).toHaveAttribute('src', TASSE); // offre sans sticker, puis sans offre
  for (const img of await page.locator('.crowns img, .who img').all()) await expect(img).toHaveAttribute('alt', ''); // décoratif
  await expect(page.getByRole('heading', { name: 'Stickers collés' })).toHaveCount(0); // la couronne ne colle aucun sticker dans la collection

  for (const width of [320, 390, 1280]) {
    await page.setViewportSize({ width, height: width === 1280 ? 800 : 700 });
    expect(await page.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth), `pas de débordement à ${width}`).toBe(true);
    for (const row of await rows.locator('a').all()) {
      expect((await row.boundingBox())!.height).toBeGreaterThanOrEqual(74);
      expect(await row.locator('strong').evaluate((el) => el.scrollWidth <= el.clientWidth + 1 && getComputedStyle(el).textOverflow !== 'ellipsis'), 'nom entier').toBe(true);
    }
    // La dernière ligne se touche au-dessus de la barre du bas.
    const last = rows.last().locator('a');
    await page.evaluate(() => scrollTo(0, document.body.scrollHeight)); // tout en bas : la ligne ne peut plus se cacher sous la barre sans que ce soit un défaut
    await last.evaluate((el) => el.scrollIntoView({ block: 'center' }));
    expect(await last.evaluate((el) => { const r = el.getBoundingClientRect(); return el.contains(document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2)); })).toBe(true);
    if (process.env.CAPTURES) await page.evaluate(() => scrollTo(0, 0));
    if (process.env.CAPTURES) await page.screenshot({ path: `${process.env.CAPTURES}/quatre-${width}-${test.info().project.name}.png`, fullPage: true });
  }

  // Ouvrir la fiche et en revenir, sur le web puis dans la coque de l'app (même User-Agent que le projet « app »).
  const ua = await page.evaluate(() => navigator.userAgent);
  for (const userAgent of [ua, `${ua} WheresCoffeeApp/1.0 (ios)`]) {
    const ctx = await browser.newContext({ baseURL, userAgent, viewport: { width: 390, height: 844 } });
    const p = await ctx.newPage();
    await p.goto('/fr/membres/e2e-crown-quatre/');
    await p.locator('.crowns a').first().click();
    await expect(p).toHaveURL(/\/fr\/belgique\/liege\/[a-z0-9-]+\/$/);
    await p.goBack();
    await expect(p).toHaveURL(/\/fr\/membres\/e2e-crown-quatre\/$/);
    await expect(p.locator('.crowns li')).toHaveCount(4);
    if (process.env.CAPTURES && userAgent !== ua) await p.screenshot({ path: `${process.env.CAPTURES}/quatre-390-app.png`, fullPage: true });
    await ctx.close();
  }
});
