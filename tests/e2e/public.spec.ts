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
    // Texte alternatif des photos : une fois par café, dans la liste complète ; les rubriques au-dessus restent décoratives.
    expect(await page.locator('ol.list .media img:not(.fallback)').evaluateAll((l) => l.filter((i) => !(i as HTMLImageElement).alt).length)).toBe(0);
    expect(await page.locator('.card.rail .media img').evaluateAll((l) => l.filter((i) => (i as HTMLImageElement).alt).length)).toBe(0);
    const ld = await page.locator('script[type="application/ld+json"]').allTextContents();
    expect(ld.join()).toContain('"Article"');
    expect(ld.join()).toContain("La rédaction Where's Coffee?");
    await page.getByRole('link', { name: 'Un café au hasard' }).click();
    await expect(page).toHaveURL(/\/fr\/belgique\/liege\/[a-z0-9-]+\/$/);
    await expect(page.getByRole('heading', { level: 1 })).toBeVisible();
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
    expect(ld).not.toMatch(/aggregateRating|servesCuisine/);
    // Chaque équipement balisé est un attribut affiché sur la fiche, avec le même libellé.
    const cafe = (await page.locator('script[type="application/ld+json"]').allTextContents()).map((t) => JSON.parse(t)).find((o) => o['@type'] === 'CafeOrCoffeeShop');
    expect(cafe.amenityFeature.length).toBeGreaterThan(0);
    for (const a of cafe.amenityFeature) await expect(page.locator('.head .tags').getByText(a.name, { exact: true })).toBeVisible();
    await expect(page).toHaveTitle("UTAMU Coffee'n Pastries : coffee shop à Liège · Where's Coffee?");
    await expect(page.locator('meta[name="description"]')).toHaveAttribute('content', /^UTAMU Coffee'n Pastries : café de spécialité dans le quartier Hors-Château \/ Marché, Rue du Palais 2\. .{1,60}$/);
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
