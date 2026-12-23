import { execFileSync } from 'node:child_process';
import { test, expect } from '@playwright/test';

// Requiert la base locale seedée : wrangler d1 migrations apply DB --local && wrangler d1 execute DB --local --file migrations/seed/liege.sql
const d1 = (sql: string) => execFileSync('npx', ['wrangler', 'd1', 'execute', 'DB', '--local', '--command', sql], { stdio: 'pipe' });

test.describe('pages publiques', () => {
  test('accueil : recherche ville, « Autour de moi » ne demande la position qu’au clic', async ({ page, context }) => {
    await context.grantPermissions(['geolocation']);
    await context.setGeolocation({ latitude: 50.6455, longitude: 5.5734 });
    await page.addInitScript(() => {
      (window as any).__geo = 0;
      const orig = navigator.geolocation.getCurrentPosition.bind(navigator.geolocation);
      navigator.geolocation.getCurrentPosition = (...a: Parameters<typeof orig>) => { (window as any).__geo++; return orig(...a); };
    });
    await page.goto('/fr/');
    await expect(page.getByRole('combobox', { name: /Chercher un café/ })).toBeVisible();
    const nearby = page.getByRole('link', { name: 'Autour de moi' });
    await expect(nearby).toBeVisible();
    await page.waitForTimeout(500);
    expect(await page.evaluate(() => (window as any).__geo)).toBe(0);
    await nearby.click();
    await page.waitForURL('**/fr/explore/');
    // La position ne passe jamais par l'URL ; la liste est triée par distance.
    expect(page.url()).not.toMatch(/50\.64|5\.57/);
    await expect(page.getByText('Trié par distance')).toBeVisible();
  });

  test('accueil : chercher « Liège » mène au guide', async ({ page }) => {
    await page.goto('/fr/');
    await page.getByRole('combobox', { name: /Chercher un café/ }).fill('liege');
    await page.keyboard.press('Enter');
    await page.waitForURL('**/fr/belgique/liege/');
    await expect(page.getByRole('heading', { level: 1 })).toContainText('Liège');
  });

  test('guide Liège : envies, liste complète, auteur en JSON-LD, un café au hasard', async ({ page }) => {
    const res = await page.goto('/fr/belgique/liege/');
    expect(res?.headers()['cache-control']).toContain('s-maxage=300');
    await expect(page.getByRole('heading', { name: 'Torréfié sur place' })).toBeVisible();
    await expect(page.getByRole('heading', { name: 'Toutes les adresses' })).toBeVisible();
    await expect(page.locator('ol.list > li')).toHaveCount(37);
    const ld = await page.locator('script[type="application/ld+json"]').allTextContents();
    expect(ld.join()).toContain('"Article"');
    expect(ld.join()).toContain("La rédaction Where's Coffee?");
    await page.getByRole('link', { name: 'Un café au hasard' }).click();
    await expect(page).toHaveURL(/\/fr\/belgique\/liege\/[a-z0-9-]+\/$/);
    await expect(page.getByRole('heading', { level: 1 })).toBeVisible();
  });

  test('titres de section : le scotch reste au-dessus des accents (« TORRÉFIÉ », pas « TORRÉFIE »)', async ({ page }) => {
    for (const width of [320, 390, 768, 1440]) {
      await page.setViewportSize({ width, height: 844 });
      await page.goto('/fr/belgique/liege/');
      await page.evaluate(() => document.fonts.ready);
      // Marge, en px, entre le coin le plus bas du scotch incliné et le haut d'un accent de capitale de la première ligne.
      const gaps = await page.locator('.section-label .sl').evaluateAll((els) => els.map((sl) => {
        const tape = getComputedStyle(sl, '::before'), paper = getComputedStyle(sl.querySelector('.paper')!);
        const c = document.createElement('canvas').getContext('2d')!;
        c.font = `${paper.fontWeight} ${paper.fontSize} ${paper.fontFamily}`;
        const m = c.measureText('É');
        const accentTop = parseFloat(paper.paddingTop) + (parseFloat(paper.lineHeight) - m.fontBoundingBoxAscent - m.fontBoundingBoxDescent) / 2 + m.fontBoundingBoxAscent - m.actualBoundingBoxAscent;
        const tapeBottom = parseFloat(tape.top) + parseFloat(tape.height) + (parseFloat(tape.width) / 2) * Math.sin((Math.abs(parseFloat(tape.rotate)) * Math.PI) / 180);
        return accentTop - tapeBottom;
      }));
      expect(gaps.length).toBeGreaterThan(3);
      for (const g of gaps) expect(g).toBeGreaterThan(1);
    }
  });

  test('fiche : pas de ligne téléphone vide, crédits photo, sources repliées, like', async ({ page }) => {
    await page.goto('/fr/belgique/liege/utamu-coffee-n-pastries/');
    await expect(page.getByRole('heading', { level: 1 })).toHaveText("UTAMU Coffee'n Pastries");
    await expect(page.locator('.facts .row', { hasText: 'Téléphone' })).toHaveCount(0);
    await expect(page.locator('figcaption')).toHaveCount(0); // plus de crédit sous les photos
    await page.getByText('Sources et crédits').click();
    await expect(page.getByText(/Photo 1 : UTAMU/)).toBeVisible();
    await expect(page.getByText(/retirées sur simple demande/)).toBeVisible();
    await expect(page.getByRole('button', { name: /Aimer UTAMU/ }).first()).toHaveAttribute('aria-pressed', 'false');
    const ld = (await page.locator('script[type="application/ld+json"]').allTextContents()).join();
    expect(ld).toContain('CafeOrCoffeeShop');
    expect(ld).not.toContain('aggregateRating');
  });

  test('fiche sans photo : titre, adresse et actions restent présents', async ({ page }) => {
    await page.goto('/fr/belgique/liege/mockamore/');
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Mockamore');
    await expect(page.getByText('Quai des Vennes 1').first()).toBeVisible();
    await expect(page.getByRole('heading', { name: 'Les habitués' })).toBeVisible();
  });

  test.describe('fiche temporairement fermée', () => {
    test.describe.configure({ mode: 'serial' });
    test.beforeAll(() => d1("UPDATE cafes SET status='temp_closed' WHERE slug='posi-liege'"));
    test.afterAll(() => d1("UPDATE cafes SET status='published' WHERE slug='posi-liege'"));
    test('affiche le bandeau « Temporairement fermé »', async ({ page }) => {
      await page.goto('/fr/belgique/liege/posi-liege/');
      await expect(page.getByText('Temporairement fermé.')).toBeVisible();
    });
  });

  test('404 pour une fiche inconnue', async ({ page }) => {
    const res = await page.goto('/fr/belgique/liege/nexiste-pas/');
    expect(res?.status()).toBe(404);
  });
});
