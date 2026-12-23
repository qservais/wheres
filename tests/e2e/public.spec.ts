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

  test('accueil invité : guide de spécialité, Liège et son vrai nombre de cafés, une seule action Miel, cache public', async ({ page }) => {
    const res = await page.goto('/fr/');
    expect(res?.headers()['cache-control']).toBe('public, s-maxage=300');
    await expect(page).toHaveTitle("Where's Coffee? Les meilleurs cafés et coffee shops, ville par ville");
    const hero = page.locator('.hero');
    await expect(hero.locator('.eyebrow')).toHaveText('Le guide indépendant des cafés de spécialité');
    await expect(hero.locator('.lede')).toContainText('À Liège pour commencer : 37 cafés');
    await expect(hero.locator('.art-count')).toHaveText('37 cafés');
    await expect(hero.getByRole('link', { name: 'Aucun établissement ne paie pour figurer dans le guide.' })).toHaveAttribute('href', '/fr/methode/');
    await expect(page.locator('main .btn-cta')).toHaveText(['Explorer Liège']);
    await expect(page.locator('[data-resume]')).toHaveCount(0); // bandeau de reprise : membres seulement
    // Premier écran (390 × 844) : l'action et l'image du kit sont là sans défiler.
    for (const sel of ['.btn-cta', '.hero-art img']) await expect(hero.locator(sel).first()).toBeInViewport({ ratio: 1 });
  });

  test('accueil : « Comment ça marche », trois étapes aux stickers du kit et le gain du premier tampon', async ({ page }) => {
    await page.goto('/fr/');
    const how = page.locator('.how');
    await expect(how.getByRole('heading', { level: 3 })).toHaveText(['Trouve un café', 'Passe au comptoir', 'Gagne des stickers']);
    await expect(how.locator('.steps img[src^="/brand/stickers/"]')).toHaveCount(3);
    await expect(how).toContainText('woffees, les points de la maison');
    // Le chiffre vient des règles (FIRST_STAMP_WOFFEES, éprouvé dans tests/integration/gamification.test.ts), pas du texte.
    const gain = await how.locator('[data-first-stamp]').getAttribute('data-first-stamp');
    expect(Number(gain)).toBeGreaterThan(0);
    await expect(how.locator('.gain')).toContainText(`Ton premier tampon confirmé sur place rapporte ${gain}\u00a0woffees.`);
    await expect(how.getByRole('link', { name: 'Découvrir le passeport' })).toHaveAttribute('href', '/fr/passport/');
  });

  test('accueil : stockage bloqué, « Autour de moi » mène quand même à Explorer', async ({ page, context }) => {
    await context.grantPermissions(['geolocation']);
    await context.setGeolocation({ latitude: 50.6455, longitude: 5.5734 });
    await page.addInitScript(() => Object.defineProperty(window, 'sessionStorage', { get() { throw new DOMException('The operation is insecure.', 'SecurityError'); } }));
    await page.goto('/fr/');
    await page.getByRole('link', { name: 'Autour de moi' }).click();
    await page.waitForURL('**/fr/explore/');
  });

  test('accueil : chercher « Liège » mène au guide', async ({ page }) => {
    await page.goto('/fr/');
    await page.getByRole('combobox', { name: /Chercher un café/ }).fill('liege');
    await page.keyboard.press('Enter');
    await page.waitForURL('**/fr/belgique/liege/');
    await expect(page.getByRole('heading', { level: 1 })).toContainText('Liège');
  });

  test('passeport invité : une présentation, pas un mur de connexion', async ({ page }) => {
    const res = await page.goto('/fr/passport/');
    expect(res?.status()).toBe(200);
    expect(res?.headers()['cache-control']).toBe('private, no-store'); // même adresse que le passeport d'un membre
    await expect(page).toHaveURL(/\/fr\/passport\/$/);
    await expect(page).toHaveTitle("Ton passeport café · Where's Coffee?");
    await expect(page.locator('meta[name="robots"]')).toHaveAttribute('content', /noindex/);
    await expect(page.locator('link[rel="canonical"]')).toHaveAttribute('href', /\/fr\/passport\/$/);
    // Passeport d'exemple : timbre de ville, stickers de quartier et de récompense du kit, aucun chiffre de progression.
    const sample = page.locator('[data-passport-sample]');
    await expect(sample.locator('img[src^="/brand/city-stamps/"]')).toHaveCount(1);
    await expect(sample.locator('img[src^="/brand/stickers/"]')).toHaveCount(8);
    await expect(sample).not.toContainText(/\d/);
    await expect(page.locator('.how').getByRole('heading', { level: 3 })).toHaveCount(3);
    await expect(page.locator('main .btn-cta')).toHaveText(['Créer mon passeport']);
    await expect(page.getByRole('link', { name: 'Créer mon passeport' })).toHaveAttribute('href', '/fr/connexion/?next=%2Ffr%2Fpassport%2F');
    // L'onglet Passeport reste allumé, sans bouton de retour de sous-page ; pied compact.
    await expect(page.locator('[data-tabbar] a[aria-current="page"]')).toHaveText(/Passeport/);
    await expect(page.locator('[data-tabbar][data-sub]')).toHaveCount(0);
    await expect(page.locator('.app-footer.compact')).toHaveCount(1);
    // Les écrans du passeport, eux, demandent toujours un compte.
    await page.goto('/fr/passport/journal/');
    await expect(page).toHaveURL(/\/fr\/connexion\/\?next=%2Ffr%2Fpassport%2Fjournal%2F/);
  });

  test('connexion : panneau « Bienvenue ! » et gain du passeport ; depuis l’espace propriétaire, le texte du gérant', async ({ page }) => {
    await page.goto('/fr/connexion/');
    await expect(page.locator('.welcome')).toHaveText('Bienvenue\u00a0!');
    await expect(page.locator('.lede')).toContainText(/woffees, les points de la maison\. Ton premier tampon confirmé sur place en rapporte \d+\./);
    await page.goto('/fr/proprietaire/');
    await expect(page).toHaveURL(/\/fr\/connexion\/\?next=%2Ffr%2Fproprietaire%2F/);
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Espace propriétaire');
    await expect(page.locator('.lede')).toContainText('tenir ta fiche à jour');
    await expect(page.locator('.welcome')).toHaveCount(0); // pose du gérant, sans panneau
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
