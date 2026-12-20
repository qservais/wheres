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
    await expect(page.getByRole('combobox', { name: /Chercher une ville/ })).toBeVisible();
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
    await page.getByRole('combobox', { name: /Chercher une ville/ }).fill('liege');
    await page.keyboard.press('Enter');
    await page.waitForURL('**/fr/belgique/liege/');
    await expect(page.getByRole('heading', { level: 1 })).toContainText('Liège');
  });

  test('guide Liège : auteur, date, envies, méthode, un café au hasard', async ({ page }) => {
    const res = await page.goto('/fr/belgique/liege/');
    expect(res?.headers()['cache-control']).toContain('s-maxage=300');
    await expect(page.getByText(/Par La rédaction Where's Coffee\? · mis à jour le 20 décembre 2026/)).toBeVisible();
    await expect(page.getByRole('heading', { name: 'Torréfié sur place' })).toBeVisible();
    await expect(page.getByRole('heading', { name: 'Notre méthode' })).toBeVisible();
    await expect(page.locator('ol.list > li')).toHaveCount(33);
    const ld = await page.locator('script[type="application/ld+json"]').allTextContents();
    expect(ld.join()).toContain('"Article"');
    await page.getByRole('link', { name: 'Un café au hasard' }).click();
    await expect(page).toHaveURL(/\/fr\/belgique\/liege\/[a-z0-9-]+\/$/);
    await expect(page.getByRole('heading', { level: 1 })).toBeVisible();
  });

  test('fiche : « Non renseigné » pour un téléphone absent, date de vérification, mention photos', async ({ page }) => {
    await page.goto('/fr/belgique/liege/utamu-coffee-n-pastries/');
    await expect(page.getByRole('heading', { level: 1 })).toHaveText("UTAMU Coffee'n Pastries");
    const phone = page.locator('.facts .row', { hasText: 'Téléphone' });
    await expect(phone).toContainText('Non renseigné');
    await expect(page.getByText(/Fiche vérifiée le 20 décembre 2026/)).toBeVisible();
    await expect(page.getByText(/Photos : © leurs auteurs/)).toBeVisible();
    await expect(page.getByText('Photo : UTAMU')).toBeVisible();
    const ld = (await page.locator('script[type="application/ld+json"]').allTextContents()).join();
    expect(ld).toContain('CafeOrCoffeeShop');
    expect(ld).not.toContain('aggregateRating');
  });

  test('fiche à confirmer : bandeau « Informations à confirmer » et visuel de marque sans photo', async ({ page }) => {
    await page.goto('/fr/belgique/liege/mockamore/');
    await expect(page.getByRole('note')).toContainText('Informations à confirmer');
    await expect(page.getByRole('img', { name: 'Pas encore de photo de ce café' })).toBeVisible();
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
